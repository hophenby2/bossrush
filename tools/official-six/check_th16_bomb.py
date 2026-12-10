#!/usr/bin/env python3
"""原始BombInf公共激活/门/更新/冷却，机体虚函数是明确记录边界。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM2
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local B=dofile('mod/GAME/original/16/bomb.lua');local Timer=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local events={};local function log(...)for _,v in ipairs({...})do events[#events+1]=v end end
 local w={bombs=c.bombs,bomb_fragments=2,season_power=c.power,max_season_power=c.maximum,subseason=c.season,player={pos={x=12.25,y=389.125,z=.5}},spell={flags=c.flags,time={current=c.age}},manager=c.manager and{enemy_count_real=c.enemies,can_still_capture_spell=7}or nil,gui=c.gui and{msg=c.dialogue and 99 or nil}or nil}
 B.init_season(w);w.max_season_power=c.maximum
 local host={resource=function()log(1,w.bombs,w.bomb_fragments)end,sound=function(id,x)log(2,id,x)end,begin=function(b)log(3,w.season_power,B.season_level(w));w.season_power=w.season_power+c.begin_delta end,
 tick=function()log(4);return c.finish end,repopulate_options=function()log(5)end,update_season_gauge=function()log(6)end}
 local b=B.new(w,c.sub,host);b.in_use=c.in_use;b.timer=c.timer;b.release_bonus_timer=c.bonus_timer;b.release_bonus=123.25;b.release_bonus_shown=19.75;b.release_bonus_level=3;b.release_bonus_pos={17.5,23.25,.125};b.season_level=4;b.started_during_spell=7
 w.main_bomb=c.main and(c.sub and{in_use=c.main_use}or b)or nil;w.subseason_bomb=c.release and(c.sub and b or{in_use=c.release_use})or nil
 local result=0
 if c.mode=='can'then result=B.can_activate(b)and 1 or 0 elseif c.mode=='activate'then result=B.activate(b)elseif c.mode=='update'then result=B.update(b,c.scale)else B.cooldown(b)end
 local out={result,b.in_use,b.started_during_spell,b.season_level,b.release_bonus,b.release_bonus_shown,b.release_bonus_level,unpack(b.release_bonus_pos)}
 for _,t in ipairs({b.timer,b.release_bonus_timer})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 out[#out+1]=w.bombs;out[#out+1]=w.season_power;out[#out+1]=w.manager and w.manager.can_still_capture_spell or 0
 for _,v in ipairs(events)do out[#out+1]=v end
 for n,v in ipairs(out)do out[n]=string.format('%.17g',v)end;print(table.concat(out,' '))
end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    bomb=o.scratch;main=bomb+0x1000;release=main+0x1000;gui=release+0x1000;manager=gui+0x1000;spell=manager+0x1000;player=bomb+0x10000;vt=bomb+0x80000;begin=vt+0x100;tick=begin+16;events=[];current={}
    o.pack(vt,'2I',begin,tick);o.pack(0x4a6ef8,'I',player);o.pack(0x4a6db0,'I',spell)
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0;result=0
        if address==0x42c390:events.extend((1,*o.unpack(sp+4,'2i')));pop=8
        elif address==0x45e1f0:
            x=struct.unpack('<f',struct.pack('<I',uc.reg_read(UC_X86_REG_XMM2)&0xffffffff))[0];events.extend((2,o.unpack(sp+4,'i')[0],x));pop=4
        elif address==begin:
            power=o.unpack(0x4a5808,'i')[0];level=0
            for threshold in(100,230,390,590,840,1140):
                if power<threshold:break
                level+=1
            events.extend((3,power,level));o.pack(0x4a5808,'i',power+current['begin_delta'])
        elif address==tick:events.append(4);result=current['finish']
        elif address==0x4440e0:events.append(5)
        elif address==0x42c600:events.append(6)
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result&0xffffffff);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x42c390,0x45e1f0,begin,tick,0x4440e0,0x42c600):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[]
    for mode in('can','activate','update','cooldown'):
        for n in range(320):
            sub=n%2==0;time=(-46,-1,0,1,59,60,99)[(n//2)%7];bonus=(0,60,61,180)[(n//7)%4]
            current=dict(mode=mode,sub=sub,bombs=(-1,0,1,8,10)[n%5],power=(-1,0,99,100,229,230,389,390,589,590,839,840,1139,1140,1500)[(n//2)%15],maximum=-5 if n%31==0 else 1140,season=(n//3)%5,
                flags=(0,1,3)[(n//5)%3],age=(59,60)[(n//3)%2],in_use=(0,1,2)[(n//11)%3],main_use=(0,1,2)[(n//13)%3],release_use=(0,1,2)[(n//17)%3],main=n%23!=0,release=n%29!=0,gui=n%19!=0,manager=mode=='activate'or n%37!=0,dialogue=n%7==0,enemies=(0,1,-1)[n%3],scale=(.5,1,1.5)[n%3],finish=n%2,begin_delta=-30 if n%5==0 else 0,
                timer=dict(previous=42,current=time,fraction=time+.25,speed_index=7,control=n%2),bonus_timer=dict(previous=11,current=bonus,fraction=bonus+.25,speed_index=7,control=n%2));cases.append(current)
            o.write(bomb,bytes(0x200));o.pack(bomb,'I',vt);o.pack(bomb+0x30,'i',current['in_use']);o.pack(bomb+0x68,'i',7);o.pack(bomb+0xd4,'2i',int(sub),4);o.pack(bomb+0xdc,'2f',123.25,19.75);o.pack(bomb+0xf8,'i',3);o.pack(bomb+0xfc,'3f',17.5,23.25,.125)
            for at,key in((0x34,'timer'),(0xe4,'bonus_timer')):
                t=current[key];o.pack(bomb+at,'iifII',t['previous'],t['current'],t['fraction'],t['speed_index'],t['control'])
            o.pack(0x4a6da8,'I',(bomb if not sub else main)if current['main']else 0);o.pack(0x4a6da4,'I',(bomb if sub else release)if current['release']else 0);o.pack(main+0x30,'i',current['main_use']);o.pack(release+0x30,'i',current['release_use'])
            o.pack(0x4a6dcc,'I',gui if current['gui']else 0);o.pack(gui+0x1c8,'I',99 if current['dialogue']else 0);o.pack(0x4a6dc0,'I',manager if current['manager']else 0);o.pack(manager+0x18c,'i',current['enemies']);o.pack(manager+0x44,'i',7)
            o.pack(player+0x610,'3f',12.25,389.125,.5);o.pack(spell+0x78,'I',current['flags']);o.pack(spell+0x24,'i',current['age']);o.pack(0x4a57ac,'i',current['season']);o.pack(0x4a5800,'4i',current['bombs'],2,current['power'],current['maximum']);o.pack(0x4a5810,'10i',0,100,130,160,200,250,300,0,0,0);o.pack(0x4a5838,'8i',0,100,230,390,590,840,1140,1140);o.pack(0x4a5788,'f',current['scale']);events.clear()
            result=o.call({'can':0x40dda0,'activate':0x40db20,'update':0x40dd00,'cooldown':0x40e040}[mode],ecx=bomb)
            if result==0xffffffff:result=-1
            if mode=='cooldown':result=0
            row=[result,o.unpack(bomb+0x30,'i')[0],o.unpack(bomb+0x68,'i')[0],o.unpack(bomb+0xd8,'i')[0],*o.unpack(bomb+0xdc,'2f'),o.unpack(bomb+0xf8,'i')[0],*o.unpack(bomb+0xfc,'3f')]
            for at in(0x34,0xe4):row.extend(o.unpack(bomb+at,'iifII'))
            row.extend((o.unpack(0x4a5800,'i')[0],o.unpack(0x4a5808,'i')[0],7 if not current['manager']else o.unpack(manager+0x44,'i')[0]));
            if not current['manager']:row[-1]=0
            row.extend(events);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-bomb-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,cases[n],got,want)
    path='mod/GAME/original/16/bomb.lua';receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=0,
        scope='完整40DB20/40DD00/40DDA0/40E040公共激活、门、计时与释放冷却；原始虚begin/on_tick、声音、HUD及子机重建为显式记录边界，覆盖调用前后季节消耗次序，不含任何机体Bomb/释放实际效果、伤害、绘制或整游戏。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-bomb.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16 Bomb公共调度原EXE对照通过',len(cases),'组，完全一致')
if __name__=='__main__':main()
