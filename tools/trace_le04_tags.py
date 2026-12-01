#!/usr/bin/env python3
"""只读执行Le04 1.20f的type87运动函数，生成逐帧基准；仅此取证工具依赖unicorn。"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ESP, UC_X86_REG_EIP, UC_X86_REG_ECX, UC_X86_REG_EAX, UC_X86_REG_XMM0

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exe',type=Path,required=True)
    parser.add_argument('--output',type=Path,default=ROOT/'tools/le04_tags/native_reference.json')
    args=parser.parse_args();data=args.exe.read_bytes()
    # 固定版本入口，拒绝把其他构建的地址当作同一行为。
    manifest=json.loads((ROOT/'Resources/UI/le04_tags/sources.json').read_text())
    digest=hashlib.sha256(data).hexdigest();assert digest==manifest['exe_sha256']
    header=struct.unpack_from('<I',data,0x3c)[0];opt=header+24
    sections=struct.unpack_from('<H',data,header+6)[0];optional=struct.unpack_from('<H',data,header+20)[0]
    size=struct.unpack_from('<I',data,opt+56)[0]
    u=Uc(UC_ARCH_X86,UC_MODE_32);u.mem_map(0x400000,(size+4095)//4096*4096);u.mem_write(0x400000,data[:0x400])
    for i in range(sections):
        _,va,count,offset=struct.unpack_from('<IIII',data,opt+optional+i*40+8)
        u.mem_write(0x400000+va,data[offset:offset+count])
    context,stack,stop=0x10000000,0x20000000,0x30000000
    u.mem_map(context,0x10000);u.mem_map(stack,0x10000);u.mem_map(stop,0x1000)
    obj,vector,audio=context+0x1000,context+0x2000,context+0x3000
    def word(a,v):u.mem_write(a,struct.pack('<I',v&0xffffffff))
    def floating(a,v):u.mem_write(a,struct.pack('<f',v))
    def readword(a):return struct.unpack('<I',u.mem_read(a,4))[0]
    word(context+4,vector);word(context+8,vector+4);word(vector,obj);word(context+0x15c,0)
    def returning(arguments=0):
        sp=u.reg_read(UC_X86_REG_ESP);destination=readword(sp)
        u.reg_write(UC_X86_REG_ESP,sp+4+arguments);u.reg_write(UC_X86_REG_EIP,destination)
    def hook(cpu,address,size,userdata):
        if address in (0x8680f0,0x8682b0):
            value=struct.unpack('<d',struct.pack('<Q',u.reg_read(UC_X86_REG_XMM0)&((1<<64)-1)))[0]
            result=math.cos(value) if address==0x8680f0 else math.sin(value)
            u.reg_write(UC_X86_REG_XMM0,struct.unpack('<Q',struct.pack('<d',result))[0]);returning()
        elif address==0x406970:
            # 只替换声音单例获取，保留原程序的触发标志写入。
            u.reg_write(UC_X86_REG_EAX,audio);returning()
        elif address==0x40dfd0:
            u.mem_write(obj,b'\0');returning(4)
    u.hook_add(UC_HOOK_CODE,hook)
    positions,sounds=[],[]
    for row in range(4):
        u.mem_write(obj,bytes(256));u.mem_write(obj,b'\1');word(obj+4,-30*row);word(obj+0x7c,-30*row);word(obj+0x80,row)
        u.mem_write(obj+0x60,b'\1');floating(obj+0x18,50+6*row);floating(obj+0x1c,205+50*row);floating(obj+0x68,255)
        xs,notes=[],[]
        for frame in range(1,401):
            u.mem_write(audio,bytes(0x300));sp=stack+0xff00;word(sp,stop);word(sp+4,0);word(sp+8,87)
            u.reg_write(UC_X86_REG_ESP,sp);u.reg_write(UC_X86_REG_ECX,context)
            u.emu_start(0x414f30,stop,count=5000)
            xs.append(round(struct.unpack('<f',u.mem_read(obj+0x18,4))[0],8))
            if any(u.mem_read(audio+0x234+16*i,1)[0]for i in range(4)):notes.append(frame)
        positions.append(xs);sounds.append(notes)
    result={'source_exe_sha256':digest,'source_function':'0x414f30 (type87)','constructor':'0x413630',
        'render_clip':'0x40cdcd / 0x40ce22','coordinate_space':{'field_width':400,'field_origin':[120,20],'row_y':205,'row_spacing':50},
        'x':positions,'sounds':sounds}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,ensure_ascii=False,separators=(',',':'))+'\n')
    print('原程序逐帧基准：'+str(args.output))


if __name__=='__main__':main()
