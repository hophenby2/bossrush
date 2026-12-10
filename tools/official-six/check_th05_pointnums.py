#!/usr/bin/env python3
"""原MAIN得点数字及圆环：全池、有效列表和原GRCG服务请求对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_EFLAGS,UC_X86_INS_OUT
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0
    def digit(q):
        events.append(b'p'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),m.u.reg_read(UC_X86_REG_CX)));m.u.reg_write(UC_X86_REG_DX,(m.u.reg_read(UC_X86_REG_DX)+8)%65536)
    m.service(0xbe3a,digit,0,far=False);m.service(0xc204,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    m.service(0x10ae,lambda q:events.append(b'r'+w(*reversed(q))),6)
    m.service(0xbad2,lambda q:events.append(b't'+w(*q,*struct.unpack('<HH',m.read(0x3502,4)))),4,far=False)
    m.hooks.append(m.u.hook_add(UC_HOOK_INSN,lambda u,port,size,value,data:events.append(b'o'+w(port,value)),None,1,0,UC_X86_INS_OUT))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_pointnums.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(4):
            m.call(0xe16e,cs_image_base=0xae10,far=False)
            for i in range(280):m.write(0x9f04+i*16,bytes((i%4,i*13%256))+w(i*37%6144,i*43%5888-128,i*31,(i%5+2)*8)+bytes((i%10,(i+1)%10,(i+2)%10,(i+3)%10,(i+4)%10,i*7%256)))
            for i in range(8):m.write(0x9eb4+i*10,bytes((i%4,i*53%256))+w(i*41,i*47,i*71-128,8 if i%2==0 else -8))
            for frame in range(512):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x351a,frame//19%2);m.word(0x3516,frame%400)
                for j in range(20 if frame<16 else 2):m.call(0x16e28 if (j+frame)%2 else 0x16e42,(frame*71%6400-128,frame*89%6144-128,(frame*1021+j*139+series)%65536),cs_image_base=0x15270,far=False)
                if frame%3==0:m.call(0xe2d6 if frame%2 else 0xe28a,(frame*79%8192-1024,frame*97%8192-1024),cs_image_base=0xae10)
                m.call(0xe1a6,cs_image_base=0xae10,far=False);m.call(0xe322,cs_image_base=0xae10,far=False)
                if frame%4==0:m.call(0xe216,cs_image_base=0xae10,far=False,budget=1000000);m.byte(0x41da,(frame+series)%16);m.call(0xe358,cs_image_base=0xae10,far=False)
                m.word(0x3502,91);m.call(0xe17a,cs_image_base=0xae10,far=False)
                alive=m.read(0x3fa6,562);end=next(i+2 for i in range(0,562,2)if alive[i:i+2]==b'\0\0')
                expected=m.read(0x9f04,4480)+m.read(0x9eb4,80)+m.read(0x3fa4,2)+m.read(0x41d8,2)+m.read(0x3502,4)+alive[:end]+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-pointnums-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05得点/圆环',series+1,'/4组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_pointnums.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('pointnums','circles','math')),*(a.repo/('src/main/pointnum/'+n)for n in ('init.inl','digits_register.asm','add.asm','update.asm','render.asm','invalidate.asm')),a.repo/'src/main/effects/circles.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=4,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN 280×16字节得点数字的初始化/十进制编码/环回写入/更新、有效列表与首黄色指针、GRCG四平面颜色和数字/背景失效请求，另比较8×10字节圆环生成/更新/绘制请求。含满池覆盖、BYTE年龄回卷、负坐标的原C除法和原滚动转换。数字位图、圆像素与图块最终写入为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-pointnums.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN得点/圆环通过',frames,'帧')
if __name__=='__main__':main()
