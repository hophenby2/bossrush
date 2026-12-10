#!/usr/bin/env python3
"""原MAIN七关Boss背景、神绮粒子/线条、EX六芒星对照。"""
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
    m.service(0xc1f8,lambda q:events.append(b'M'+w(192)),0,far=False);m.service(0xc1fe,lambda q:events.append(b'M'+w(128)),0,far=False);m.service(0xc204,lambda q:events.append(b'C'+w(m.u.reg_read(UC_X86_REG_AX)>>8)),0,far=False)
    for addr,tag in((0xbbec,b'a'),(0xbd4e,b't'),(0xbdae,b'r'),(0xc6a4,b'z'),(0xc6c6,b'f')):m.service(addr,lambda q,tag=tag:events.append(tag),0,far=False)
    for addr,index in((0x14aaa,0),(0xc41e,1),(0xbf24,2),(0xc42c,3)):m.service(addr,lambda q,index=index:events.append(b'F'+w(index)),0,far=False)
    for addr,tag in((0xf968,b'b'),(0xf9ec,b'i')):m.service(addr,lambda q,tag=tag:events.append(tag+w(q[0])),2,far=False)
    m.service(0x109f0,lambda q:events.append(b'B'+w(*reversed(q))),6,far=False);m.service(0x14c70,lambda q:events.append(b'D'+w(*reversed(q))),6)
    m.service(0x1716,lambda q:events.append(b'L'+w(*reversed(q))),8);m.service(0x10ae,lambda q:events.append(b'R'+w(*reversed(q))),6);m.service(0x1a88,lambda q:events.append(b'S'+w(*reversed(q))),4)
    m.service(0xc21e,lambda q:events.append(b'P'+w(m.u.reg_read(UC_X86_REG_CX),m.u.reg_read(UC_X86_REG_AX),q[0])),2,far=False)
    def port(u,port,size,value,user):
        if port==0x7c:assert value==0;events.append(b'O')
    m.u.hook_add(UC_HOOK_INSN,port,None,1,0,UC_X86_INS_OUT)
    entries=(0x10a17,0x10a7f,0x10b0b,0x10b97,0x10c29,0x11411,0x11666)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_boss_background.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(14):
            name=series%7;m.write(0x1988,bytes.fromhex('0000ff0000000000000000'));m.write(0x444c,bytes(568+1024));m.write(0x36fe,bytes(4));m.write(0x443c,bytes(8));m.word(0x4448,0x4321);m.byte(0x4444,7);m.word(0xc692,0x1234);m.write(0x3526,bytes((i*73+series*29+19)%256 for i in range(256)));m.word(0x3626,series*79%256)
            for frame in range(4096):
                if name==5:
                    if frame<64:phase,pf=0,frame
                    elif frame<128:phase,pf=1,frame-64
                    elif frame<640:phase,pf=2,frame-128
                    elif frame<1152:phase,pf=3,frame-640
                    elif frame<2432:phase,pf=4+(frame-1152)//320,frame-1152
                    elif frame<3712:phase,pf=8+(frame-2432)//320,frame-2432
                    else:phase,pf=12,frame-3712
                elif name==6:phase,pf=(0,frame)if frame<64 else(1,frame-64)if frame<128 else(2+(frame-128)//256,frame-128)
                else:phase=(0,1,2,253,254,255)[frame//128%6];pf=frame%128 if series<7 else(-32768,-4,-1,0,1,2,3,31,32,63,64,1023,32767)[frame%13]
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x5ac9,phase);m.word(0x5aca,pf);m.byte(0x5766,frame%2);m.byte(0x5767,frame%4);m.call(entries[name],cs_image_base=0xae10,far=False,budget=1000000)
                expected=m.read(0x1988,1)+m.read(0x198a,3)+m.read(0x198e,5)+m.read(0x444c,568+1024)+m.read(0x36fe,4)+m.read(0x443c,8)+m.read(0x4444,1)+m.read(0x4448,2)+m.read(0x3626,2)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-boss-background-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(series=series,frame=frame,phase=phase,pf=pf,length=(len(actual),len(expected)),first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);compared+=len(expected)
            print('TH05 Boss背景',series+1,'/14组，累计',(series+1)*4096,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_boss_background.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_boss_background.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/boss/background.cpp',a.repo/'src/main/boss/background.hpp',a.repo/'src/main/boss/shinki/background_rules.h',a.repo/'src/main/boss/exalice/hexagram_rules.hpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=14,frames=14*4096,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN七种Boss背景入口，实际执行主随机环与极坐标；比较4×20线条历史、64粒子全部状态、初始化/方向/缩放时钟、共享绘制点/三角点/BB状态、随机游标及有序图形请求，覆盖神绮A/B/C/D演变和EX六芒星翻转。贴图/BB/图块/颜色填充与master图元为明确服务边界，最终像素和完整原生游戏另验。')
    (ROOT/'tools/official-six/verification-th05-boss-background.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN Boss背景通过57344帧')
if __name__=='__main__':main()
