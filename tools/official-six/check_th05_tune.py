#!/usr/bin/env python3
"""执行TH05原MAIN的五难度发弹模板修正入口，核对完整14字节。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);values=(0,1,2,3,6,127,254,255);performances=(0,16,24,25,31,32,37,38,48,58,64,255);expected=bytearray();entries=(0x1769c,0x176a4,0x176a8,0x176b0,0x176a4);cases=0
    for rank,entry in enumerate(entries):
        for perf in performances:
            m.byte(0x5770,perf)
            for group in range(256):
                for v in range(8):
                    b=struct.pack('<BBhh8B',values[v],31,-123,321,group,255,values[v],values[(v+2)%8],values[(v+4)%8],values[(v+6)%8],253,42)
                    m.write(0x577e,b);m.call(entry,cs_image_base=0x15270,far=False);expected.extend(m.read(0x577e,14));cases+=1
        print('TH05模板难度',rank,'通过',cases,'组',flush=True)
    actual=subprocess.check_output(['luajit','tools/official-six/check_th05_tune.lua'],cwd=ROOT)
    if actual!=expected:
        at=next(i for i,(x,y)in enumerate(zip(actual,expected))if x!=y);raise ValueError(dict(byte=at,case=at//14,actual=actual[at-at%14:at-at%14+14].hex(),expected=expected[at-at%14:at-at%14+14].hex()))
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_tune.lua',ROOT/'mod/GAME/original/pc98/th05_tune.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',a.repo/'src/main/bullet/tune.cpp',a.repo/'src/main/bullet/spawn_raw.asm',a.repo/'src/main/runtime/gameplay_session_init_body.inl']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=cases,compared_bytes=len(expected),trace_sha256=hashlib.sha256(expected).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='直接执行原MAIN五种模板修正入口，包括Extra采用Normal函数、256种group字节、12种playperf及八组0/255/残留字段边界。逐项比较完整14字节；覆盖Easy残留展开角差分支及BYTE环绕。不代表子弹池或完整原生游戏。')
    (ROOT/'tools/official-six/verification-th05-tune.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN模板修正通过',cases,'组',len(expected),'字节')
if __name__=='__main__':main()
