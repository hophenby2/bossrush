#!/usr/bin/env python3
"""原MAIN的45FC失效与4692全部图块重绘控制，像素拷贝为明确边界。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th02_original_machine import Machine,MAIN_SHA
from check_th02_sparks import fnv
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--cases',type=int,default=3072);a=p.parse_args();m=Machine(a.main);events=[]
    def event(*q):events.append(q)
    m.service(0x127e,lambda q:event(1,q[0]),4);m.service(0x12a8,lambda q:event(2),0)
    m.service(0x4419,lambda q:event(3,q[1],q[0]),4,far=False);m.service(0x4441,lambda q:event(4,q[0]),2,far=False)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_tiles.lua',str(a.cases),'render'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);trace=hashlib.sha256();requests=0
    try:
        for f in range(a.cases):
            m.write(0x4df6,bytes((i*17+f*31)%256 for i in range(1251)));m.byte(0x4e0e,f%3);m.word(0x28d4,f*13%400);events.clear()
            m.call(0x45fc,(f*29%560-64,f*37%464-48,(1,8,16,32,48,64,96,384)[f//3%8],(1,8,16,32,48,64,96,368)[f//24%8]));m.call(0x4692)
            body=b''.join(struct.pack('<4H',*[n%65536 for n in(*q,*([0]*(4-len(q))))])for q in events)
            row=f'{f} {fnv(m.read(0x4df6,1251))} {fnv(body)} {len(events)}';actual=lua.stdout.readline()
            if actual.split()!=row.split():raise ValueError(dict(case=f,expected=row,actual=actual))
            trace.update((row+'\n').encode());requests+=len(events)
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_tiles.lua',ROOT/'mod/GAME/original/pc98/th02_tiles.lua',ROOT/'tools/official-six/th02_original_machine.py']
    report=dict(passed=True,main_sha256=MAIN_SHA,cases=a.cases,requests=requests,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN 45FC失效后实际4692图块重绘控制，比较1251字节与所有GRCG/单块拷贝/清零请求。包括三种模式、全量标志严格==1、原列优先顺序与脏数组复位。4419/4441的实际像素拷贝为明确边界；滚动和原生完整MAIN尚未由此检查证明。')
    (ROOT/'tools/official-six/verification-th02-tiles-render.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN图块重绘通过',a.cases,'组，',requests,'条请求')
if __name__=='__main__':main()
