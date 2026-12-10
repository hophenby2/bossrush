#!/usr/bin/env python3
"""实际执行TH05 MAIN完整400槽发弹与更新，比较逐帧原字节及有序请求。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua
ROOT=Path(__file__).resolve().parents[2]
FIELDS=[('flag','B'),('age','B'),*[(k,'h')for k in('x','y','px','py','vx','vy')],*[(k,'B')for k in('group','unused','speed','angle','phase','movement','special','final_speed','timer_or_turns','delta_or_angle')],*[(k,'h')for k in('pattern','origin_x','origin_y','distance')]]
def pack(e):return b''.join(struct.pack('<'+kind,(e[k]+32768)%65536-32768 if kind=='h'else e[k]%256)for k,kind in FIELDS)
def w(*values):return struct.pack('<'+'H'*len(values),*[v%65536 for v in values])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);p.add_argument('--frames',type=int,default=2048);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    values=(0,1,2,3,7,31,127,255);cases=[]
    for rank in range(5):
        for initial_live in range(2):
            initial=[]
            for i in range(400):
                initial.append(dict(flag=int(initial_live and i%5==0),age=i*7%256,x=i*37%6144,y=i*53%5888,px=i*17%6144,py=i*31%5888,vx=i%127-63,vy=i%131-65,group=i%256,unused=i%256,speed=i%256,angle=i*13%256,phase=(0,1,2,3,4,19)[i%6],movement=(0,1,2,4,7,18)[i%6],special=i%11,final_speed=i*19%256,timer_or_turns=i%256,delta_or_angle=i*29%256,pattern=(0,48,52,68,84,116,224)[i%7],origin_x=i*37%6144,origin_y=i*53%5888,distance=i*73%65536-32768))
            cases.append(dict(rank=rank,cursor=rank*53%256,frames=a.frames,graze=997 if initial_live else 0,turbo=bool(initial_live),initial=initial))
    m=Machine(a.main);events=[];active={}
    m.service(0x15270+0x1c16,lambda q:events.append(b's'+w(*reversed(q))),8)
    m.service(0xae10+0x242e,lambda q:events.append(b'h'+m.read(0x3f98,2)),0)
    m.service(0x15270+0x1bd2,lambda q:events.append(b'p'+w(*reversed(q))),6,far=False)
    m.service(0x1cc2b,lambda q:events.append(b'i'+w(*reversed(q))),6,far=False)
    m.service(0x15270+0x1d1b,lambda q:events.append(b'g'+m.read(0x9ea6,14)+m.read(0x577e,14)),0,far=False)
    trace=hashlib.sha256();total=0;compared=0
    with tempfile.TemporaryDirectory(prefix='th05-bullets-original-')as folder:
        tmp=Path(folder);request=tmp/'cases.lua';request.write_text('return '+lua(cases)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_bullets.lua',str(request)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            for id,q in enumerate(cases,1):
                m.write(0x5f2a,b''.join(map(pack,q['initial'])));m.write(0x577e,bytes(14));m.word(0x3626,q['cursor']);m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.write(0x3f94,bytes(8));m.word(0x3f98,q['graze']);m.write(0x3712,struct.pack('<I',4294901760));m.byte(0x18be,0);m.write(0x41e0,bytes(9));m.write(0x36fe,bytes(4));m.write(0x4ac4,bytes(4));m.byte(0x4abd,0);m.word(0x4ac0,0);m.write(0x9ea6,bytes(14));m.byte(0x577c,0)
                for frame in range(q['frames']):
                    events.clear();active['frame']=frame;px,py=frame*29%6144,frame*37%5888;m.word(0x36d2,px);m.word(0x36d4,py);m.byte(0x36f3,0);m.word(0x576a,1);m.byte(0x3f94,values[frame//79%8]);m.byte(0x3f95,frame*11);m.byte(0x1a5c,frame%2);m.byte(0x5770,values[frame//37%8]);m.byte(0x5766,frame%2);m.byte(0x36ee,200 if frame%53<11 else 0);m.word(0x3f9a,(25,50,100,200,500)[q['rank']]);m.byte(0x576f,q['rank']);m.byte(0x5776,int(q['turbo']));m.byte(0x351a,1);m.word(0x3516,frame%400);m.u.reg_write(UC_X86_REG_EFLAGS,2)
                    if frame%200==0 and frame:
                        for i in range(400):m.byte(0x5f2a+i*32,0)
                    if frame%101==100:m.byte(0x3f97,max(20,m.read(0x3f97,1)[0]))
                    if frame%173==172:m.byte(0x3f96,1)
                    if frame%3==0:
                        group=frame//3%20;types=(0,1,2,3,16,17,18,19,254,255);b=struct.pack('<BBhh8B',types[frame//9%10],(0,0,48,52,68,84,116,224)[frame//27%8],px if frame%41==0 else frame*17%6400-128,py if frame%41==0 else frame*23%6144-128,group if group<16 else(16,31,127,255)[group-16],frame//7%11,values[frame//13%8],frame*7%256,values[frame//19%8],frame*5%256,frame*11%256,frame*13%256)
                        m.write(0x577e,b);m.call((0x17204,0x17236,0x17218,0x17244)[frame//3%4],cs_image_base=0x15270,far=False,budget=1000000)
                    m.call(0x1c0df,cs_image_base=0x15270,budget=1000000)
                    state=m.read(0x5f2a,12800)+m.read(0x577e,14)+m.read(0x3626,2)+m.read(0x3f94,4)+m.read(0x3f98,2)+m.read(0x3712,4)+m.read(0x36f3,1)+m.read(0x576a,2)+m.read(0x577c,1)+m.read(0x18be,1)+m.read(0x41e0,9)+m.read(0x36fe,4)+m.read(0x4ac4,4)+m.read(0x4abd,1)+m.read(0x4ac0,2)+m.read(0x1a5c,1)
                    clouds=struct.unpack('<H',m.read(0xc4a8,2))[0];pellets=struct.unpack('<H',m.read(0x3f9c,2))[0];assert clouds<=180 and pellets<=180
                    state+=w(clouds)+m.read(0xc340,clouds*2)+w(pellets)+m.read(0x912a,pellets*4)+m.read(0x9ea6,14)+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=state:
                        failure=Path(tempfile.mkdtemp(prefix='th05-bullets-mismatch-'));(failure/'expected.bin').write_bytes(state);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(case=id,frame=frame,rank=q['rank'],length=(len(actual),len(state)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,state))if x!=y),None),failure=str(failure)))
                    trace.update(state);total+=1;compared+=len(state)
                print('TH05子弹池',id,'/',len(cases),'组，',total,'帧一致',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_bullets.lua',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_bullets.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/bullet/update.cpp',a.repo/'src/main/bullet/spawn_groups.asm',a.repo/'src/main/bullet/spawn_raw.asm',a.repo/'src/main/bullet/clip.cpp',a.repo/'src/main/bullet/patnum.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=len(cases),frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='直接执行原MAIN完整400槽生成与更新，逐帧比较完整32字节池、共享模板/游标/发弹状态、梦擦弹/减速/消弹/分数及两个实际渲染列表的拥有前缀。原极坐标、IATAN2、sprite定向函数直接执行。覆盖五难度、初始空槽/预置活动、三模式发弹、BYTE溢出/错误group、十种特殊运动及原TH05一次结算zap。聚集、火花、点数、掉落及HUD仅记录服务请求；未含激光/蛇弹/原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-bullets.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN子弹池通过',total,'帧',flush=True)
if __name__=='__main__':main()
