#!/usr/bin/env python3
"""原MAIN舞单人战十阶段、旋转激光与反击雪弹逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from collections import Counter
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282';name='mai';duration=36000
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;damage=[0];coverage=[]
    def shots(q):events.append(b'q'+m.read(0x1dc0,1)+m.read(0xc4c0,8)+w(damage[0]));m.u.reg_write(UC_X86_REG_AX,damage[0])
    m.service(0x13683,shots,0);m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0x1cc2b,lambda q:events.append(b'i'+w(q[2],q[1],q[0]&255)),6,far=False);m.service(0x16e28,lambda q:events.append(b'n'+w(*reversed(q))),6,far=False)
    m.service(0x16ff5,lambda q:events.append(b'o'+m.read(0x9ea6,14)),0,far=False);m.service(0x1705d,lambda q:events.append(b'g'+w(*reversed(q))+m.read(0x9ea6,14)),6,far=False);m.service(0x1c4f6,lambda q:events.append(b'h'+w(*reversed(q))),4,far=False)
    for addr,slot in((0x17204,0),(0x17218,2),(0x17244,3)):m.service(addr,lambda q,slot=slot:events.append(b'b'+bytes((slot,))+m.read(0x577e,14)+m.read(0x3f94,2)),0,far=False)
    for addr,tag,pop,far in((0x176dd,b's',2,False),(0x1778b,b'z',0,False),(0x13e58,b'd',0,True),(0x1c79a,b'c',0,False),(0x1c9cb,b'a',0,False),(0xd71e,b'G',0,True),(0xd756,b'x',0,True),(0x14f5c,b'k',2,True),(0x15102,b'f',2,True),(0x1060e,b'u',0,False),(0x106d8,b'v',0,False)):
        m.service(addr,lambda q,tag=tag:events.append(tag+w(q[0]if q else 0)),pop,far=far)
    for addr,tag in((0x33f0,b'r'),(0x2048,b'l')):m.service(addr,lambda q,tag=tag:events.append(tag+w(*reversed(q))),6)
    def white(q):assert q[:2]==(0xffc0,0);events.append(b'w'+w(*reversed(q[2:])))
    m.service(0x2ada,white,10)
    m.service(0xe28a,lambda q:events.append(b'j'+w(*reversed(q))),4);m.service(0x35a2,lambda q:events.append(b't'+w(q[0])),2);m.service(0x31fc,lambda q:events.append(b'R'+w(*reversed(q))),6);m.service(0xe2d6,lambda q:events.append(b'j'+w(*reversed(q))),4);m.service(0xbf62,lambda q:events.append(b'T'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False)
    m.service(0xc204,lambda q:events.append(b'C'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False);m.service(0x100e,lambda q:events.append(b'F'+w(*reversed(q))),6);m.service(0x1716,lambda q:events.append(b'L'+w(*reversed(q))),8)
    def polygon(q):
        count,offset,segment=q;assert 0<count<=8;events.append(b'P'+w(count)+bytes(m.u.mem_read(segment*16+offset,count*4)))
    m.service(0x18b4,polygon,6)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_mai.lua',name],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for rank in range(4):
            for mode in range(4):
                m.write(0x5aba,bytes(24));m.write(0x5aba,w(1536,1024,100,200));m.byte(0x5ac8,180);m.byte(0x36f0,128);m.byte(0x36ee,64);m.byte(0x36f3,0);m.byte(0x1dc0,0);m.write(0xc4c0,bytes(8));m.write(0xc694,w(384,384));m.byte(0x1fc8,1);m.byte(0x3f97,0);m.write(0x3712,struct.pack('<I',4294836224));m.byte(0x18aa,1);m.byte(0x3f96,0);m.write(0x3f8a,w(123,456));m.write(0x351c,bytes(4));m.word(0x350a,0x1234);m.word(0x576a,1);m.byte(0xc4ba,0);m.word(0xc676,0xabcd);m.word(0x3da,100);m.byte(0x576d,0);m.byte(0x576e,0);m.word(0x3f98,30000);m.word(0x4abe,0x1234);m.byte(0x576c,0);m.write(0x41fc,w(0,0x6000));resident=bytearray(128);struct.pack_into('<H',resident,58,65530)
                for j in range(6):resident[76+j*8:84+j*8]=bytes((j*17+i*3)%256 for i in range(8))
                m.u.mem_write(0x60000,bytes(resident));m.write(0x3702,bytes(range(8)));m.write(0x371a,w(186,184,180));m.write(0x1436,w(512,5632,384,2048));m.byte(0x3720,0);m.write(0x9ea6,w(100,-100,-1,2,1024,16)+bytes((7,2)));m.write(0x577e,struct.pack('<BBhh8B',17,48,100,-100,7,255,7,3,4,2,253,42));m.write(0xc682,bytes(i*13%256 for i in range(16)));m.write(0x578c,bytes(32*24+24));m.word(0xc664,0);m.write(0x3f94,bytes((7,13)));m.byte(0x576f,rank);m.byte(0x5770,38);m.word(0x41de,(0x1769c,0x176a4,0x176a8,0x176b0)[rank]-0x15270);m.write(0x418,struct.pack('<I',0x12345678+rank*41+mode*907));m.call(0xc6e8,cs_image_base=0xae10,far=False)
                m.byte(0x576e,3);m.write(0xb3f4,bytes(64*26));m.write(0x5ad2,w(3072,1024)+bytes(20));m.word(0xc670,0);m.write(0x4432,bytes(10));m.word(0xc678,0xabcd);m.byte(0x41da,0);m.byte(0x351a,1)
                m.write(0x36fe,bytes(4));m.write(0xc0a6,bytes(4))
                for at,value in((0x36c,32),(0x370,415),(0x372,16),(0x376,383)):m.word(at,value)
                phases=set();patterns=set();counts=Counter();active_frames=0;laser_angles=set();phase_modes=set();special_motions=Counter();laser_spawns=0;laser_patterns=set()
                for frame in range(duration):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.word(0x5764,frame);m.word(0x3516,frame*3%400);m.byte(0x3f97,max(0,m.read(0x3f97,1)[0]-1));m.byte(0x5766,frame%2);m.byte(0x5767,frame%4);m.byte(0x5768,frame%8);m.byte(0x5769,frame%16);m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.byte(0x36f3,0);damage[0]=(0,7,256,512+frame%37)[mode]
                    if m.read(0x576c,1)==b'\0':
                        active_frames+=1;phase_modes.add((m.read(0x5ac9,1)[0],m.read(0x5acd,1)[0]));m.call(0x12bad,cs_image_base=0xae10,far=False,budget=1000000);m.call(0x1952b,cs_image_base=0x15270)
                        if frame%4==0:m.call(0x1093f,cs_image_base=0xae10,far=False)
                        m.call(0x12ce5,cs_image_base=0xae10,far=False,budget=1000000)
                        if m.read(0xc678,2)==w(0x5acf):m.call(0x108df,cs_image_base=0xae10,far=False)
                    laser_patterns.add(int.from_bytes(m.read(0x443a,2),'little'));phases.add(m.read(0x5ac9,1)[0]);patterns.add(int.from_bytes(m.read(0x4438,2),'little'));counts.update(e[:1].decode()for e in events)
                    if m.read(0x5ac9,1)==b'\4':laser_angles.add(m.read(0x578c+24+10,1)[0])
                    for event in events:
                        if event[:2]in(b'b\2',b'b\3'):special_motions[event[9]]+=1
                        if event==b'e\x05\0':laser_spawns+=1
                    expected=m.read(0x5aba,24)+m.read(0x36f3,1)+m.read(0x1dc0,1)+m.read(0xc4c0,8)+m.read(0x1fc8,1)+m.read(0x3f97,1)+m.read(0x18aa,1)+m.read(0x3f96,1)+m.read(0x36ee,1)+m.read(0xc4ba,1)+m.read(0x576d,1)+m.read(0x576c,1)+m.read(0x3f8a,4)+m.read(0x351c,4)+m.read(0x350a,2)+m.read(0x576a,2)+m.read(0xc676,2)+m.read(0x3da,2)+m.read(0x4abe,2)+m.read(0x3626,2)+m.read(0xc664,2)+m.read(0x3712,4)+bytes(m.u.mem_read(0x60000,128))+m.read(0x3720,1)+m.read(0x9ea6,14)+m.read(0x577e,14)+m.read(0xc682,16)+m.read(0x578c,32*24+24)+m.read(0x36fe,4)+m.read(0xc0a6,4)+m.read(0x3f94,2)+m.read(0xb3f4,64*26)+m.read(0x5ad2,24)+m.read(0x371a,6)+m.read(0xc678,2)+m.read(0x41da,1)+m.read(0x4438,2)+m.read(0x4432,6)+m.read(0x443a,2)+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-mai-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(rank=rank,mode=mode,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);frames+=1;compared+=len(expected)
                assert set(range(10))|{253,254,255}<=phases and m.read(0x576c,1)==b'\2'and counts['f']==1
                if mode in(0,2):assert {0x3acf,0x3b73,0x3d7d,0x3e87,0x3f37,0x3fe0}<=patterns and{0x3c39,0x3c97,0x3cf0}<=laser_patterns and special_motions[8]>0 and laser_spawns>0
                coverage.append(dict(rank=rank,damage_mode=mode,active_frames=active_frames,phases=sorted(phases),patterns=sorted(patterns),phase_modes=sorted(phase_modes),special_motions=dict(special_motions),laser_spawns=laser_spawns,laser_angles=sorted(laser_angles),laser_patterns=sorted(laser_patterns),events=dict(counts)));print('TH05',name,rank,mode,'累计',frames,'帧一致；活动',active_frames,'帧',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_mai.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in (name,'yuki','boss','midboss','lasers','polygon','math','tune','b4balls','bullets','cheetos'))]
    files.extend(a.repo/('src/main/boss/mai_yuki/'+f)for f in ('mai_update.cpp','mai_solo_patterns.cpp','mai_solo_later.cpp','mai_solo_advanced.cpp','mai_solo_laser_cycle.cpp','b4ball_spawn.cpp','b4ball_update.cpp','b4ball_render.cpp','survivor_render.cpp','solo_pattern_tables.cpp'))
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,boss=name,series=16,frames=frames,coverage=coverage,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN舞单人战四难度、全部十阶段、两轮36次攻击、三种轮换旋转激光、20轮末段反击雪弹与弹跳弹以及击破/超时/退出；比较三个激光周期计数WORD和实际回调。实际执行全部63雪弹的分配/原速度调整/运动/碰撞/射击响应/消散/绘制与闪光复位。比较完整Boss/Boss2、64 custom槽、随机游标、回调、resident及全部共享状态和有序服务。射击返回、普通发弹/聚集/爆炸/精灵像素/HP/物品/点数/音频和对话内部为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/f'tools/official-six/verification-th05-{name}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN',name,'通过',frames,'帧')
if __name__=='__main__':main()
