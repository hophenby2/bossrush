"""只读载入用户的固定身份PE32，在Unicorn中执行原始代码作差分参照。

依赖可选验证环境中的 unicorn==2.1.4；不向游戏包加入模拟器或原EXE。
没有默认外部桩。调用离开映射、超预算或不返回均报错。
"""
import hashlib,struct
from pathlib import Path
from unicorn import Uc,UC_ARCH_X86,UC_MODE_32,UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX,UC_X86_REG_EBX,UC_X86_REG_ECX,UC_X86_REG_EDX,UC_X86_REG_ESI,UC_X86_REG_EDI,UC_X86_REG_EBP,UC_X86_REG_ESP,UC_X86_REG_EIP
REGISTERS=dict(eax=UC_X86_REG_EAX,ebx=UC_X86_REG_EBX,ecx=UC_X86_REG_ECX,edx=UC_X86_REG_EDX,esi=UC_X86_REG_ESI,edi=UC_X86_REG_EDI,ebp=UC_X86_REG_EBP,esp=UC_X86_REG_ESP,eip=UC_X86_REG_EIP)
class PE32Oracle:
    scratch=0x2000000
    stack=0x3000000
    returned=0x100000
    def __init__(self,path,sha256):
        raw=Path(path).read_bytes();assert hashlib.sha256(raw).hexdigest()==sha256,'参照EXE身份不一致'
        nt=struct.unpack_from('<I',raw,0x3c)[0];machine,count,_,_,_,optional_size,_=struct.unpack_from('<HHIIIHH',raw,nt+4);opt=nt+24
        assert raw[nt:nt+4]==b'PE\0\0' and machine==0x14c and struct.unpack_from('<H',raw,opt)[0]==0x10b
        base=struct.unpack_from('<I',raw,opt+28)[0];size,header=struct.unpack_from('<II',raw,opt+56)
        self.uc=Uc(UC_ARCH_X86,UC_MODE_32);self.uc.mem_map(base,(size+4095)&~4095);self.uc.mem_write(base,raw[:header])
        for i in range(count):
            at=opt+optional_size+i*40;virtual,rva,length,offset=struct.unpack_from('<IIII',raw,at+8)
            self.uc.mem_write(base+rva,raw[offset:offset+length])
        self.uc.mem_map(self.scratch,0x100000);self.uc.mem_map(self.stack,0x100000);self.uc.mem_map(self.returned,4096)
        self.did_return=False
        self.uc.hook_add(UC_HOOK_CODE,self._return,begin=self.returned,end=self.returned)
    def _return(self,uc,address,size,user):self.did_return=True;uc.emu_stop()
    def write(self,address,data):self.uc.mem_write(address,bytes(data))
    def read(self,address,size):return bytes(self.uc.mem_read(address,size))
    def pack(self,address,fmt,*values):self.write(address,struct.pack('<'+fmt,*values))
    def unpack(self,address,fmt):return struct.unpack('<'+fmt,self.read(address,struct.calcsize('<'+fmt)))
    def call(self,address,args=(),budget=100000,**registers):
        self.did_return=False;sp=self.stack+0x80000;self.pack(sp,'I'*(len(args)+1),self.returned,*args)
        self.uc.reg_write(UC_X86_REG_ESP,sp)
        for name,value in registers.items():self.uc.reg_write(REGISTERS[name],value)
        self.uc.emu_start(address,0,count=budget)
        assert self.did_return,f'原始代码没有在{budget}条指令内返回：{address:x}，PC={self.uc.reg_read(UC_X86_REG_EIP):x}'
        return self.uc.reg_read(UC_X86_REG_EAX)
