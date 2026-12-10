#!/usr/bin/env python3
"""原MAIN E40E完整子弹/聚集背景失效函数的2048组请求对照。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];m.service(0xbad2,lambda q:events.append(w(*q,*struct.unpack('<HH',m.read(0x3502,4)))),4,far=False)
    trace=hashlib.sha256();compared=0;requests=0;process=subprocess.Popen(['luajit','tools/official-six/check_th05_invalidate.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for test in range(2048):
            events.clear();m.byte(0x3f97,20 if test%3==0 else 0);m.byte(0x3f96,int(test%7==0));m.write(0x5f2a,bytes(12800));m.write(0x9bfa,bytes(16*38))
            for i in range(400):m.byte(0x5f2a+i*32,(test+i)%4);m.byte(0x5f2a+i*32+18,(test*3+i)%21);m.write(0x5f2a+i*32+6,w(i*919+test*137,i*727-test*127))
            for i in range(16):m.byte(0x9bfa+i*38,(test+i)%4);m.word(0x9bfa+i*38+14,test*887+i*1281);m.write(0x9bfa+i*38+6,w(i*1231+test*23,i*1711-test*31))
            m.call(0xe40e,cs_image_base=0xae10,far=False,budget=1000000);expected=m.read(0x3502,4)+w(len(events))+b''.join(events)
            prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length);assert actual==expected,dict(test=test,first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None))
            trace.update(expected);compared+=len(expected);requests+=len(events)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_invalidate.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_bullets.lua',ROOT/'mod/GAME/original/pc98/th05_gather.lua',a.repo/'src/main/bullet/gather_invalidate.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=2048,requests=requests,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN E40E..E4B6完整失效函数。比较180小玉/220大玉、不同生成状态与zap/clear情况下的所有请求、聚集全部16槽与逻辑右移的负半径矩形，以及最后共享宽高。背景图块写入仅为服务边界；不是原生游戏画面或完整TH05验收。')
    (ROOT/'tools/official-six/verification-th05-invalidate.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN背景失效通过2048组，',requests,'请求')
if __name__=='__main__':main()
