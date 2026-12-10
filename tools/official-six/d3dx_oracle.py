"""把固定身份32位D3DX只读映射到Unicorn；DLL及Windows环境不进入游戏包。"""
from pathlib import Path
import hashlib,struct
from pe32_oracle import REGISTERS
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_CS,UC_X86_REG_DS,UC_X86_REG_ES,UC_X86_REG_SS,UC_X86_REG_FS,UC_X86_REG_GDTR

D3DX43_SHA256='0b28546be22c71834501f7d7185ede5d79742457331c7ee09efc14490dd64f5f'

class D3DXLibrary:
    def __init__(self,oracle,path,sha256=D3DX43_SHA256):
        self.o=oracle;raw=Path(path).read_bytes();assert hashlib.sha256(raw).hexdigest()==sha256,'D3DX参照身份不同'
        self.sha256=sha256;nt=struct.unpack_from('<I',raw,0x3c)[0];machine,count,_,_,_,optional_size,_=struct.unpack_from('<HHIIIHH',raw,nt+4);opt=nt+24
        assert machine==0x14c and struct.unpack_from('<H',raw,opt)[0]==0x10b
        self.base=base=struct.unpack_from('<I',raw,opt+28)[0];size,header=struct.unpack_from('<II',raw,opt+56)
        oracle.uc.mem_map(base,(size+4095)&~4095);oracle.write(base,raw[:header])
        for i in range(count):
            at=opt+optional_size+i*40;_,rva,length,offset=struct.unpack_from('<IIII',raw,at+8);oracle.write(base+rva,raw[offset:offset+length])
        self.exports={};rva=struct.unpack_from('<I',raw,opt+96)[0];row=oracle.unpack(base+rva,'IIHH7I');names_count=row[7];funcs,names,ordinals=row[8:11]
        for i in range(names_count):
            name=self.string(base+oracle.unpack(base+names+i*4,'I')[0]);ordinal=oracle.unpack(base+ordinals+i*2,'H')[0]
            self.exports[name]=base+oracle.unpack(base+funcs+ordinal*4,'I')[0]
        self.imports={};self.calls={};rva=struct.unpack_from('<I',raw,opt+104)[0]
        stub=0x7200000;oracle.uc.mem_map(stub,0x10000)
        for i in range(128):
            row=oracle.unpack(base+rva+i*20,'5I')
            if not any(row):break
            dll=self.string(base+row[3]);table=row[0]or row[4]
            for j in range(4096):
                name_rva=oracle.unpack(base+table+j*4,'I')[0]
                if not name_rva:break
                name='#'+str(name_rva&65535)if name_rva&0x80000000 else self.string(base+name_rva+2)
                address=stub+len(self.imports)*16;assert address<stub+0x10000
                self.imports[address]=(dll,name);oracle.pack(base+row[4]+j*4,'I',address)
        oracle.uc.hook_add(UC_HOOK_CODE,self.boundary,begin=stub,end=stub+0xffff)
        # CRT的真实SEH序言需要FS:[0]，保留零地址未映射，不能放宽游戏的空指针检查。
        gdt,teb=0x7000000,0x7100000;oracle.uc.mem_map(gdt,4096);oracle.uc.mem_map(teb,4096)
        for index,start,limit,access,flags in((1,0,0xfffff,0x9b,0xc0),(2,0,0xfffff,0x93,0xc0),(3,teb,0xfff,0x93,0x40)):
            oracle.write(gdt+index*8,struct.pack('<HHBBBB',limit&65535,start&65535,(start>>16)&255,access,flags|((limit>>16)&15),(start>>24)&255))
        oracle.uc.reg_write(UC_X86_REG_GDTR,(0,gdt,0x100,0))
        for reg,selector in((UC_X86_REG_CS,8),(UC_X86_REG_DS,16),(UC_X86_REG_ES,16),(UC_X86_REG_SS,16),(UC_X86_REG_FS,24)):oracle.uc.reg_write(reg,selector)
        oracle.pack(teb,'I',0xffffffff);oracle.pack(teb+0x18,'I',teb)
        self.heap=0x9000000;self.heap_end=self.heap+0x1000000;oracle.uc.mem_map(self.heap,0x1000000)
        self.allocations={}

    def string(self,address):return self.o.read(address,256).split(b'\0')[0].decode('ascii')

    def bind_game(self,base=0x400000):
        """按原EXE导入表链接真实DLL导出；不替换游戏函数或数学实现。"""
        o=self.o;nt=base+o.unpack(base+0x3c,'I')[0];optional=nt+24;descriptors=o.unpack(optional+104,'I')[0];bound={}
        for i in range(128):
            row=o.unpack(base+descriptors+i*20,'5I')
            if not any(row):break
            if self.string(base+row[3]).lower()!='d3dx9_43.dll':continue
            table=row[0]or row[4]
            for j in range(4096):
                rva=o.unpack(base+table+j*4,'I')[0]
                if not rva:break
                assert rva&0x80000000==0
                name=self.string(base+rva+2);address=self.exports[name];o.pack(base+row[4]+j*4,'I',address);bound[name]=address
        assert bound,'原EXE没有预期D3DX导入';return bound

    def boundary(self,uc,address,length,user):
        dll,name=self.imports[address];self.calls[dll+'!'+name]=self.calls.get(dll+'!'+name,0)+1
        o=self.o;sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;pop=0
        if dll.lower()=='msvcrt.dll'and name in('??2@YAPAXI@Z','malloc'):
            size=o.unpack(sp+4,'I')[0];assert size<0x200000
            result=self.heap;self.heap+=(max(size,1)+15)&~15;assert self.heap<=self.heap_end
            self.allocations[result]=size
        elif dll.lower()=='msvcrt.dll'and name in('??3@YAXPAX@Z','free'):
            pointer=o.unpack(sp+4,'I')[0];assert not pointer or pointer in self.allocations
        elif dll.lower()=='msvcrt.dll'and name in('memcpy','memmove','memset'):
            dest,value,size=o.unpack(sp+4,'3I');assert size<=0x200000
            o.write(dest,bytes([value&255])*size if name=='memset'else o.read(value,size));result=dest
        elif dll.lower()=='advapi32.dll'and name=='RegOpenKeyA':
            # 数学库初次调用的调试配置查询：测试环境没有该注册表项。
            out=o.unpack(sp+12,'I')[0];o.pack(out,'I',0);result=2;pop=12
        elif dll.lower()=='kernel32.dll'and name=='GetVersionExA':
            out=o.unpack(sp+4,'I')[0];size=o.unpack(out,'I')[0];assert size in(148,156)
            o.write(out,bytes(size));o.pack(out,'5I',size,6,1,7601,2)
            if size==156:o.pack(out+148,'HHHBB',1,0,0x100,1,0)
            result=1;pop=4
        elif dll.lower()=='kernel32.dll'and name=='IsProcessorFeaturePresent':
            feature=o.unpack(sp+4,'I')[0];assert feature in(6,7,10),('未配置的CPU特性',feature)
            result=int(feature!=7);pop=4
        else:raise NotImplementedError('D3DX所需Windows服务尚未提供：'+dll+'!'+name)
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
