#!/usr/bin/env python3
"""直接执行原MAIN聚集圈生成/更新/绘制，比较16槽全记录及有效8槽服务请求。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();total=0;compared=0
    m.service(0x17204,lambda q:events.append(b'b\0'+m.read(0x577e,14)),0,far=False);m.service(0x17218,lambda q:events.append(b'b\2'+m.read(0x577e,14)),0,far=False)
    m.service(0x15312,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    m.service(0x15332,lambda q:events.append(b'p'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX))),0,far=False)
    radii=(0,1,31,32,33,1024,32767,-32768);counts=(-1,0,1,2,8,17,127,257)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_gather.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            m.write(0x9bfa,bytes(16*38));m.write(0x577e,bytes(14));m.write(0x36fe,bytes(4))
            for i in range(8,16):m.byte(0x9bfa+i*38,1);m.byte(0x9bfa+i*38+1,i);m.word(0x9bfa+i*38+2,i*23);m.word(0x9bfa+i*38+4,i*31);m.word(0x9bfa+i*38+14,i*47)
            for frame in range(512):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x351a,1);m.word(0x3516,frame%400)
                t=w(frame*13%6400-128,frame*17%6144-128,frame%65-32,32-frame%65,radii[(frame//7+series)%8],counts[(frame//11+series)%8])+bytes((frame*31%256,frame*7%256));m.write(0x9ea6,t)
                if frame%2==0:
                    b=struct.pack('<BBhh8B',(0,16,254,255)[frame//2%4],frame%256,-100,100,frame*3%256,frame%11,7,3,4,2,frame%256,42);m.write(0x577e,b)
                    m.call(0x16f8b if frame%3==0 else 0x16ff5,cs_image_base=0x15270,far=False)
                if frame%19<6:m.call(0x1705d,(frame%19,0x12ff,0x1234),cs_image_base=0x15270,far=False)
                m.call(0x170a2,cs_image_base=0x15270);m.call(0x17140,cs_image_base=0x15270,budget=1000000)
                expected=m.read(0x9bfa,16*38)+m.read(0x577e,14)+m.read(0x36fe,4)+m.read(0x9ea6,14)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-gather-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);total+=1;compared+=len(expected)
            print('TH05聚集',series+1,'/8组，',total,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_gather.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_gather.lua',ROOT/'mod/GAME/original/pc98/th05_bullets.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/gather/gather.cpp',a.repo/'src/main/gather/copy_from_bullet.cpp',a.repo/'src/main/gather/copy_to_bullet.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际原MAIN聚集圈生成/三层生成/更新/绘制，逐帧比较16×38字节、未遍历8槽尾部、模板/绘制点和全部GRCG颜色/点/普通或特殊发弹请求。包含半径符号/0、零/负/超过128环点、原短除法和BYTE角差；原运动、三角及滚动转换直接执行，像素和最终子弹生成仅为服务边界。不代表TH05完整道中或原生验收。')
    (ROOT/'tools/official-six/verification-th05-gather.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN聚集通过',total,'帧')
if __name__=='__main__':main()
