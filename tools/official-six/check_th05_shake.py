#!/usr/bin/env python3
"""原MAIN震屏双左移、滚动区间及重绘时钟对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
    for direction,entry in enumerate((0x9b0,0xab2,0xbc2,0x8aa)):m.service(entry,lambda q,direction=direction:events.append(b's'+w(direction,*reversed(q))),10)
    m.service(0xbd38,lambda q:events.append(b'i'),0,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_shake.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE);values=(-32768,-16,-2,-1,0,1,2,16,32767)
    try:
        for i in range(8192):
            events.clear();m.word(0x351c,values[i%9]);m.word(0x351e,values[i//9%9]);m.word(0x3520,(0,1,2,32767,-32768,-1)[i//81%6]);m.byte(0xf4a,i//486%256);m.word(0x3516,(0,1,399,-1)[i%4]);m.byte(0x5766,i%2);m.byte(0x5767,i%4)
            m.call(0xc579,cs_image_base=0xae10,far=False);expected=m.read(0x351c,6)+m.read(0xf4a,1)+b''.join(events)
            prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
            if actual!=expected:
                failure=Path(tempfile.mkdtemp(prefix='th05-shake-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(case=i,length=(len(actual),len(expected)),failure=str(failure)))
            trace.update(expected);compared+=len(expected)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_shake.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_shake.lua',a.repo/'src/main/playfield/shake.cpp',a.repo/'src/main/playfield/shake.hpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=8192,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN完整震屏入口；比较WORD/BYTE时钟、坐标归零、有序EGC位移方向/矩形/点数及重绘请求，覆盖TH05重复左移、静止/滚动区间与负值溢出。EGC实际VRAM像素及原生TH05整局另验。')
    (ROOT/'tools/official-six/verification-th05-shake.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN震屏通过8192次')
if __name__=='__main__':main()
