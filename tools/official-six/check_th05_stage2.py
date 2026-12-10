#!/usr/bin/env python3
"""原MAIN二面背景擦除/渐变/粒子及原随机流对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT,UC_X86_REG_AX,UC_X86_REG_CX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
    m.service(0x1a88,lambda q:events.append(b'S'+w(*reversed(q))),4);m.service(0x1ee2,lambda q:events.append(b'g'+w(q[0])),2);m.service(0xbd38,lambda q:events.append(b'i'),0,far=False);m.service(0xc21e,lambda q:events.append(b'P'+w(m.u.reg_read(UC_X86_REG_CX),m.u.reg_read(UC_X86_REG_AX),q[0])),2,far=False)
    def port(u,port,size,value,user):
        if port==0x7c:assert value==0;events.append(b'O')
    m.u.hook_add(UC_HOOK_INSN,port,None,1,0,UC_X86_INS_OUT)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_stage2.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            m.write(0x1994,bytes(4));m.byte(0x4a84,0);m.byte(0x351a,1);m.word(0x3da,100);m.write(0x264a,bytes((47,47,235)));m.write(0xb3f4,bytes(64*26));m.write(0x418,struct.pack('<I',0x12345678+series*907));m.write(0x3526,bytes((i*73+series*29+19)%256 for i in range(256)));m.word(0x3626,series*79%256)
            for i in range(64):m.word(0xb3f4+i*26+14,i*43)
            m.write(0x511a,w(*(i*17%65536 for i in range(800))))
            for frame in range(8192):
                phase=2+frame//2048 if series%2 and 1024<=frame%2048<1152 else 1 if series>=4 and 900<=frame%1024<964 else 0
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.word(0x5764,frame);m.byte(0x5766,frame%2);m.byte(0x5767,frame%4);m.word(0x3516,frame*7%400);m.byte(0x576d,0);m.byte(0x5ac9,phase);m.word(0x5aca,frame%64);m.call(0x118ec,cs_image_base=0xae10,far=False,budget=1000000)
                expected=m.read(0x1994,4)+m.read(0x4a84,1)+m.read(0x351a,1)+m.read(0x576d,1)+m.read(0x3da,2)+m.read(0x264a,3)+m.read(0x418,4)+m.read(0x3626,2)+m.read(0x511a,1600)+m.read(0xb3f4,64*26)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-stage2-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(series=series,frame=frame,phase=phase,length=(len(actual),len(expected)),first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);compared+=len(expected)
            print('TH05二面背景',series+1,'/8组，累计',(series+1)*8192,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_stage2.lua',ROOT/'tools/official-six/th05_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in('stage2','draw','cheetos','math')),*(a.repo/('src/main/stage/'+n)for n in('stage2_update.cpp','particle_init.cpp','stage2_transition_rules.hpp','background2.hpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=8*8192,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN二面背景完整绘制入口及真实粒子初始化、IRand/随机环/极坐标；比较64×26字节custom池、25×32图块环、色0/调色板时钟、全部转向周期、Boss暂停窗口和滚动请求。master单色精灵/EGC/最终像素与整局另验。')
    (ROOT/'tools/official-six/verification-th05-stage2.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN二面背景通过65536帧')
if __name__=='__main__':main()
