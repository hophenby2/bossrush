#!/usr/bin/env python3
"""原MAIN全部六个道中Boss的完整入场、攻击、击破/超时和爆炸生命周期。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from collections import Counter
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);p.add_argument('--stage',type=int,choices=(1,2,3,4,5,7),default=1);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282';stage=a.stage;duration={1:2048,2:2560,3:3072,4:4096,5:3072,7:4096}[stage]
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;damage=[0];coverage=[]
    def shots(q):events.append(b'q'+m.read(0x1dc0,1)+m.read(0xc4c0,8)+w(damage[0]));m.u.reg_write(UC_X86_REG_AX,damage[0])
    m.service(0x13683,shots,0);m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2)
    for addr,slot in ((0x17204,0),(0x17218,2),(0x17236,1)):m.service(addr,lambda q,slot=slot:events.append(b'b'+bytes((slot,))+m.read(0x577e,14)+m.read(0x3f94,2)),0,far=False)
    m.service(0x1cc2b,lambda q:events.append(b'i'+w(*reversed(q))),6,far=False);m.service(0x16ee8,lambda q:events.append(b's'+w(*reversed(q))),8,far=False)
    m.service(0x1c4f6,lambda q:events.append(b'h'+w(*reversed(q))),4,far=False);m.service(0x16e28,lambda q:events.append(b'n'+w(*reversed(q))),6,far=False)
    m.service(0x1705d,lambda q:events.append(b'g'+w(*reversed(q))),6,far=False)
    m.service(0x2fe0,lambda q:events.append(b'r'+w(*reversed(q))),6)
    def white(q):assert q[:2]==(0xffc0,0);events.append(b'w'+w(*reversed(q[2:])))
    m.service(0x2e1a,white,10);m.service(0xbad2,lambda q:events.append(b't'+w(*q,*struct.unpack('<HH',m.read(0x3502,4)))),4,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_midboss1.lua',str(stage)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for rank in (range(4,5)if stage==7 else range(4 if stage>=3 else 5)):
            for mode in range(4):
                m.write(0x5aa4,w(3072,1536,100,200,300,-7,2500,1000)+bytes((204,77))+w(1234)+bytes((255,64)));m.word(0xc4b8,0x2cd1);m.write(0xc4b4,struct.pack('<I',0x2527092b));m.byte(0xc4aa,0);m.write(0x3712,struct.pack('<I',4294901760));m.byte(0x18aa,1);m.byte(0x1fc8,1);m.word(0x3520,0);m.write(0x3f8a,w(-15984,-15984));m.byte(0x5ace,81);m.byte(0x3f96,0);m.byte(0x1dc0,0);m.write(0xc4c0,bytes(8));m.byte(0x576f,rank);m.byte(0x5770,38);m.word(0x41de,(0x1769c,0x176a4,0x176a8,0x176b0,0x176a4)[rank]-0x15270);m.byte(0x1a60,0);m.write(0x577e,struct.pack('<BBhh8B',17,48,100,-100,7,255,7,3,4,2,253,42));m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254)
                m.write(0x3726,bytes(6));m.byte(0x3f97,0);m.write(0xc682,bytes((i*13+mode)%256 for i in range(16)))
                m.write(0x9ea6,w(100,-100,-1,2,1024,16)+bytes((7,2)))
                m.word(0x3788,0);m.word(0x147a,0x1234);m.write(0x3f94,bytes((7,13)))
                if stage==2:m.word(0x5aa6,-1024);m.word(0x5aac,0);m.word(0x5aae,8);m.byte(0x5ab4,202);m.word(0xc4b8,0x2d91);m.write(0xc4b4,struct.pack('<I',0x25270b7b))
                if stage==3:m.word(0x5aa6,-1024);m.word(0x5aac,0);m.word(0x5aae,8);m.byte(0x5ab4,208);m.word(0xc4b8,0x82f6);m.write(0xc4b4,struct.pack('<I',0x25276a92))
                if stage==4:m.word(0x5aa6,-1024);m.word(0x5aac,0);m.word(0x5aae,8);m.byte(0x5ab4,208);m.word(0xc4b8,0x2e18);m.write(0xc4b4,struct.pack('<I',0x25270f9f))
                if stage==5:m.word(0x5aa6,-1024);m.word(0x5aac,0);m.word(0x5aae,8);m.byte(0x5ab4,212);m.word(0xc4b8,0x2f7f);m.write(0xc4b4,struct.pack('<I',0x25271682))
                if stage==7:m.word(0x5aa6,-1024);m.word(0x5aac,0);m.word(0x5aae,0);m.byte(0x5ab4,221);m.word(0xc4b8,0x2f1a);m.write(0xc4b4,struct.pack('<I',0x25271346))
                m.call(0x1c4a1,cs_image_base=0x15270);m.word(0x5ab2,{1:1000,2:1400,3:1400,4:1100,5:1550,7:3000}[stage])
                for stageframe in(2499,2500):m.word(0x5764,stageframe);m.call(0x1c4c4,cs_image_base=0x15270)
                phases=set();patterns=set();event_counts=Counter();special_motions=Counter();active_frames=0
                for frame in range(duration):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);damage[0]=(0,3,256,512+frame%37)[mode];m.byte(0x351a,frame//71%2);m.word(0x3516,frame%400);m.byte(0x5769,frame%16);m.byte(0x5768,frame%8);m.byte(0x5767,frame%4)
                    m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.byte(0x5766,frame%2);m.word(0x4ad6,frame%2)
                    phases.add(m.read(0x5ab5,1)[0])
                    if stage in(3,4):patterns.add(m.read(0xc690,1)[0])
                    elif stage in(5,7):patterns.add(int.from_bytes(m.read(0x3788 if stage==5 else 0x147a,2),'little'))
                    if m.read(0xc4ae,4)!=struct.pack('<I',0x1ae11930):active_frames+=1;m.call({1:0x15b9b,2:0x15deb,3:0x1bd02,4:0x1620f,5:0x168f2,7:0x165b6}[stage],cs_image_base=0x15270)
                    if frame%4==0 and m.read(0xc4b2,2)!=w(0x192e):m.call({1:0xdae1,2:0xdba1,3:0x13106,4:0xdc28,5:0xdd8f,7:0xdd2a}[stage],cs_image_base=0xae10,far=False)
                    m.write(0x3502,w(91,73))
                    if m.read(0xc4ac,2)!=w(0x192e):m.call(0x109bd,cs_image_base=0xae10,far=False)
                    expected=m.read(0x5aa4,22)+m.read(0xc4ac,8)+m.read(0xc4b8,2)+m.read(0xc4b4,4)+m.read(0x1a60,1)+m.read(0xc4aa,1)+m.read(0x18aa,1)+m.read(0x1fc8,1)+m.read(0x5ace,1)+m.read(0x3f96,1)+m.read(0x1dc0,1)+m.read(0x3520,2)+m.read(0x3f8a,4)+m.read(0xc4c0,8)+m.read(0x3626,2)+m.read(0x3502,4)+m.read(0x3712,4)+m.read(0x577e,14)+b''.join(events)+m.read(0x3726,6)+m.read(0x3f97,1)+m.read(0xc682,16)
                    expected+=m.read(0x9ea6,14)
                    expected+=m.read(0x3788,2)+m.read(0x147a,2)+m.read(0x3f94,2)
                    for event in events:
                        event_counts[event[:1].decode()]+=1
                        if event[:2]==b'b\2':special_motions[event[9]]+=1
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-midboss1-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(rank=rank,mode=mode,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);frames+=1;compared+=len(expected)
                required={0,1,254,255}|({2,3}if stage==1 else{2}if stage==2 else set());assert required<=phases,(stage,rank,mode,phases)
                assert active_frames>=128 and event_counts['r']+event_counts['w']>0 and m.read(0xc4ae,4)==struct.pack('<I',0x1ae11930)and m.read(0xc4aa,1)==b'\0'
                if mode in(0,2):
                    assert event_counts['b']>0
                    if stage in(3,4):assert{0,1,2,3}<=patterns
                    if stage==5:assert{0x157d,0x15c1,0x162a}<=patterns
                    if stage==7:assert{0x1234,0x1246,0x12a7}<=patterns and special_motions[3]>0
                if stage==7 and mode==1:assert special_motions[2]>0
                coverage.append(dict(rank=rank,damage_mode=mode,active_frames=active_frames,phases=sorted(phases),patterns=sorted(patterns),event_counts=dict(event_counts),special_motions=dict(special_motions)))
                print('TH05道中Boss',stage,rank,mode,'累计',frames,'帧一致；活动',active_frames,'帧',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_midboss1.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('midboss','math','tune')),*(a.repo/('src/main/midboss/'+n)for n in ('lifecycle.cpp','extra.cpp'if stage==7 else f'stage{stage}.cpp','render_124.cpp','defeat_render.cpp','invalidate.cpp')),a.repo/'src/main/boss/generic.cpp']
    if stage==2:files.extend((a.repo/'src/main/midboss/stage2_patterns.cpp',a.repo/'src/shared/math/vector2_far_between.cpp'))
    if stage==3:files.extend((a.repo/'src/main/midboss/stage3_patterns.cpp',a.repo/'src/main/midboss/render3.cpp'))
    if stage==4:files.append(a.repo/'src/main/midboss/transition4.cpp')
    if stage==5:files.extend((a.repo/'src/main/midboss/stage5_patterns.cpp',a.repo/'src/main/midboss/stage5_schedule_data.cpp',a.repo/'src/main/midboss/render5.cpp'))
    if stage==7:files.extend((a.repo/'src/main/midboss/extra_patterns.cpp',a.repo/'src/main/midboss/extra_schedule_data.cpp',a.repo/'src/main/midboss/render_extra.cpp'))
    lifecycle={1:'一面256+64+64入场与1500帧攻击、两类原弹幕',2:'二面256帧入场、1000帧收放轨道/中心漂移与800帧末段、三类原弹幕及低于400HP转换',3:'三面192帧入场、三类攻击/蓄力/纵向追踪位移循环12次、四种本篇难度的原选择器',4:'四面192帧入场、三类攻击与16次消失/重现转换、固定速度随机云与双向错位/减速',5:'五面192帧入场、四向飞步和16轮三类攻击/蓄力/逐帧瞄准/动画',7:'Extra入场与20轮Dash/两套攻击、1000HP切换与旋转环/随机云/双向转折特殊弹'}[stage]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,stage=stage,series=4 if stage==7 else 16 if stage>=3 else 20,frames=frames,coverage=coverage,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN道中Boss激活/重置、'+lifecycle+'、BYTE伤害、击破/超时奖励和完整爆炸/回收，另比较实际普通/一平面精灵/旋转击破环及失效请求。四种完整WORD命中返回覆盖0/3/256/>512，比较22字节状态、回调/共享16字节Boss工作区/聚集模板/特殊弹参数、随机环与有序服务。逐组断言实际经过完整阶段、发射和最终回调释放；长存活组另断言全攻击选择，Extra含二阶段转折弹。射击、HP最终条、点数/物品/火花/聚集/发弹/声音与像素为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/f'tools/official-six/verification-th05-midboss{stage}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN道中Boss',stage,'通过',frames,'帧')
if __name__=='__main__':main()
