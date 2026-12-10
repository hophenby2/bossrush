"""TH16激光原始ANM/原型/精灵与显式堆边界；游戏代码均取固定EXE。"""
import hashlib,struct
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from check_th16_anm_vm import read_anm
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR

class LaserOracle(PE32Oracle):
    def __init__(self,inputs,meta):
        identity=meta['inputs']['exe'];super().__init__(identity['path'],identity['sha256'])
        self.uc.reg_write(UC_X86_REG_FPCW,0x37f);self.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
        raw=(inputs/'th16/bullet.anm').read_bytes();self.anm_sha256=hashlib.sha256(raw).hexdigest();assert self.anm_sha256==meta['inputs']['files']['bullet.anm']['sha256']
        sprites,self.scripts=read_anm(raw);at=self.scratch;self.object=at;self.manager=at+0x10000;self.loaded=at+0x20000;self.ptrs=at+0x21000;code=at+0x30000;spriteptr=at+0x50000;self.prototypes=at+0x60000;self.packet=at+0xe0000
        self.pack(0x4c0f48,'I',0x5000000);self.uc.mem_map(0x5000000,4096);self.uc.mem_map(0x684f000,4096);self.pack(0x684f4f0,'I',self.loaded)
        self.pack(0x4a6ee0,'I',self.manager);self.pack(self.manager+0x604,'I',self.loaded);self.pack(self.loaded+0x108,'2I',1,self.prototypes);self.pack(self.loaded+0x11c,'2I',spriteptr,self.ptrs)
        sizes=self.sprite_sizes(raw)
        for id,(x,y,w,h)in sprites.items():self.sprite(spriteptr+id*0x44,x,y,w,h,*sizes[id])
        for id,(blob,_)in self.scripts.items():self.write(code,blob);self.pack(self.ptrs+id*4,'I',code);code+=len(blob)
        assert code<spriteptr
        ascii=0x7000000;self.uc.mem_map(ascii,0x100000);loaded=ascii+0x20000;spriteptr=ascii+0x30000
        self.pack(0x4a6d98,'I',ascii);self.pack(ascii+0x19240,'I',loaded);self.pack(loaded+0x108,'I',1);self.pack(loaded+0x11c,'I',spriteptr)
        raw=(inputs/'th16/ascii.anm').read_bytes();data,_=read_anm(raw);sizes=self.sprite_sizes(raw)
        for id,(x,y,w,h)in data.items():self.sprite(spriteptr+id*0x44,x,y,w,h,*sizes[id])
        self.heap=0x8000000;self.uc.mem_map(self.heap,0x800000);self.heap_next=self.heap;self.vertices=[];self.draw_calls=0
        for addr in(0x477fa7,0x4749ac,0x443af0,0x468490,0x4681f0):self.uc.hook_add(UC_HOOK_CODE,self.boundary,begin=addr,end=addr)
    def sprite_sizes(self,raw):
        result={};entry=0
        while True:
            count=struct.unpack_from('<H',raw,entry+4)[0];size=struct.unpack_from('<HH',raw,entry+10)
            for i in range(count):offset=struct.unpack_from('<I',raw,entry+64+i*4)[0];id=struct.unpack_from('<I',raw,entry+offset)[0];result[id]=size
            next=struct.unpack_from('<I',raw,entry+36)[0]
            if not next:return result
            entry+=next
    def sprite(self,at,x,y,w,h,bw,bh):
        self.pack(at+0x1c,'2f',bh,bw);self.pack(at+0x24,'4f',x/bw,y/bh,(x+w)/bw,(y+h)/bh);self.pack(at+0x34,'4f',h,w,1,1)
    def boundary(self,uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=self.unpack(sp,'I')[0];pop=0;value=0
        if address in(0x477fa7,0x4749ac):
            count=self.unpack(sp+4,'I')[0];assert 0<count<0x100000;value=self.heap_next;self.heap_next+=(count+15)&~15;assert self.heap_next<self.heap+0x800000;self.write(value,bytes(count))
        elif address==0x443af0:pop=12 # LTCG把宽/角放在XMM3/XMM2，位置、长度和graze_only在栈上。
        elif address==0x468490:self.draw_calls+=1;pop=4
        elif address==0x4681f0:
            vm,vertices,count=self.unpack(sp+4,'3I');self.vertices=[]
            for i in range(count):
                p=vertices+i*28;x,y,z,w,color,u,v=self.unpack(p,'4fI2f');assert w==1;self.vertices.extend((x,y,z,u,v,color))
            pop=12
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    def reset(self):
        self.heap_next=self.heap;self.vertices=[];self.draw_calls=0
        self.pack(0x4a6d80,'HHI',456,0,0);self.pack(0x4a6d88,'HHI',123,0,0);self.pack(0x4a5788,'f',1)
        for id in sorted(self.scripts):
            vm=self.prototypes+id*0x5fc;self.write(vm,bytes(0x5fc));self.call(0x45f020,args=(vm,id),ecx=self.loaded)
            for off in(0x540,0x554):self.pack(vm+off,'iifII',-2,-1,-1,0,1)
            self.call(0x45f980,ecx=vm)
        self.write(self.object,bytes(0x1b20));self.write(self.packet,bytes(0x378))
