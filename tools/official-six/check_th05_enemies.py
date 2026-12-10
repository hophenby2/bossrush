#!/usr/bin/env python3
"""实际日文MAIN生成、更新、绘制、失效和七关完整时间表的16位执行对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua,encode,FIELDS,BULLET,initial
ROOT=Path(__file__).resolve().parents[2]
def words(*values):return struct.pack('<'+'H'*len(values),*[n%65536 for n in values]).hex()
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);p.add_argument('--frames',type=int,default=1024);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    cases=[]
    for stage in range(7):
        for rank in range(5):cases.append(dict(stage=stage,rank=rank,dream=0,frames=a.frames,gone=65534,killed=65530,score=4294901760,cursor=254))
    for test in range(16):
        q=dict(stage=test%7,rank=test%5,dream=127 if test%2 else 0,frames=512,gone=65534,killed=65530,score=4294901760,cursor=test*17%256,synthetic=True,initial=[])
        for i in range(32):
            entity=dict(flag=(0,1,2,3,128,130,155,159)[(test+i)%8],age=i*13%256,x=(i*223)%6656-256,y=(i*307)%6400-256,px=32,py=(i*313)%6400-256,vx=i-16,vy=16-i,hp=(-2,-1,0,1,32,300)[i%6],score=(i*5231+32768)%65536-32768,script=0,ip=0,speed=0,pattern=i%32,instruction_frame=0,loop=0,angle=0,angle_delta=0,animation_cels=i%3+1,frames_per_cel=i%8+1,animation_cel=i%2,clip=0,item=(254,255,0,1,2)[i%5],damaged=1,can_be_damaged=1,autofire=1,player_collision=1,left_half=i%2,autofire_frame=250,autofire_interval=(1,16,128,255)[i%4],subtype=0,unused1=i,unused2=12345,unused3=255-i,unused_tail=[i+1]*5)
            bullet=dict(spawn_type=1,pattern=i%32,x=-100,y=100,group=65,special_motion=255,spread=7,spread_delta=3,stack=4,stack_delta=2,angle=i*7%256,speed=42)
            q['initial'].append(dict(entity=entity,bullet=bullet))
        cases.append(q)
    with tempfile.TemporaryDirectory(prefix='th05-enemies-original-')as folder:
        tmp=Path(folder);subprocess.run(['luajit','tools/official-six/check_th05_stage.lua','--export',str(tmp)],cwd=ROOT,check=True)
        assets={stage:(tmp/f'ST{stage:02}.STD').read_bytes()[2:]for stage in range(7)};pointers={};timelines={}
        for stage,data in assets.items():
            at=0
            for _ in range(3):at=data.index(b'\0',at)+1
            for _ in range(2):at+=data[at]+1
            count=data[at];at+=1;offsets=[]
            for _ in range(count):length=data[at];at+=1;offsets.append(at);at+=length
            pointers[stage]=offsets;timelines[stage]=at+1
        m=Machine(a.main);events=[];active={};hit_count=0
        def hittest(q):
            nonlocal hit_count
            hit_count+=1;slot=(struct.unpack('<H',m.read(0x3f92,2))[0]-0x93fa)//64;frame=active['frame'];damage=0x100+frame%13 if(frame+slot)%7==0 else 0;m.u.reg_write(UC_X86_REG_AX,damage)
        m.service(0xae10+0x8873,hittest,0)
        m.service(0x14ce2,lambda q:events.append('s'+words(q[0])),2)
        m.service(0x16e27+0x5f,lambda q:events.append('p'+words(*reversed(q))),8)
        m.service(0x16e27+0x5e04,lambda q:events.append('i'+words(q[2],q[1],q[0]%256)),6,far=False)
        m.service(0xae10+0x23bd,lambda q:events.append('g'+words(m.read(0x36f6,1)[0])),0)
        m.service(0x16e27+0x569d,lambda q:m.byte(0xc4aa,int(active['frame']%251>=221)),0)
        m.service(0x15270+0xe000,lambda q:None,0,far=False);m.word(0x41de,0xe000)
        for slot in range(3):m.service(0x15270+0xe100+slot*16,lambda q,slot=slot:events.append('b'+str(slot)+m.read(0x577e,14).hex()),0,far=False);m.word(0xf4c+slot*2,0xe100+slot*16)
        m.service(0x16e27+0x3dd,lambda q:events.append('b0'+m.read(0x577e,14).hex()),0,far=False)
        m.service(0x2fe0,lambda q:events.append('r'+words(q[2],q[1],q[0],0)),6)
        def flash(q):assert q[0]==0xffc0 and q[1]==0;events.append('r'+words(q[4],q[3],q[2],1))
        m.service(0x2e1a,flash,10)
        m.service(0xae10+0xcc2,lambda q:events.append('v'+words(*q,*struct.unpack('<2H',m.read(0x3502,4)))),4,far=False)
        m.byte(0x351a,0);m.word(0x3516,0)
        trace=hashlib.sha256();total=0;compared=0
        # 时间表单独执行到七关各自终止；生成边界记录原始8字节，不依赖池的容量/受弹。
        wave_rows=[]
        for stage,data in assets.items():
            at=timelines[stage];schedule={}
            while struct.unpack_from('<H',data,at)[0]:frame,count=struct.unpack_from('<HB',data,at);at+=3;schedule[frame]=[data[at+i*8:at+(i+1)*8]for i in range(count)];at+=count*8
            wave_rows.append((stage,schedule,at))
        def capture_spawn(q):events.append('w'+bytes(m.u.mem_read(0x50000+struct.unpack('<H',m.read(0x366a,2))[0],8)).hex())
        # 暂时截获原enemies_add；随即删除钩子，集成检查继续执行完整原生成函数。
        m.service(0x16a7a,capture_spawn,0,far=False);spawn_hook=m.hooks.pop();wave_count=0;wave_frames=0
        for stage,schedule,terminator in wave_rows:
            m.u.mem_write(0x50000,assets[stage]);m.write(0x366a,struct.pack('<HH',timelines[stage],0x5000));m.write(0x3f8e,struct.pack('<HH',0x1906,0x2527));cursor=timelines[stage]
            for frame in range(max(schedule)+1):
                active['frame']=frame;m.word(0x5764,frame);events.clear();m.call(0x16b76,cs_image_base=0x15270,budget=100000)
                wanted=['w'+row.hex()for row in schedule.get(frame,[])if frame%251<221]
                assert events==wanted,(stage,frame,events,wanted)
                if frame in schedule:cursor+=3+len(schedule[frame])*8
                assert struct.unpack('<H',m.read(0x366a,2))[0]==cursor
                trace.update((f'W {stage} {frame} {cursor} '+','.join(events)+'\n').encode());wave_count+=len(events);wave_frames+=1
            assert cursor==terminator and m.read(0x3f8e,4)==struct.pack('<HH',0x1930,0x1ae1)
        m.u.hook_del(spawn_hook)
        requests=tmp/'cases.lua';requests.write_text('return '+lua(cases)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_enemies.lua',str(requests)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        try:
            for id,q in enumerate(cases,1):
                m.write(0x93fa,bytes(2048));m.word(0x3f92,0);m.write(0xc4c0,bytes(8));m.write(0x577e,bytes(14));m.word(0x3524,0);m.word(0x14a4,q['gone']);m.word(0x14a6,q['killed']);m.write(0x3712,struct.pack('<I',q['score']));m.byte(0x36f6,q['dream']);m.byte(0x576e,q['stage']);m.byte(0x576f,q['rank']);m.byte(0x5770,16);m.word(0xf52,0x5000)
                m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,q['cursor'])
                if q.get('synthetic'):
                    m.u.mem_write(0x50000,bytes((9,255,0)));m.word(0x362a,0);m.write(0x366a,struct.pack('<HH',0,0x5000))
                    for i,row in enumerate(q['initial']):
                        e=row['entity'];tail=struct.pack('<BBHB5B',e['subtype'],e['unused1'],e['unused2'],e['unused3'],*e['unused_tail']);m.write(0x93fa+i*64,encode(FIELDS,e)+encode(BULLET,row['bullet'])+tail)
                else:
                    m.u.mem_write(0x50000,assets[q['stage']]);m.write(0x366a,struct.pack('<HH',timelines[q['stage']],0x5000))
                    for i,n in enumerate(pointers[q['stage']]):m.word(0x362a+i*2,n)
                for frame in range(q['frames']):
                    active['frame']=frame;events.clear();hit_count=0;m.word(0x5764,frame);m.word(0x3518,16 if frame%3==0 else 0);m.word(0x36d2,frame*29%6144);m.word(0x36d4,frame*37%5888);m.byte(0x36f3,0);m.u.reg_write(UC_X86_REG_EFLAGS,2)
                    if not q.get('synthetic'):m.call(0x16b76,cs_image_base=0x15270)
                    elif frame%11==0:m.u.mem_write(0x50000+3,struct.pack('<BhhBBB',0,15984,15984,frame%256,frame%2,0));m.word(0x366a,3);m.call(0x16a7a,cs_image_base=0x15270,far=False)
                    m.call(0x16be7,cs_image_base=0x15270,budget=1000000);m.call(0xdf50,cs_image_base=0xae10,far=False,budget=100000);m.call(0xc180,cs_image_base=0xae10,far=False,budget=100000)
                    tail=b''.join(m.read(at,2)for at in(0x14a4,0x14a6,0x3f8a,0x3f8c,0x3f92,0xc4c0,0xc4c2,0xc4c4,0xc4c6,0x3626,0x3524))
                    cursor=0 if q.get('synthetic')else struct.unpack('<H',m.read(0x366a,2))[0];done=not q.get('synthetic')and struct.unpack('<H',bytes(m.u.mem_read(0x50000+cursor,2)))[0]==0
                    state=m.read(0x93fa,2048)+tail+bytes.fromhex(words(cursor,int(done),hit_count,m.read(0x36f3,1)[0],m.read(0x36f6,1)[0]))+m.read(0x3712,4)+m.read(0x577e,14)
                    expected=f'{id} {frame} {state.hex()} '+','.join(events);actual=process.stdout.readline().rstrip('\n')
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-enemies-mismatch-'));(failure/'expected.txt').write_text(expected);(failure/'actual.txt').write_text(actual)
                        raise ValueError(dict(case=id,frame=frame,request={k:v for k,v in q.items()if k!='initial'},failure=str(failure),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None)))
                    trace.update((expected+'\n').encode());total+=1;compared+=len(state)
                print('TH05敌机',id,'/',len(cases),'组，',total,'帧一致',flush=True)
            assert not process.stdout.readline();assert process.wait()==0,process.stderr.read()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_enemies.lua',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_enemies.lua',ROOT/'mod/GAME/original/pc98/th05_stage.lua',ROOT/'mod/GAME/original/pc98/th05_vm.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/enemy/lifecycle.cpp',a.repo/'src/main/enemy/spawn.inl',a.repo/'src/main/enemy/enemies_render.cpp',a.repo/'src/main/enemy/invalidate.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=len(cases),frames=total,compared_bytes=compared,timeline_frames=wave_frames,timeline_spawns=wave_count,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='直接执行原MAIN生成、更新、绘制及失效函数，逐帧核对完整32×64字节池、游标、共享模板、原分数/死亡/梦值/追踪目标和全部服务请求。七关时间表另执行至结束，显式道中头目服务覆盖跳过生成；图形/音频/掉落/火花/自机弹命中/难度调节为明确服务边界。不是TH05完整道中或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-enemies.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN敌机池通过',total,'帧，完整时间表',wave_frames,'帧',flush=True)
if __name__=='__main__':main()
