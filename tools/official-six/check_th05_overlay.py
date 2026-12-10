#!/usr/bin/env python3
"""原MAIN TRAM淡入淡出、七关标题/BGM溶解、五类弹窗对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT,UC_X86_REG_AX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
    def text(tag,q):
        attribute,offset,segment,y,x=q;raw=bytearray();ptr=segment*16+offset
        while(v:=m.u.mem_read(ptr,1)[0])!=0:raw.append(v);ptr+=1;assert len(raw)<128
        events.append(tag+w(x,y,attribute,len(raw))+raw)
    m.service(0x1dbe,lambda q:text(b'g',q),10);m.service(0x2598,lambda q:text(b'j',q),10)
    for addr,tag in((0x1d7a,b'c'),(0x2540,b'k')):m.service(addr,lambda q,tag=tag:events.append(tag+w(*reversed(q))),8)
    m.service(0xc1f8,lambda q:events.append(b'M'+w(192)),0,far=False);m.service(0xc204,lambda q:events.append(b'C'+w(m.u.reg_read(UC_X86_REG_AX)>>8)),0,far=False)
    m.service(0xe51a,lambda q:events.append(b'b'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),m.u.reg_read(UC_X86_REG_CX))),0,far=False)
    m.service(0xbad2,lambda q:events.append(b'i'+w(q[0],q[1])+m.read(0x3502,4)),4,far=False)
    def port(u,port,size,value,user):
        if port==0x7c:assert value==0;events.append(b'O')
    m.u.hook_add(UC_HOOK_INSN,port,None,1,0,UC_X86_INS_OUT);m.write(0x41fc,w(0,0x6000));m.u.mem_write(0x60000,bytes(128))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_overlay.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(14):
            m.write(0x19ac,bytes(3));m.byte(0x1a0e,0);m.write(0x4aa0,bytes(28));m.byte(0x4ac2,0);m.word(0x4abe,0x6f83);m.word(0x4ac0,0x192e);m.byte(0x4abd,0);m.byte(0x576e,series%7);m.u.mem_write(0x6001f,bytes(((0,1,5)[series%3],)));m.write(0x142c,bytes(9))
            for at,offset,raw in((0x4ac8,0x1000,b'\x82\xa0'*(series+3)),(0x4acc,0x1100,b'A'*(series+5)),(0x4ad0,0x1200,b'\x82\xa2'*(series+1))):m.write(at,w(offset,0x6000));m.u.mem_write(0x60000+offset,raw+b'\0')
            for frame in range(1024):
                if frame==400:m.word(0x4abe,0x732a)
                elif frame==800:m.word(0x4abe,0x7020)
                if frame%113==0:m.byte(0x4abd,frame//113%5);m.word(0x4ac0,0x7459)
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x4ac4,struct.pack('<I',(frame*1234567+series)%4294967296));m.word(0x3516,frame*7%400);m.byte(0x351a,int(frame%97<91))
                for at in(0x4abe,0x4ac0):m.call(0xae10+struct.unpack('<H',m.read(at,2))[0],cs_image_base=0xae10,far=False,budget=1000000)
                m.call(0x11ee4,cs_image_base=0xae10,far=False)
                expected=m.read(0x19ac,3)+m.read(0x1a0e,1)+m.read(0x4aa0,28)+m.read(0x4abe,4)+m.read(0x4ac2,1)+m.read(0x142c,9)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-overlay-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);compared+=len(expected)
            print('TH05 overlay',series+1,'/14组，累计',(series+1)*1024,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_overlay.lua',ROOT/'tools/official-six/th05_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in('overlay','hud','score','draw','math')),a.repo/'src/main/hud/overlay.cpp',a.repo/'src/main/hud/overlay.hpp',a.repo/'src/main/hud/overlay_data.c',a.repo/'src/main/hud/overlay_data.h']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=14,frames=14*1024,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN overlay1/2完整入口及标题失效，实际运行strlen、滚动换算和HUD数字输出；比较全部淡入/标题/弹窗时钟、缓冲、位置、回调与有序CP932/外字/BB文字请求，覆盖七关、Demo分支、全五类弹窗和最小64帧替换。最终TRAM/VRAM像素及整局另验。')
    (ROOT/'tools/official-six/verification-th05-overlay.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN overlay通过14336帧')
if __name__=='__main__':main()
