#!/usr/bin/env python3
"""原MAIN四机体Bomb完整动画union及原绘制请求对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT,UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
    m.service(0x14c70,lambda q:events.append(b'D'+w(*reversed(q))),6);m.service(0x2e1a,lambda q:events.append(b'P'+w(*reversed(q))),10);m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0xe28a,lambda q:events.append(b'g'+w(*reversed(q))),4)
    for character,entry in enumerate((0x1049e,0x104ce,0x1052c,0x10596)):m.service(entry,lambda q,character=character:events.append(b'b'+w(character)),0,far=False)
    m.service(0x176b8,lambda q:events.append(b's'),0);m.service(0x2158,lambda q:events.append(b'p'+m.read(0x3da,2)),0);m.service(0xc1f8,lambda q:events.append(b'M'+w(192)),0,far=False);m.service(0xc204,lambda q:events.append(b'C'+w(m.u.reg_read(UC_X86_REG_AX)>>8)),0,far=False)
    for entry,tag,pop in((0x1a88,b'S',4),(0x100e,b'F',6),(0x10ae,b'R',6),(0xea6,b'B',8),(0x1ab8,b'V',6)):m.service(entry,lambda q,tag=tag:events.append(tag+w(*reversed(q))),pop)
    def port(u,port,size,value,user):
        if port==0x7c:assert value==0;events.append(b'O')
    m.u.hook_add(UC_HOOK_INSN,port,None,1,0,UC_X86_INS_OUT)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_bomb_draw.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(32):
            m.write(0x420e,bytes(544)if series<4 else bytes((i*13+series*7)%256 for i in range(544)));m.word(0x3da,100);m.byte(0x41da,7);m.write(0x3526,bytes((i*73+series*29+19)%256 for i in range(256)));m.word(0x3626,series*79%256)
            for frame in range(256):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x4207,frame);m.byte(0x5767,frame%4);m.byte(0x5768,frame%8);m.byte(0x576d,0);m.byte(0x36f2,frame%24);m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.call((0xfd17,0xff7b,0x1010d,0x102f9)[series%4],cs_image_base=0xae10,far=False,budget=1000000)
                expected=m.read(0x420e,544)+m.read(0x3da,2)+m.read(0x576d,1)+m.read(0x41da,1)+m.read(0x36f2,1)+m.read(0x3626,2)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-bomb-draw-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);compared+=len(expected)
            print('TH05 Bomb绘制',series+1,'/32组，累计',(series+1)*256,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_bomb_draw.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_bomb_draw.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',*(a.repo/('src/main/player/bomb_body/'+n+'.inl')for n in('reimu_draw','reimu_stars','marisa_draw','marisa_lasers','mima_draw','mima_circles')),a.repo/'src/main/player/yuuka_bomb_draw.cpp',a.repo/'src/main/player/yuuka_heart.cpp',a.repo/'src/main/player/bombanim.hpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=32,frames=8192,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN四机体Bomb完整绘制入口，实际执行星尾/激光/圆/心形与主随机环/极坐标；比较480字节共享union及其后64字节只读别名、调色板/圈色/阻止射击/随机游标与有序图形请求，覆盖灵梦错位初始化/最后节点越界读。背景硬件填充、图元最终像素及完整Bomb实战另验。')
    (ROOT/'tools/official-six/verification-th05-bomb-draw.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN Bomb绘制通过8192帧')
if __name__=='__main__':main()
