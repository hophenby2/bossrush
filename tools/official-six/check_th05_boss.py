#!/usr/bin/env python3
"""原MAIN共用Boss命中/换段/掉落与完整击破至下一关的状态对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from collections import Counter
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;damage=[0];coverage=[]
    def shots(q):events.append(b'q'+m.read(0x1dc0,1)+m.read(0xc4c0,8)+w(damage[0]));m.u.reg_write(UC_X86_REG_AX,damage[0])
    # 原掉落循环只写AL后PUSH AX；item_type_t的参数拥有范围仅为低BYTE。
    m.service(0x13683,shots,0);m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2);m.service(0x1cc2b,lambda q:events.append(b'i'+w(q[2],q[1],q[0]&255)),6,far=False);m.service(0x16e28,lambda q:events.append(b'n'+w(*reversed(q))),6,far=False)
    for addr,tag,pop,far in((0x176dd,b's',2,False),(0x1778b,b'b',0,False),(0x13e58,b'd',0,True),(0x1c79a,b'c',0,False),(0x1c9cb,b'a',0,False),(0xd71e,b'g',0,True),(0xd756,b'x',0,True),(0x14f5c,b'k',2,True),(0x15102,b'f',2,True)):
        m.service(addr,lambda q,tag=tag:events.append(tag+w(q[0]if q else 0)),pop,far=far)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_boss.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for stage in range(7):
            for variant in range(2):
                m.write(0x5aba,w(3072,1536,100,200,3,-7,1000)+bytes((180,3))+w(1234)+bytes((255,1,64,99))+w(700));m.byte(0x36f0,127+variant);m.byte(0x36ee,64);m.byte(0x36f3,0);m.byte(0x1dc0,0);m.write(0xc4c0,bytes(8));m.write(0xc694,w(384,256));m.byte(0x1fc8,0);m.byte(0x3f97,0);m.write(0x3712,struct.pack('<I',4294836224));m.byte(0x18aa,1);m.byte(0x3f96,0);m.write(0x3f8a,w(123,456));m.write(0x351c,bytes(4));m.word(0x350a,0x1234);m.word(0x576a,1);m.byte(0xc4ba,0);m.word(0xc676,0xabcd);m.word(0x3da,100);m.byte(0x576d,0);m.byte(0x576e,stage);m.word(0x3f98,30000+stage*1000);m.word(0x4abe,0x1234);m.byte(0x576c,0);m.write(0x41fc,w(0,0x6000));resident=bytearray(128);resident[19]=254;struct.pack_into('<H',resident,58,65530)
                for j in range(6):resident[76+j*8:84+j*8]=bytes((j*17+i*3)%256 for i in range(8))
                m.u.mem_write(0x60000,bytes(resident));m.write(0x3702,bytes((i+stage)%10 for i in range(8)));m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254);phases=set();counts=Counter()
                for frame in range(768):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x5766,frame%2);m.byte(0x5767,frame%4);x,y=struct.unpack('<hh',m.read(0x5aba,4));m.write(0x36d2,w(x+(-257,-256,0,256,257)[frame%5],y+(-257,-256,0,256,257)[frame//5%5]));m.byte(0x36f3,0);damage[0]=(0,3,256,512+frame%37)[frame%4];hit=0
                    if frame<64:
                        m.call(0x1fad0 if frame%2==0 else 0x1fafa,cs_image_base=0x15270,far=False)
                        if frame%2==0:hit=m.u.reg_read(UC_X86_REG_AX)&255
                        if frame%11==0:m.byte(0x1fc8,frame%2);m.call(0x1fb61,((-1,0,1,2,3,4)[frame//11%6],500-frame*3),cs_image_base=0x15270,far=False)
                        if frame==63:m.byte(0x5ac9,253);m.word(0x5aca,0);m.byte(0x5acf,variant)
                    elif m.read(0x576c,1)==b'\0':m.word(0x5aca,struct.unpack('<h',m.read(0x5aca,2))[0]+1);m.call(0x1fbb1,(35,),cs_image_base=0x15270,far=False)
                    phases.add(m.read(0x5ac9,1)[0]);counts.update(e[:1].decode()for e in events)
                    expected=m.read(0x5aba,24)+m.read(0x36f3,1)+m.read(0x1dc0,1)+m.read(0xc4c0,8)+m.read(0x1fc8,1)+m.read(0x3f97,1)+m.read(0x18aa,1)+m.read(0x3f96,1)+m.read(0x36ee,1)+m.read(0xc4ba,1)+m.read(0x576d,1)+m.read(0x576c,1)+m.read(0x3f8a,4)+m.read(0x351c,4)+m.read(0x350a,2)+m.read(0x576a,2)+m.read(0xc676,2)+m.read(0x3da,2)+m.read(0x4abe,2)+m.read(0x3626,2)+w(hit)+m.read(0x3712,4)+bytes(m.u.mem_read(0x60000,128))+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-boss-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(stage=stage,variant=variant,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);frames+=1;compared+=len(expected)
                assert{253,254,255}<=phases and m.read(0x576c,1)==b'\2'and counts['f']==1 and counts['k']==1
                assert counts['d']==(0 if stage==5 else 1)and counts['g']==(1 if stage==5 else 0)and counts['x']==(1 if stage==6 else 0)
                coverage.append(dict(stage=stage,bonus_flag=variant,phases=sorted(phases),events=dict(counts)));print('TH05 Boss通用',stage,variant,'累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_boss.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('boss','midboss','math')),a.repo/'src/main/boss/generic.cpp',a.repo/'src/main/boss/collision_body.inl',a.repo/'src/main/midboss/lifecycle.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=14,frames=frames,coverage=coverage,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN Boss通用命中/体术、BYTE伤害/无敌命中、六种爆炸类型换段与五道具/满Power点道具、大小爆炸/奖励后488帧退出；七关各含有/无击破奖励，比较24字节Boss、128字节resident完整区、阶段/分数/库存/调色板及所有有序服务。明确断言经过253/254/255和next-stage、六面结局与Extra分支。射击、爆炸实体、物品/点数、对话/结算/结局/音频/延时的内部执行为服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-boss.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN Boss通用通过',frames,'帧')
if __name__=='__main__':main()
