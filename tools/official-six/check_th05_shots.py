#!/usr/bin/env python3
"""执行原MAIN射击分配、0/1级发射、运动、命中与衰减，核对实际物理跨度。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def shot(s):return bytes((s['flag'],s['age']))+w(s['x'],s['y'],s['px'],s['py'],s['vx'],s['vy'])+bytes((s['pattern'],s['type'],s['damage'],s['angle']))
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    requests=[]
    for series in range(8):
        shots=[dict(flag=i%3,age=i*13%256,x=i*83%6144,y=i*107%5888,px=i*7,py=i*13,vx=i-32,vy=32-i,pattern=i%256,type=i%5,damage=i*37%256,angle=i*13%256)for i in range(68)]
        hitshots=[dict(age=(0,1,12,13,18)[i%5],pattern=i%2*4+28,x=i*157,y=i*173,px=i*7,py=i*13,vx=i-12,vy=12-i)for i in range(24)]
        requests.append(dict(shots=shots,hitshots=hitshots))
    m=Machine(a.main);events=[];m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0x16e86,lambda q:events.append(b's'+w(*reversed(q))),8);m.service(0x1758a,lambda q:events.append(b'b'+m.read(0x577e,14)),0)
    trace=hashlib.sha256();total=0;compared=0
    with tempfile.TemporaryDirectory(prefix='th05-shots-original-')as folder:
        tmp=Path(folder);request=tmp/'cases.lua';request.write_text('return '+lua(requests)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_shots.lua',str(request)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            for series,q in enumerate(requests):
                m.write(0xba8e,b''.join(map(shot,q['shots'])));m.write(0xbf56,b''.join(bytes((s['age'],s['pattern']))+w(s['x'],s['y'],s['px'],s['py'],s['vx'],s['vy'])for s in q['hitshots']));m.word(0x4200,0xba8e+63*18);m.byte(0x4202,21);m.word(0xc64a,23);m.byte(0xc64e,255);m.write(0x3712,struct.pack('<I',4294901760));m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254);m.write(0x577e,struct.pack('<BBhh8B',0,48,100,-100,2,255,7,3,4,2,253,42))
                for frame in range(1024):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);px,py=frame*29%6144,frame*37%5888;m.word(0x36d2,px);m.word(0x36d4,py);m.byte(0x36f2,frame%18+1)
                    if frame%127==0:
                        for i in range(64):
                            base=0xba8e+i*18;m.write(base,bytes((1,i%32))+w(i*83%6144,i*107%5888));m.write(base+10,w(i-32,32-i));m.write(base+14,bytes((20 if i%2==0 else 22,i%5,i*37%256,i*13%256)))
                    if frame%37==0:m.word(0x4200,0xba8e+63*18);m.byte(0xba8e+64*18,0);m.call(0xe38c,cs_image_base=0xae10,far=False)
                    m.call(0xe6b6 if frame%2==0 else 0xe6d1,cs_image_base=0xae10,far=False);m.word(0x3f8a,-15984 if frame%7==0 else px);m.word(0x3f8c,py);m.call(0x133db,cs_image_base=0xae10,far=False)
                    count=struct.unpack('<H',m.read(0xc648,2))[0];assert count<=64
                    if count:x,y=struct.unpack('<hh',m.read(0xc4c8+(frame%count)*6,4))
                    else:x,y=px,py
                    radius=(0,128,256,32767)[frame//17%4];m.write(0xc4c0,w(x,y,radius,radius));m.byte(0x576f,frame%5);m.byte(0x5767,frame%4);m.byte(0x5773,series%4);m.byte(0x576e,frame//101%7);m.byte(0x4206,int(frame%53<19));m.byte(0x1dc0,frame//11%2);m.byte(0x4207,frame%100)
                    m.call(0x13812 if frame//23%2 else 0x13683,cs_image_base=0xae10);damage=m.u.reg_read(UC_X86_REG_AX)
                    expected=m.read(0xba8e,68*18)+m.read(0xbf56,24*14)+m.read(0x4200,3)+m.read(0xc64a,2)+m.read(0xc64e,1)+m.read(0x3712,4)+m.read(0x3626,2)+w(damage,count)+m.read(0xc4c8,count*6)+m.read(0x577e,14)+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-shots-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);total+=1;compared+=len(expected)
                print('TH05射击',series+1,'/8组，',total,'帧一致',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_shots.lua',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_shots.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/player/shot_helpers.asm',a.repo/'src/main/player/common.cpp',a.repo/'src/main/player/shot_update.cpp',a.repo/'src/main/player/shot_collision.cpp',a.repo/'src/main/player/hitshot_from.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际MAIN基础0/1级、射击分配、64槽运动/追踪/导弹、24命中特效、普通/激光命中和四角色伤害比例。比较全部射击记录及其后72字节未用区、命中特效、活弹缓存拥有前缀、WORD/BYTE环绕与分数；显式覆盖分配器跨到第64索引未用区、占用命中特效仍推进环、原除以命中数递减和激光反射模板。音频/火花/最终反射弹生成仅为服务边界；不含角色2..9级武器、图形或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-shots.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN射击池通过',total,'帧')
if __name__=='__main__':main()
