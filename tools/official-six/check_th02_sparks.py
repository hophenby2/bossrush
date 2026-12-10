#!/usr/bin/env python3
"""直接执行原MAIN.EXE火花新增、更新和ASM失效函数，核对完整64槽与所有请求。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th02_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def fnv(raw):
    h=2166136261
    for n in raw:h=((h^n)*16777619)&0xffffffff
    return h
def signed(n):return(n+32768)%65536-32768
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--frames',type=int,default=1024);a=p.parse_args()
    cpu=Machine(a.main);events=[]
    def event(kind,*values):events.append((kind,*[signed(n)for n in values]))
    cpu.service(0x45fc,lambda q:event(1,*reversed(q)),8)
    cpu.service(0x127e,lambda q:event(2,q[0]),4)
    cpu.service(0x12a8,lambda q:event(3),0)
    cpu.service(0x123a,lambda q:event(4,*reversed(q)),4)
    cpu.service(0x415a,lambda q:event(5,*reversed(q)),6,far=False)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_sparks.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    count=0;trace=hashlib.sha256();cases=0
    try:
        for rank in range(5):
            for effects in range(2):
                interval=7 if effects else 1;age_max=24 if effects else 48;cpu.byte(0x3cdc,age_max)
                for i in range(64):
                    cpu.byte(0x37d0+i*20,0);cpu.byte(0x37d0+i*20+16,(i*17+23)%256);cpu.byte(0x37d0+i*20+17,(i*7+3)%64);cpu.byte(0x37d0+i*20+19,14 if i&interval==0 else 0)
                for frame in range(a.frames):
                    events.clear();cpu.byte(0x2ba8,frame%2);cpu.byte(0x2ba9,1-frame%2);cpu.word(0x28d4,frame%400);cpu.word(0x109a,frame%17-8)
                    cpu.call(0x4288)
                    if frame%3==0:
                        n=(0,1,8,16,32,64,65,-1)[frame//3%8];cpu.call(0x4090,((frame*29)%440,(frame*31)%900,frame%256,n,frame//3%2))
                    cpu.call(0x41aa)
                    body=bytearray()
                    for q in events:body.extend(struct.pack('<5H',*[n%65536 for n in (*q,*([0]*(5-len(q))))]))
                    row=[cases,frame,fnv(cpu.read(0x37d0,1280)),fnv(body),len(events),struct.unpack('<H',cpu.read(0x2804,2))[0]]
                    actual=lua.stdout.readline();expected=' '.join(map(str,row))
                    if actual.split()!=expected.split():raise ValueError(dict(frame=count,expected=expected,actual=actual))
                    trace.update((expected+'\n').encode());count+=1
                cases+=1
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    assert count==10*a.frames
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_sparks.lua',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th02_sparks.lua']
    report=dict(passed=True,original_main=str(a.main),main_sha256=MAIN_SHA,frames=count,series=10,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='直接执行固定原版MAIN.EXE的4090火花生成、41AA更新和4288失效，连同原F562矢量函数及原三角表；标准MZ重定位。仅GRCG、点/精灵像素及图块失效为请求服务边界。逐帧比较64×20字节与全部有序请求，包含覆盖环、双页、0/负/超64生成数、单次Y回卷和两种效果配置；不代表完整MAIN场景或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-sparks.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN火花池通过',count,'帧')
if __name__=='__main__':main()
