#!/usr/bin/env python3
"""原版MAIN.EXE能量柱12槽的完整生成/失效/更新/碰撞执行对照。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from th02_original_machine import Machine,MAIN_SHA
from check_th02_sparks import fnv,signed
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--frames',type=int,default=1024);a=p.parse_args()
    cpu=Machine(a.main);events=[]
    def event(kind,*values):events.append((kind,*[signed(n)for n in values]))
    cpu.service(0x45fc,lambda q:event(1,*reversed(q)),8);cpu.service(0x3708,lambda q:event(2,*reversed(q)),6)
    cpu.service(0x3146,lambda q:event(3,*reversed(q)),6);cpu.service(0xfa52,lambda q:event(4,q[0]),0,argument_count=1)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_pillars.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    trace=hashlib.sha256();count=0;cases=0
    try:
        for start in(0,65530,4294967280):
            for scroll_mode in range(2):
                cpu.call(0x129dd,cs_image_base=0xfac0);cpu.call(0x129fc,cs_image_base=0xfac0)
                assert struct.unpack('<4H',cpu.read(0x6002,8))==(0x2fbd,0x1fac,0x30de,0x1fac)
                for frame in range(a.frames):
                    events.clear();stage_frame=(start+frame)%4294967296;scroll=(frame if scroll_mode==0 else 399-frame)%400
                    cpu.write(0x2ba2,struct.pack('<I',stage_frame));cpu.word(0x28d4,scroll);cpu.word(0x2b86,40+(frame//32*47)%330);cpu.word(0x2b88,16+(frame//64*67)%300);cpu.byte(0x2b94,0)
                    cpu.call(0x12a7d,cs_image_base=0xfac0)
                    if frame%97==0:cpu.byte(0x6000,(0,16,64,255)[frame//97%4])
                    if frame%7==0:
                        duration=(0,1,8,64,160,-1)[frame//7%6];cpu.call(0x12a19,((frame*29)%440,(frame*7)%400-16,duration,111+frame%3),cs_image_base=0xfac0,far=False)
                    cpu.call(0x12b9e,cs_image_base=0xfac0)
                    body=bytearray()
                    for q in events:body.extend(struct.pack('<5H',*[n%65536 for n in (*q,*([0]*(5-len(q))))]))
                    row=[cases,frame,fnv(cpu.read(0x5f6c,149)),fnv(body),len(events),cpu.read(0x2b94,1)[0]];expected=' '.join(map(str,row));actual=lua.stdout.readline()
                    if actual.split()!=expected.split():raise ValueError(dict(frame=count,expected=expected,actual=actual))
                    trace.update((expected+'\n').encode());count+=1
                cases+=1
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    assert count==6*a.frames
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_pillars.lua',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th02_pillars.lua']
    report=dict(passed=True,original_main=str(a.main),main_sha256=MAIN_SHA,frames=count,series=6,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='直接执行原MAIN的129DD初始化、129FC函数指针安装、12A19生成、12A7D失效和12B9E更新/内部12AE2绘制/碰撞。仅图块失效、原精灵像素和声音为服务边界；12×12字节、cur坐标和蓄力默认值全部149字节与有序请求逐帧对照，包含零/负时长、四种蓄力值、32位时钟边界和玩家受弹；不是完整关卡或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-pillars.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN能量柱通过',count,'帧')
if __name__=='__main__':main()
