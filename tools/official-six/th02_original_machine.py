"""TH02固定原版MAIN.EXE的16位CPU探针；仅供离线对照，不进入游戏运行时。"""
import hashlib,struct
from pathlib import Path
from unicorn import Uc,UC_ARCH_X86,UC_MODE_16,UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_CS,UC_X86_REG_DS,UC_X86_REG_SS,UC_X86_REG_SP,UC_X86_REG_IP
MAIN_SHA='9e9a323781e793738c8e3a5b575d99c0cb6a71bac8c3d581178976b4977f0a92'
class Machine:
    def __init__(self,path):
        self.path=Path(path);raw=self.path.read_bytes();assert hashlib.sha256(raw).hexdigest()==MAIN_SHA,'TH02原MAIN身份不符'
        h=struct.unpack_from('<14H',raw);assert h[0]==0x5a4d;image=bytearray(raw[h[4]*16:])
        self.load_segment=0x1000;self.data_segment=0x2da7;self.data=self.data_segment*16
        for i in range(h[3]):
            offset,segment=struct.unpack_from('<HH',raw,h[12]+i*4);at=segment*16+offset
            struct.pack_into('<H',image,at,(struct.unpack_from('<H',image,at)[0]+self.load_segment)%65536)
        self.u=Uc(UC_ARCH_X86,UC_MODE_16);self.u.mem_map(0,0x100000);self.u.mem_write(0x10000,bytes(image));self.hooks=[]
        self.u.reg_write(UC_X86_REG_DS,self.data_segment);self.u.reg_write(UC_X86_REG_SS,0x7000)
    def read(self,offset,size):return bytes(self.u.mem_read(self.data+offset,size))
    def write(self,offset,value):self.u.mem_write(self.data+offset,bytes(value))
    def byte(self,offset,value):self.write(offset,bytes((value%256,)))
    def word(self,offset,value):self.write(offset,struct.pack('<H',value%65536))
    def args(self,count,far=True):return struct.unpack('<'+'H'*count,self.u.mem_read(0x70000+self.u.reg_read(UC_X86_REG_SP)+(4 if far else 2),count*2))
    def return_from_service(self,bytes_pop,far=True):
        sp=self.u.reg_read(UC_X86_REG_SP);values=struct.unpack('<2H',self.u.mem_read(0x70000+sp,4))
        if far:self.u.reg_write(UC_X86_REG_CS,values[1])
        self.u.reg_write(UC_X86_REG_IP,values[0]);self.u.reg_write(UC_X86_REG_SP,(sp+(4 if far else 2)+bytes_pop)%65536)
    def service(self,offset,callback,bytes_pop,far=True,argument_count=None):
        def hook(u,address,size,user):callback(self.args(bytes_pop//2 if argument_count is None else argument_count,far));self.return_from_service(bytes_pop,far)
        address=0x10000+offset;self.hooks.append(self.u.hook_add(UC_HOOK_CODE,hook,begin=address,end=address))
    def call(self,offset,parameters=(),budget=100000,cs_image_base=0,far=True):
        # Pascal参数从左到右压栈；最外层明确使用16位FAR返回哨兵。
        assert cs_image_base%16==0 and 0<=offset-cs_image_base<65536
        return_words=(0,0x9000)if far else(0xf000,);words=(*return_words,*reversed([n%65536 for n in parameters]));self.u.mem_write(0x78000,struct.pack('<'+'H'*len(words),*words))
        segment=self.load_segment+cs_image_base//16;stop=0x90000 if far else segment*16+0xf000
        self.u.reg_write(UC_X86_REG_CS,segment);self.u.reg_write(UC_X86_REG_SP,0x8000)
        self.u.emu_start(0x10000+offset,stop,count=budget)
        assert self.u.reg_read(UC_X86_REG_CS)==(0x9000 if far else segment)and self.u.reg_read(UC_X86_REG_IP)==(0 if far else 0xf000)and self.u.reg_read(UC_X86_REG_SP)==0x8000+len(words)*2,'TH02原函数未平衡返回'
