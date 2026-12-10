#!/usr/bin/env python3
"""直接执行原MAIN移动/位置/完整自机更新与死亡状态，所有字段及有序服务对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    requests=[];speeds=(0,1,53,64,127,-1,-127,-32768)
    for series in range(16):requests.append(dict(p=dict(x=series*401-128,y=series*377-128,px=100,py=200,vx=series-8,vy=8-series,option_x=-123,option_y=321,option_px=0,option_py=0,input_prev=series*257,invincibility=series%3*64,hit=series%2,respawn_time=series*17%256,shot_time=series*19%256,miss_time=(0,1,32,40)[series%4],power=255,power_overflow=-123,lives=3,bombs=3,explosion_radius=65000,explosion_angle=series*17),c=dict(aligned_speed=speeds[series%8],diagonal_speed=speeds[(series+3)%8],dream=128,playperf=48,palette_tone=100,palette_changed=0,bullet_clear_time=0,quit=0,resident=dict(credit_bombs=series%5,miss_count=250))))
    m=Machine(a.main);events=[];frame=0
    def event(k,*n):events.append(k.encode()+w(*n))
    def bomb(q):
        bombs,miss=m.read(0x4ad5,1)[0],m.read(0x36f4,1)[0];event('b',bombs,miss)
        if bombs>0 and frame%3==0:m.byte(0x4ad5,bombs-1);m.byte(0x36f4,0);m.byte(0x3f97,32)
    def lower(q):
        perf=m.read(0x5770,1)[0];event('p',perf,q[0]);m.byte(0x5770,max(1,perf-q[0]))
    def gameover(q):event('g',m.read(0x4ad4,1)[0]);m.u.reg_write(UC_X86_REG_AX,1)
    m.service(0xae10+0xe100,lambda q:event('s',m.read(0x36f2,1)[0]),0,far=False);m.word(0xc4bc,0xe100)
    m.service(0xfa60,bomb,0,far=False);m.service(0x1ccd0,lambda q:event('i',m.read(0x36f0,1)[0]),0)
    m.service(0xe3e2,lambda q:event('l',m.read(0x36f0,1)[0]),0);m.service(0x14ce2,lambda q:event('e',q[0]),2)
    m.service(0xcf94,lower,2);m.service(0xd1cd,lambda q:event('d',m.read(0x36f6,1)[0]),0)
    m.service(0xd035,lambda q:event('v',m.read(0x4ad4,1)[0]),0);m.service(0xd0e9,lambda q:event('m',m.read(0x4ad5,1)[0]),0);m.service(0xd85c,gameover,0,far=False)
    trace=hashlib.sha256();total=0;compared=0
    with tempfile.TemporaryDirectory(prefix='th05-player-original-')as folder:
        tmp=Path(folder);request=tmp/'cases.lua';request.write_text('return '+lua(requests)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_player.lua',str(request)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            for series,q in enumerate(requests):
                p,c=q['p'],q['c'];m.write(0x36d2,w(p['x'],p['y'],p['px'],p['py'],p['vx'],p['vy']));m.write(0x36e6,w(p['option_x'],p['option_y'],p['option_px'],p['option_py']));m.word(0x36d0,p['input_prev']);m.byte(0x36ee,p['invincibility']);m.byte(0x36f3,p['hit']);m.byte(0x36ef,p['respawn_time']);m.byte(0x36f2,p['shot_time']);m.byte(0x36f4,p['miss_time']);m.byte(0x36f0,p['power']);m.word(0x1e78,p['power_overflow']);m.byte(0x4ad4,p['lives']);m.byte(0x4ad5,p['bombs']);m.word(0x36f8,p['explosion_radius']);m.byte(0x36f7,p['explosion_angle']);m.byte(0x36f6,c['dream']);m.byte(0x5770,c['playperf']);m.word(0x3da,c['palette_tone']);m.byte(0x576d,c['palette_changed']);m.byte(0x3f97,c['bullet_clear_time']);m.byte(0x576c,c['quit']);m.write(0x41fc,w(0,0x6000));m.u.mem_write(0x60000,bytes(128));m.u.mem_write(0x6000e,bytes((c['resident']['credit_bombs'],)));m.u.mem_write(0x6001b,bytes((c['resident']['miss_count'],)));m.word(0x36de,c['aligned_speed']);m.word(0x36e2,c['diagonal_speed'])
                for f in range(2048):
                    frame=f;events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.word(0x3064,(f*317+(series+1)*911)%65536);m.byte(0x3066,int(f%7==0));m.byte(0x5766,f%2);m.byte(0x5ac9,f//53%3)
                    if f%97==0:m.byte(0x36f3,1)
                    if f%211==0:m.byte(0x36f0,f%256);m.byte(0x5770,f%256);m.byte(0x36f6,f%129);m.byte(0x4ad4,f//211%4);m.byte(0x4ad5,f%6)
                    m.call(0xcc3d,cs_image_base=0xae10,far=False,budget=100000)
                    expected=m.read(0x36d2,12)+m.read(0x36e6,8)+m.read(0x36d0,2)+m.read(0x36ee,1)+m.read(0x36f3,1)+m.read(0x36ef,1)+m.read(0x36f2,1)+m.read(0x36f4,1)+m.read(0x36f0,1)+m.read(0x1e78,2)+m.read(0x4ad4,2)+m.read(0x36f8,2)+m.read(0x36f7,1)+m.read(0x36f6,1)+m.read(0x5770,1)+m.read(0x3da,2)+m.read(0x576d,1)+m.read(0x3f97,1)+m.read(0x576c,1)+bytes(m.u.mem_read(0x6001b,1))+b''.join(events)
                    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-player-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(series=series,frame=f,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);total+=1;compared+=len(expected)
                print('TH05自机',series+1,'/16组，',total,'帧一致',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_player.lua',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_player.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/player/move.cpp',a.repo/'src/main/player/position.cpp',a.repo/'src/main/player/update.cpp',a.repo/'src/main/player/miss.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=16,frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际MAIN完整自机update及其原移动/位置/死亡函数，包含高位输入忽略、无效组合去重试、带符号速度/Shift、18帧射击、option前后位置、72/192复活/无敌、40帧死亡窗口及32帧特效/梦值/库存/调色板/统计。武器、Bomb、物品、火力等级、表现值下限、HUD、游戏结束为明确服务；Bomb边界可在当帧取消死亡以检验顺序。不是四机体武器、Bomb实体或完整原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-player.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN自机通过',total,'帧')
if __name__=='__main__':main()
