#!/usr/bin/env python3
"""只读执行Le04移动与视野不良函数，记录重力、惯性和三级遮罩的原始参数。"""
import argparse, hashlib, json, math, struct
from pathlib import Path
from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import *
ROOT=Path(__file__).resolve().parents[1]
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exe',type=Path,required=True)
    parser.add_argument('--output',type=Path,default=ROOT/'tools/le04_effects/motion_visibility.json')
    args=parser.parse_args();data=args.exe.read_bytes();digest=hashlib.sha256(data).hexdigest()
    assert digest==json.loads((ROOT/'Resources/UI/le04_tags/sources.json').read_text())['exe_sha256']
    h=struct.unpack_from('<I',data,0x3c)[0];opt=h+24
    u=Uc(UC_ARCH_X86,UC_MODE_32);size=struct.unpack_from('<I',data,opt+56)[0]
    u.mem_map(0x400000,(size+4095)//4096*4096)
    for i in range(struct.unpack_from('<H',data,h+6)[0]):
        _,va,n,off=struct.unpack_from('<IIII',data,opt+struct.unpack_from('<H',data,h+20)[0]+i*40+8)
        u.mem_write(0x400000+va,data[off:off+n])
    base,stack,stop=0x10000000,0x20000000,0x30000000
    u.mem_map(base,0x100000);u.mem_map(stack,0x10000);u.mem_map(stop,0x1000);u.mem_map(0,0x1000)
    controller,state,position,velocity,keys,config,root=[base+i*0x10000 for i in range(7)]
    def word(a,v):u.mem_write(a,struct.pack('<I',v&0xffffffff))
    def f(a,v):u.mem_write(a,struct.pack('<f',v))
    def rw(a):return struct.unpack('<I',u.mem_read(a,4))[0]
    def rf(a):return struct.unpack('<f',u.mem_read(a,4))[0]
    def ret(n=0):
        sp=u.reg_read(UC_X86_REG_ESP);u.reg_write(UC_X86_REG_EIP,rw(sp));u.reg_write(UC_X86_REG_ESP,sp+4+n)
    captured=[]
    def hook(cpu,a,n,other):
        if a==0x41e2d0:u.reg_write(UC_X86_REG_EAX,keys);ret()
        elif a==0x40d7d0:u.reg_write(UC_X86_REG_EAX,config);ret()
        elif a==0x867180:
            v=struct.unpack('<d',struct.pack('<Q',u.reg_read(UC_X86_REG_XMM0)&((1<<64)-1)))[0]
            u.reg_write(UC_X86_REG_XMM0,struct.unpack('<Q',struct.pack('<d',math.sqrt(v)))[0]);ret()
        elif a==0x40dcd0:
            u.reg_write(UC_X86_REG_XMM0,struct.unpack('<Q',struct.pack('<d',1.25))[0]);ret()
        elif a==0x41d990:u.reg_write(UC_X86_REG_EAX,config);ret()
        elif a==0x40dfd0:ret(4)
        elif a==0x40e0c0:
            sp=u.reg_read(UC_X86_REG_ESP)
            if rw(sp+4)==93:captured.append(list(struct.unpack('<dd',u.mem_read(sp+8,16))))
            ret(44)
    u.hook_add(UC_HOOK_CODE,hook)
    def call(a,c,end=stop,*values):
        sp=stack+0xff00;word(sp,stop)
        for i,v in enumerate(values):word(sp+4+4*i,v)
        u.reg_write(UC_X86_REG_ESP,sp);u.reg_write(UC_X86_REG_ECX,c);u.emu_start(a,end,count=20000)
        assert u.reg_read(UC_X86_REG_EIP)==end,hex(u.reg_read(UC_X86_REG_EIP))
    word(controller,state);word(state,position);word(state+4,velocity)
    f(controller+0xbc,1);f(config+0x1bc,2);f(config+0x1c0,4)
    f(0x2fb042c,2);f(0x2fb0430,4);word(0x2fb058c,1);word(0x2fb2bd8,1)
    word(0x2fb2b90,5);word(0x2fb2b98,6)
    for i,off in enumerate((0x114,0x118,0x11c,0x130)):word(keys+off,i+1)
    def motion(events,pressed):
        for i in range(4):word(controller+0x4b8+i*4,events[i] if i<len(events) else -1)
        for i in range(1,5):word(keys+0x14+i*4,int(i in pressed or i==2 and 5 in pressed))
        word(0x2fb2a8c+5*4,int(5 in pressed))
        word(0x2fb2a8c+6*4,int(6 in pressed))
        call(0x6222f0,controller,0x622f08)
        return [rf(position),rf(position+4),rf(velocity),rf(velocity+4)]
    gravity={}
    for event in(24,25):
        for p in(position,velocity):f(p,0);f(p+4,0)
        gravity[str(event)]=[motion([event],[])for _ in range(4)]
    for p in(position,velocity):f(p,0);f(p+4,0)
    slide=[]
    # 加速、松键滑行、反向、斜向、低速与零速附近的摩擦符号。
    inputs=[[3]]*20+[[]]*90+[[1,3]]*15+[[5]]*20+[[3,4]]*15+[[6,5]]*15+[[]]*35
    for pressed in inputs:slide.append(motion([40],pressed))
    # 0x4a2为延迟结界减速；与低速输入分开核对惯性上限。
    slide_cases=[]
    for barrier in (False,True):
        word(controller+0x4a2,int(barrier))
        for p in(position,velocity):f(p,0);f(p+4,0)
        pressed_rows=[[3]]*20+[[3,4]]*15+[[]]*45+[[5]]*20
        rows=[motion([40],pressed) for pressed in pressed_rows]
        slide_cases.append({'barrier':barrier,'inputs':pressed_rows,'frames':rows})
    word(controller+0x4a2,0)
    word(root,controller)
    visibility={}
    for level in(19,20,21):
        rows=[]
        for slot in range(4):word(root+0x7b20+slot*4,level if slot==0 else -1)
        for age in range(151):
            captured.clear();word(root+0x7a0c,age);call(0x6422f0,root)
            rows.append(captured[0] if captured else None)
        visibility[str(level)]=rows
    vector,obj=base+0x70000,base+0x80000
    word(config+4,vector);word(config+8,vector+4);word(vector,obj)
    alphas=[]
    for age in range(11):
        word(obj+4,age);call(0x414f30,config,stop,0,93);alphas.append(rf(obj+0x68))
    result={'mask_alphas':alphas,'source_exe_sha256':digest,'field':[400,460],
        'functions':{'movement':'0x6222f0 (至0x622f08，积分后、场地裁切前)',
        'visibility':'0x6429fe/0x642aa6/0x642b3c','mask':'type93 / 0x413a8f / 0x41761c'},
        'gravity':gravity,'slide_inputs':inputs,'slide':slide,'slide_cases':slide_cases,'visibility':visibility,
        'note':'只替换键盘、配置与效果对象分配；原始重力、加速、限速、摩擦和遮罩缩放均执行原程序。'}
    args.output.write_text(json.dumps(result,ensure_ascii=False,separators=(',',':'))+'\n')
    print('Le04移动与视野参数已记录：'+str(args.output))
if __name__=='__main__':main()
