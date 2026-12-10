#!/usr/bin/env python3
"""原MAIN神绮63槽大玉云、运动、碰撞与消散绘制逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;expected=bytearray()
    m.service(0xc204,lambda q:events.append(b'C'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False);m.service(0x100e,lambda q:events.append(b'F'+w(*reversed(q))),6);m.service(0xbf62,lambda q:events.append(b'r'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_b6balls.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            for i in range(64):m.write(0xb3f4+i*26,bytes((i%3,i*13%256))+w(i*643%6400-128,i*427%6144-128,i*23,i*29,i-32,32-i,i*123,i*97,i*43,i*67,i*71)+bytes((i*17%128,i*31%256)))
            m.write(0x3712,struct.pack('<I',4294901760));m.write(0xc4c0,bytes(8));m.write(0x577e,struct.pack('<BBhh8B',18,116,0,0,7,2,5,8,3,6,0,38));m.byte(0x351a,1);m.write(0xc0aa,bytes(8*82))
            for frame in range(1024):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.byte(0x36f3,0);m.byte(0x5770,frame%256);m.word(0x3516,frame*3%400);m.byte(0x3f97,int(frame%101>=98));m.byte(0x3f96,int(frame%137>=132))
                m.byte(0xb3f5,(frame*7+series*13)%256);m.write(0xb3f6,w(frame*41%6144,frame*43%5888));m.word(0xb406,(200,201,204,207)[frame//17%4]);m.word(0xb408,frame%100);m.word(0xb404,frame%3);m.byte(0xb40c,frame%256)
                if frame%3==0:m.call(0x1aa7e,cs_image_base=0x15270,far=False)
                m.call(0x1aacf,cs_image_base=0x15270,far=False);m.call(0x12ff5,cs_image_base=0xae10,far=False)
                expected=m.read(0xb3f4,64*26)+m.read(0x36f3,1)+m.read(0xc4c0,8)+m.read(0x3712,4)+m.read(0x577e,14)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-b6balls-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05神绮大玉',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_b6balls.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('b6balls','cheetos','math','bullets')),*(a.repo/('src/main/boss/shinki/'+n)for n in ('shinki.cpp','shinki.hpp','balls_update_body.inl','custombullets_render.cpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN神绮63大玉槽及模板、完整26字节保留、游玩表现速度调整、48像素聚集云/云结束的同帧运动、普通/消弹/碰撞后的消散、逐个云圈和大玉绘制。最终图形像素为明确服务边界，蛇弹尾迹在本组为空；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-b6balls.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN神绮大玉通过',frames,'帧')
if __name__=='__main__':main()
