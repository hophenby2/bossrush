#!/usr/bin/env python3
"""原MAIN完整HUD、十进制增量分数和resident最高分结转对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0
    def string_request(tag,q):
        attribute,offset,segment,y,x=q;data=bytearray();ptr=segment*16+offset
        while (v:=m.u.mem_read(ptr,1)[0])!=0:data.append(v);ptr+=1;assert len(data)<=80
        events.append(tag+w(x,y,attribute,len(data))+data)
    m.service(0x1dbe,lambda q:string_request(b'g',q),10);m.service(0x2598,lambda q:string_request(b'j',q),10);m.service(0x1d7a,lambda q:events.append(b'c'+w(*reversed(q))),8)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_hud.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            m.write(0x3702,bytes((i+series)%10 for i in range(8)));m.byte(0x3709,(0,9,96,255)[series%4]);m.write(0x370a,bytes((i+series+1)%10 for i in range(8)));m.byte(0x1373,0);m.byte(0x13ce,0);m.word(0x1a5e,0);m.write(0x142c,bytes(9));m.byte(0x4abd,3);m.word(0x4ac0,0x1234);m.byte(0x3f97,0);m.write(0x41fc,w(0,0x6000));m.u.mem_write(0x60000,bytes(128));m.u.mem_write(0x60044,bytes((i+series+2)%10 for i in range(8)))
            for frame in range(512):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2)
                if frame%101==0:m.write(0x3712,struct.pack('<II',(0,1,31,32,195552,4294967295,65536)[(frame//101+series)%7],series%2*65536+frame%65536))
                m.byte(0x36f6,frame%129);m.byte(0x5773,frame%4);m.byte(0x576f,frame%5);m.word(0x3f98,frame*131%65536);m.byte(0x4ad4,(frame+series)%256);m.byte(0x4ad5,(frame*3+series)%256);m.byte(0x36f0,frame%129);m.byte(0x36f1,frame%10);m.byte(0x36f5,frame%256);m.word(0x1e7e,frame*139%65536)
                if frame%32==0:m.call(0xd323,cs_image_base=0xae10,budget=1000000)
                else:
                    for addr in(0xd035,0xd0e9,0xd1a2,0xd1cd,0xd23e,0xd255):m.call(addr,cs_image_base=0xae10)
                m.call(0xd4f2,cs_image_base=0xae10,far=False);m.call(0x1c4f6,(frame%167-15,128),cs_image_base=0x15270,far=False)
                m.call(0x158aa,(5,7,frame*257%65536,161),cs_image_base=0x15270);value=(frame*1234567+series)%4294967296;m.call(0x158c4,(7,9,value>>16,value%65536),cs_image_base=0x15270)
                if frame==511:m.call(0xcfc6,cs_image_base=0xae10,far=False)
                expected=m.read(0x3702,16)+bytes(m.u.mem_read(0x60044,8))+m.read(0x3712,8)+m.read(0x1373,1)+m.read(0x13ce,1)+m.read(0x3f97,1)+m.read(0x4abd,1)+m.read(0x4ac0,2)+m.read(0x1a5e,2)+m.read(0x142c,9)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-hud-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05 HUD/分数',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_hud.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('hud','score','math')),*(a.repo/('src/main/hud/'+n)for n in ('combined.cpp','score.asm','numbers.asm','bar.asm','hp.cpp','colors_and_hp.c','stat_labels.c','rank_labels.c'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN完整HUD入口、资源库存含全部BYTE/有符号显示、点数/梦值/Power/擦弹/HP条、两种整数显示，逐位AAA增量分数与resident最高分结转。比较全部分数/9字节共享数字缓冲、HUD状态/副作用与有序外字/CP932文本请求；覆盖高位溢出、零条首格回卷、满梦弹消与所有机体/难度标题。最终TRAM/字体像素和完整关卡未在此证明。')
    (ROOT/'tools/official-six/verification-th05-hud.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN HUD/分数通过',frames,'帧')
if __name__=='__main__':main()
