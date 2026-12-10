#!/usr/bin/env python3
"""原MAIN master图元实际显存掩码像素与整数光栅对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_MEM_WRITE
from unicorn.x86_const import UC_X86_REG_ES,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);m.write(0x36c,w(32,383,415,16,367,383,0xa850,367*80));plane=bytearray(32768);trace=hashlib.sha256();coverage=[0]*4
    def write(u,access,address,size,value,user):
        offset=address-0xa8000
        if 0<=offset and offset+size<=32768:
            for i in range(size):plane[offset+i]|=value>>(i*8)&255
    m.u.hook_add(UC_HOOK_MEM_WRITE,write,None,0xa8000,0xaffff)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_graphics.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for i in range(8192):
            prefix=process.stdout.read(2);assert len(prefix)==2,process.stderr.read().decode();raw=process.stdout.read(struct.unpack('<H',prefix)[0]);actual=process.stdout.read(32768);args=struct.unpack('<'+'h'*(len(raw)//2),raw);kind=args[0];plane[:]=bytes(32768);m.u.reg_write(UC_X86_REG_EFLAGS,2);m.u.reg_write(UC_X86_REG_ES,0xa800)
            if kind==0:
                count=args[1]
                if count:m.u.mem_write(0x60000,raw[4:]);m.call(0x18b4,(0x6000,0,count),budget=1000000)
            else:m.call((0,0x1716,0x10ae,0x100e)[kind],tuple(args[1:]),budget=1000000)
            if actual!=plane:
                failure=Path(tempfile.mkdtemp(prefix='th05-graphics-mismatch-'));(failure/'expected.bin').write_bytes(plane);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(case=i,input=args,first_difference=next((j for j,(x,y)in enumerate(zip(actual,plane))if x!=y),None),failure=str(failure)))
            trace.update(raw);trace.update(plane);coverage[kind]+=1
            if i%1024==1023:print('TH05 master图元',i+1,'/8192组像素一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_graphics.lua',ROOT/'tools/official-six/th05_original_machine.py',*(ROOT/('mod/GAME/original/pc98/'+n+'.lua')for n in('th05_graphics','th05_polygon','th05_math','th04_circles','th04_grcg','th04_vm'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=8192,coverage=coverage,compared_bytes=8192*32768,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN真实master凸多边形、裁切线、圆及实心圆，捕获全部实际VRAM mask写入并合成最终32768字节掩码面；比较整数DDA/边端点/裁切/像素。仅证明图元覆盖掩码，GRCG色平面和整局原生画面另验。')
    (ROOT/'tools/official-six/verification-th05-graphics.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN master图元8192组通过')
if __name__=='__main__':main()
