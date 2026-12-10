#!/usr/bin/env python3
"""直接执行原MAIN的击破爆炸数学/分支/错位控制，对照所有图形服务请求。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT
from th02_original_machine import Machine,MAIN_SHA
from check_th02_sparks import fnv,signed
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);a=p.parse_args();cpu=Machine(a.main);events=[]
    def event(kind,*values):events.append((kind,*[signed(n)for n in values]))
    cpu.service(0x127e,lambda q:event(1,q[0]),4);cpu.service(0x12a8,lambda q:event(2),0)
    cpu.service(0xb88,lambda q:event(4,*reversed(q)),8)
    cpu.service(0xfa52,lambda q:event(5,q[0]),0,argument_count=1)
    cpu.service(0x43b0,lambda q:event(6),0);cpu.service(0x1c341,lambda q:event(7,*reversed(q)),8);cpu.service(0x764,lambda q:event(8),0)
    cpu.service(0x1c287,lambda q:event(9,*reversed(q)),8);cpu.service(0x45fc,lambda q:event(10,*reversed(q)),8)
    cpu.service(0x4692,lambda q:event(11),0);cpu.service(0x3708,lambda q:event(12,*reversed(q)),6)
    cpu.service(0x1ef6,lambda q:event(13,struct.unpack('<H',cpu.read(0x52a,2))[0]),0)
    cpu.service(0x1e2c,lambda q:event(14,*reversed(q)),6)
    def output(u,port,size,value,user):assert port==0xa6 and size==1;event(3,value)
    cpu.u.hook_add(UC_HOOK_INSN,output,None,1,0,UC_X86_INS_OUT)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_explode.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    trace=hashlib.sha256();count=0;series=0
    try:
        points=[(x,y)for x in(16,200,415)for y in(1,112,383)]+[(-32768,32767),(32767,-32768)]
        for x,y in points:
            for angle in(0,32,64,255):
                for line in(0,399):
                    cpu.word(0x52a,83);cpu.byte(0x2bfd,7);cpu.byte(0xaa0,angle);cpu.word(0x28d4,line)
                    for frame in range(-1,63):
                        events.clear();cpu.byte(0x2ba8,frame%2);cpu.byte(0x2ba9,1-frame%2)
                        cpu.call(0xfff8,(x,y,frame),cs_image_base=0xfac0,far=False)
                        body=bytearray()
                        for q in events:body.extend(struct.pack('<5H',*[n%65536 for n in (*q,*([0]*(5-len(q))))]))
                        row=[series,frame,fnv(body),len(events),struct.unpack('<H',cpu.read(0x52a,2))[0],cpu.read(0x2bfd,1)[0]];expected=' '.join(map(str,row));actual=lua.stdout.readline()
                        if actual.split()!=expected.split():raise ValueError(dict(case=count,expected=expected,actual=actual))
                        trace.update((expected+'\n').encode());count+=1
                    series+=1
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    assert count==11*4*2*64
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_explode.lua',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th02_explode.lua']
    report=dict(passed=True,original_main=str(a.main),main_sha256=MAIN_SHA,cases=count,series=series,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='直接执行固定原MAIN的FFF8及内部FF91边栏清除，保留原整数三角表/乘法/移位和全部分支。记录真实A6访问页OUT、圈形请求、发散精灵/失效、GDC错位、PaletteTone和slowdown；原图形函数和声音作为服务边界，包含WORD坐标极值及负帧。不是圈形/精灵像素、音频或完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th02-explode.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN爆炸通过',count,'组')
if __name__=='__main__':main()
