#!/usr/bin/env python3
"""执行原MAIN.EXE的完整移动点逻辑，对照30槽与绘图服务请求。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th02_original_machine import Machine,MAIN_SHA
from check_th02_sparks import fnv,signed
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--frames',type=int,default=2048);a=p.parse_args()
    cpu=Machine(a.main);events=[]
    def event(kind,*n):events.append((kind,*map(signed,n)))
    cpu.service(0x127e,lambda q:event(1,q[0]),4);cpu.service(0x12a8,lambda q:event(2),0)
    def dot(kind,q):event(kind,*struct.unpack('<hh',cpu.read(0x26f4,4)),q[0])
    cpu.service(0x3ec2,lambda q:dot(3,q),2,far=False);cpu.service(0x3e6a,lambda q:dot(4,q),2)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_dots.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    trace=hashlib.sha256();count=0;series=0
    try:
        for effects in range(2):
            cpu.byte(0x2bfc,effects)
            for params in range(5):
                cpu.call(0x3dde)
                for offset,n in zip((0x2580,0x2582,0x2584,0x2586),((32,24,255,0,127)[params],(1,4,-3,256,17)[params],(0,1,-7,256,63)[params],(32,24,48,16,1)[params])):cpu.word(offset,n)
                for f in range(a.frames):
                    events.clear();cpu.byte(0x2ba8,f%2);cpu.byte(0x2ba9,1-f%2);cpu.call(0x3ef4)
                    if f%2==0:cpu.call(0x3e1c,(16+f*31%420,8+f*17%380,f*23))
                    cpu.call(0x3f8a)
                    body=b''.join(struct.pack('<4H',*[n%65536 for n in(*q,*([0]*(4-len(q))))])for q in events)
                    row=[series,f,fnv(cpu.read(0x2580,378)),fnv(body),len(events)];expected=' '.join(map(str,row));actual=lua.stdout.readline()
                    if actual.split()!=expected.split():raise ValueError(dict(frame=count,expected=expected,actual=actual))
                    trace.update((expected+'\n').encode());count+=1
                series+=1
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_dots.lua',ROOT/'mod/GAME/original/pc98/th02_dots.lua',ROOT/'tools/official-six/th02_original_machine.py']
    report=dict(passed=True,main_sha256=MAIN_SHA,frames=count,series=series,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN的3DDE重置、3E1C新增、3EF4双页擦除、3F8A更新，原矢量及三角表实际执行；30×12字节及18字节全局、所有有序GRCG/点绘图请求。两种效果、五组速度/加速/旋转参数含BYTE溢出，像素函数为明确服务边界，不代表原生整关。')
    (ROOT/'tools/official-six/verification-th02-dots.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN移动点通过',count,'帧')
if __name__=='__main__':main()
