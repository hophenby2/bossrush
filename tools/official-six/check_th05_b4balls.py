#!/usr/bin/env python3
"""原MAIN雪弹63槽分配、运动、反击与绘制闪光的逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;expected=bytearray()
    damage=[0]
    m.service(0x13683,lambda q:(events.append(b'q'+m.read(0xc4c0,8)+w(damage[0])),m.u.reg_write(UC_X86_REG_AX,damage[0])),0)
    m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0x17204,lambda q:events.append(b'b'+m.read(0x577e,14)),0,far=False)
    m.service(0xbf62,lambda q:events.append(b'r'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_b4balls.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            for i in range(64):m.write(0xb3f4+i*26,bytes((i%3,i*13%256))+w(i*643%6400-128,i*427%6144-128,i*23,i*29,i-32,32-i,i*123,i*97,i*43,i*67,i*71)+bytes((i*17%128,i*31%256)))
            m.write(0x3712,struct.pack('<I',4294901760));m.write(0xc4c0,bytes(8));m.write(0x577e,struct.pack('<BBhh8B',18,116,0,0,7,2,5,8,3,6,0,38));m.byte(0x351a,1)
            for frame in range(1024):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.byte(0x36f3,0);m.byte(0x5770,frame%256);m.word(0x3516,frame*3%400);damage[0]=(0,1,7,256,65535,32768,32767,512)[(frame//23+series)%8]
                m.byte(0xb3f5,(frame*7+series*13)%256);m.write(0xb3f6,w(frame*41%6144,frame*43%5888));m.word(0xb406,(212,208,220,224)[frame//17%4]);m.word(0xb408,frame%100);m.word(0xb404,frame%3);m.byte(0xb40c,frame%256)
                if frame%128==127:m.call(0x183d5,cs_image_base=0x15270,far=False)
                if frame%3==0:m.call(0x183f0,cs_image_base=0x15270,far=False)
                m.call(0x18459,cs_image_base=0x15270,far=False);m.call(0x108df,cs_image_base=0xae10,far=False)
                expected=m.read(0xb3f4,64*26)+m.read(0x36f3,1)+m.read(0xc4c0,8)+m.read(0x3712,4)+m.read(0x577e,14)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-b4balls-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05雪弹',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_b4balls.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('b4balls','cheetos','math','bullets')),*(a.repo/('src/main/boss/mai_yuki/'+n)for n in ('b4ball_spawn.cpp','b4ball_update.cpp','b4ball_render.cpp','b4ball.hpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN雪弹63活动槽及模板：分配/完整26字节保留/游玩表现速度/运动/原16位射击伤害/反击发弹/550计分/死亡减速与四帧消散/滚动绘制/绘制复位伤害。原射击返回、声音与最终精灵像素为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-b4balls.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN雪弹通过',frames,'帧')
if __name__=='__main__':main()
