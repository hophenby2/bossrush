#!/usr/bin/env python3
"""原MAIN Boss随机飞步及逐轴趋近，含四个水平区域和Y方向锁存。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);expected=bytearray()
    for x in(1000,2304,3840,5000):
        for direction in range(3):
            m.write(0x5aba,bytes(24));m.write(0x5aba,w(x,direction*1300));m.byte(0x5ace,173);m.write(0x371a,w(186,184,180));m.write(0x1436,w(512,5632,384,2048));m.byte(0x3720,direction);m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254)
            for frame in range(1024):
                m.u.reg_write(UC_X86_REG_EFLAGS,2)
                if frame%128<64:m.call(0x15914,(frame%32-3,),cs_image_base=0x15270,far=False)
                else:m.call(0x15a07,(frame*71%6400-128,frame*89%6144-128),cs_image_base=0x15270,far=False)
                expected.extend(m.read(0x5aba,24)+m.read(0x3626,2)+m.read(0x3720,1)+bytes((m.u.reg_read(UC_X86_REG_AX)&255,)))
    actual=subprocess.check_output(['luajit','tools/official-six/check_th05_boss_movement.lua'],cwd=ROOT)
    assert actual==expected,dict(first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None))
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_boss_movement.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_boss.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/boss/movement.cpp',a.repo/'src/main/boss/movement.hpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=12,frames=12288,compared_bytes=len(expected),trace_sha256=hashlib.sha256(expected).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN随机飞步和逐轴趋近完整函数，比较24字节Boss、随机游标、Y方向锁存与返回值。包含负帧不动、左右区域的原96掩码、原带符号除法、28帧结束和原Y后X钳位；不是完整Boss或原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-boss-movement.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN Boss运动通过12288帧')
if __name__=='__main__':main()
