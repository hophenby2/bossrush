#!/usr/bin/env python3
"""原MAIN火花环、更新/绘制与96次越过64槽后的真实子弹别名对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua
from check_th05_bullets import pack as bullet_pack
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    requests=[]
    for series in range(4):
        q=dict(offset=(0,0x130,0x2c0,0x3f0)[series],sparks=[],bullets=[])
        for i in range(68):q['sparks'].append(dict(flag=(0,1,2,255)[(i+series)%4],age=i*17%256,x=i*91%6400-128,y=i*127%6144-128,px=i*7,py=i*13,vx=i*7-256,vy=256-i*11,angle=i*1019%65536))
        for i in range(14):q['bullets'].append(dict(flag=i%3,age=i*3,x=i*127,y=i*239,px=i*7,py=i*13,vx=i*13,vy=i*17,group=i*23,unused=i*19,speed=i*17,angle=i*11,phase=i%5,movement=i%3,special=i%11,final_speed=i*13,timer_or_turns=i*3,delta_or_angle=i*7,pattern=i*11,origin_x=i*127,origin_y=i*239,distance=i*1001-4096))
        requests.append(q)
    m=Machine(a.main);events=[];counter=0
    def irand(q):
        nonlocal counter
        m.u.reg_write(UC_X86_REG_AX,(counter*109+19)%32768);counter+=1
    m.service(0x23c6,irand,0)
    m.service(0xc204,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    m.service(0xe020,lambda q:events.append(b's'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),m.u.reg_read(UC_X86_REG_CX)&255)),0,far=False)
    m.service(0xbad2,lambda q:events.append(b'v'+w(*q,*struct.unpack('<HH',m.read(0x3502,4)))),4,far=False)
    counts=(0,1,8,24,64,65,256,-1);trace=hashlib.sha256();total=0;compared=0
    with tempfile.TemporaryDirectory(prefix='th05-sparks-original-')as folder:
        tmp=Path(folder);request=tmp/'cases.lua';request.write_text('return '+lua(requests)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_sparks.lua',str(request)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            for series,q in enumerate(requests):
                counter=0;m.write(0x5aea,b''.join(bytes((r['flag'],r['age']))+w(r['x'],r['y'],r['px'],r['py'],r['vx'],r['vy'],r['angle'])for r in q['sparks']));m.write(0x5f2a,b''.join(map(bullet_pack,q['bullets'])));m.word(0x41dc,q['offset']);m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254)
                for frame in range(1024):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x351a,1);m.word(0x3516,frame%400)
                    if frame%128==0:m.call(0xe134,cs_image_base=0xae10,far=False)
                    if frame%7==0:m.call(0x16e86,(frame*29%6400,frame*31%6144,frame%257-128,counts[frame//7%8]),cs_image_base=0x15270,budget=2000000)
                    if frame%11==0:
                        n=counts[frame//11%8];m.call(0x16ee8,(frame*23%6400,frame*37%6144,frame%513-256,n if n else 256),cs_image_base=0x15270,far=False,budget=2000000)
                    m.call(0xe086,cs_image_base=0xae10,far=False);m.call(0xe0d2,cs_image_base=0xae10,far=False);m.call(0xe10e,cs_image_base=0xae10,far=False)
                    expected=m.read(0x5aea,1536)+m.read(0x41dc,2)+m.read(0x3626,2)+w(counter)+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-sparks-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);total+=1;compared+=len(expected)
                print('TH05火花',series+1,'/4组，',total,'帧一致',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_sparks.lua',ROOT/'tools/official-six/check_th05_bullets.py',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_sparks.lua',ROOT/'mod/GAME/original/pc98/th05_bullets.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/effects/spark/lifecycle.cpp',a.repo/'src/main/effects/spark/update.asm',a.repo/'src/main/effects/spark/scene_render.asm',a.repo/'src/main/boss/sparks_add_circle.asm',a.repo/'src/main/boss/sparks_add_random.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=4,frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN完整火花生成/更新/绘制/初始化/失效。逐帧比较96×16字节物理跨度，明确含64火花、4未使用记录和14颗32字节子弹的地址别名；初始化96个低字节角度会写入子弹group及distance低字节，失效会把子弹speed/timer/pattern当成火花字段。覆盖部分WORD游标清零、0/负随机数量、BYTE圆周数量回卷、原WORD极坐标及有序图形/背景请求。IRand为明确确定性服务；不代表完整TH05场景或原生验收。')
    (ROOT/'tools/official-six/verification-th05-sparks.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN火花别名通过',total,'帧')
if __name__=='__main__':main()
