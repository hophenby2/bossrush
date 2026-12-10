"""TH05固定日文MAIN的离线16位对照；只复用MZ/Pascal调用工具，不共用游戏状态。"""
import hashlib,struct
from pathlib import Path
from unicorn import Uc,UC_ARCH_X86,UC_MODE_16
from unicorn.x86_const import UC_X86_REG_DS,UC_X86_REG_SS
from th02_original_machine import Machine as MZMachine
MAIN_SHA='c41f6e6b9a97b2433acc576ceaee800707c8d4ea7e498150a259663c8fa7d4f0'
class Machine(MZMachine):
    def __init__(self,path):
        self.path=Path(path);raw=self.path.read_bytes();assert hashlib.sha256(raw).hexdigest()==MAIN_SHA,'TH05原MAIN身份不符'
        h=struct.unpack_from('<14H',raw);assert h[0]==0x5a4d;image=bytearray(raw[h[4]*16:]);self.load_segment=0x1000;self.data_segment=0x309d;self.data=self.data_segment*16
        for i in range(h[3]):
            offset,segment=struct.unpack_from('<HH',raw,h[12]+i*4);at=segment*16+offset;struct.pack_into('<H',image,at,(struct.unpack_from('<H',image,at)[0]+self.load_segment)%65536)
        self.u=Uc(UC_ARCH_X86,UC_MODE_16);self.u.mem_map(0,0x100000);self.u.mem_write(0x10000,bytes(image));self.hooks=[]
        self.u.reg_write(UC_X86_REG_DS,self.data_segment);self.u.reg_write(UC_X86_REG_SS,0x7000)
