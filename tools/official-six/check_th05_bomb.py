#!/usr/bin/env python3
"""原MAIN四机体Bomb启动/死亡窗口/控制/梦值衰减和表现值边界对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;expected=bytearray()
    for value in range(256):
        for bound in(0,16,24,44,48,32,127,128,255):
            m.byte(0x5771,bound);m.byte(0x5772,bound)
            for delta in(0,1,2,4,127,128,255):
                for entry in(0xcf94,0xcf7a):m.byte(0x5770,value);m.call(entry,(delta,),cs_image_base=0xae10);expected.extend(m.read(0x5770,1))
    assert subprocess.check_output(['luajit','tools/official-six/check_th05_bomb.lua','--perf'],cwd=ROOT)==expected;trace.update(expected);compared+=len(expected)
    m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0xd0e9,lambda q:events.append(b'b'+m.read(0x4ad5,1)+b'\0'),0);m.service(0xd1cd,lambda q:events.append(b'h'+m.read(0x36f6,1)+b'\0'),0);m.service(0x1ee2,lambda q:events.append(b'g'+w(q[0])),2);m.service(0xf968,lambda q:events.append(b't'+w(q[0])),2,far=False)
    for character,entry in enumerate((0xfd17,0xff7b,0x1010d,0x102f9)):m.service(entry,lambda q,character=character:events.append(b'd'+w(character,m.read(0x4207,1)[0])),0,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_bomb.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for character in range(4):
            for stage in(0,5,6):
                for rank in range(5):
                    m.byte(0x5773,character);m.byte(0x576e,stage);m.byte(0x36f4,(0,1,32,33,40)[rank]);m.byte(0x4ad5,3);m.byte(0x36f3,1);m.byte(0x36ef,72);m.byte(0x36ee,64);m.byte(0x4206,rank%2);m.byte(0x4207,rank*53);m.byte(0x5770,255);m.byte(0x5772,(16,24,44,48,32)[rank]);m.byte(0x36f6,128);m.word(0x3da,100);m.byte(0x576d,0);m.byte(0x3f97,0);m.byte(0x1e84,0);m.byte(0x351a,1);m.word(0x3508,0x1234);m.word(0x350a,0x4321);m.word(0x4448,0x1111);m.word(0x420a,0x2222);m.byte(0x4444,7);m.write(0x41fc,w(0,0x6000));m.u.mem_write(0x60000,bytes(128));m.u.mem_write(0x6001c,b'\xfe')
                    for frame in range(256):
                        events.clear();m.byte(0x5ac9,frame//53%3);m.byte(0x576d,0);m.word(0x3516,frame%400);m.byte(0xc4ba,int(frame%97<3))
                        if frame%128==127:m.call(0xfa50,cs_image_base=0xae10,far=False)
                        if frame%61==0:m.byte(0x4ad5,frame%6);m.byte(0x36f4,frame%41);m.byte(0x36f3,1);m.byte(0x36ef,72)
                        if frame%37==0:m.call(0xfa60,cs_image_base=0xae10,far=False)
                        if m.read(0x4206,1)!=b'\0':m.call((0xfd6b,0xffb7,0x101da,0x10371)[character],cs_image_base=0xae10,far=False)
                        expected=m.read(0x4206,2)+m.read(0xc4ba,1)+m.read(0x4ad5,1)+m.read(0x36ee,2)+m.read(0x36f3,2)+m.read(0x36f6,1)+m.read(0x3f97,1)+m.read(0x1e84,1)+m.read(0x351a,1)+m.read(0x5770,1)+m.read(0x576d,1)+m.read(0x3da,2)+m.read(0x3508,2)+m.read(0x4448,2)+m.read(0x4444,1)+bytes(m.u.mem_read(0x6001c,1))+b''.join(events)
                        prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                        if actual!=expected:
                            failure=Path(tempfile.mkdtemp(prefix='th05-bomb-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                            raise ValueError(dict(character=character,stage=stage,rank=rank,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                        trace.update(expected);frames+=1;compared+=len(expected)
                print('TH05 Bomb',character,stage,'通过，累计',frames,'帧',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_bomb.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_bomb.lua',ROOT/'mod/GAME/original/pc98/th05_playperf.lua',a.repo/'src/main/player/bomb_body/runtime.inl',a.repo/'src/main/player/long_bomb_control.inl',a.repo/'src/main/player/bomb_body/marisa_control.inl',a.repo/'src/main/player/bomb_body/mima_control.inl',a.repo/'src/main/runtime/playperf_select.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=60,frames=frames,playperf_vectors=16128*2,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN Bomb启动/死亡窗口/重置、BB包装器、梦值衰减与四机体完整控制函数；覆盖三关类型含六面不恢复滚动、五种表现值边界、帧回卷及库存/禁用。表现值另比较32,256组原BYTE上/下限调用。比较所有状态、resident统计和有序声音/HUD/BB/滚动/特效调用；四种特效绘制和BB实际像素为明确服务边界，不是完整Bomb图形或原生TH05验收。')
    (ROOT/'tools/official-six/verification-th05-bomb.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN Bomb控制通过',frames,'帧')
if __name__=='__main__':main()
