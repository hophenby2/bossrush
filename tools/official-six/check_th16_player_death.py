#!/usr/bin/env python3
"""完整443F10/443CD0/444070对照：中弹、丢命、符卡失败及死亡Bomb恢复。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local State=dofile('mod/GAME/original/16/player_state.lua');local M=dofile('mod/GAME/original/16/player_motion.lua')
for _,c in ipairs(dofile(arg[1]))do
 local events={};local tracked=0;local function log(...)for _,v in ipairs({...})do events[#events+1]=v end end
 local p=M.new(0,0,400,6,{},true)
 local w={lives=c.lives,bombs=2,miss_count=c.misses,manager={miss_count=7,can_still_capture_spell=1},spell={flags=c.spell,bonus=123456,time={current=c.age}},main_bomb={in_use=c.bomb}}
 State.init(p,w,{sound=function(id)log(1,id)end,effect=function(id,t)if not t or c.effect_slot>=0 then log(2,id);if t then tracked=88 end end end,
  resource=function(k)log(3,k=='bombs'and 1 or 2)end,body=function(id)log(4,id)end,
  option_signal=function(o,id)log(5,11+o.index,id)end,option_glow_signal=function(o,id)log(5,21+o.index,id)end})
 p.state=1;p.flags=c.silent and 8 or 0;p.num_main_options=4
 for _,o in ipairs(p.main_options)do o.active=2 end
 for _,t in ipairs({p.state_time,p.iframes})do t.previous,t.current,t.fraction,t.speed_index,t.control=42,43,43.25,7,c.control end
 if c.mode=='contact'then State.contact(p)elseif c.mode=='lose'then State.lose_life(p)else State.recover(p)end
 local out={p.state,p.num_main_options,w.lives,w.bombs,w.miss_count,w.manager.miss_count,w.manager.can_still_capture_spell,w.spell.flags,w.spell.bonus,tracked}
 for _,t in ipairs({p.state_time,p.iframes})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 for _,o in ipairs(p.main_options)do out[#out+1]=o.active end
 for _,v in ipairs(events)do out[#out+1]=v end
 for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;effects=owner+0x40000;spell=effects+0x2000;manager=spell+0x1000;bomb=manager+0x1000;gui=bomb+0x1000;events=[];current={}
    for address,value in((0x4a6ef8,owner),(0x4a6db8,effects),(0x4a6db0,spell),(0x4a6dc0,manager),(0x4a6da8,bomb),(0x4a6dcc,gui)):o.pack(address,'I',value)
    o.pack(effects+12,'I',gui+0x1000)
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;pop=0
        if address==0x45e150:events.extend((1,o.unpack(sp+4,'i')[0]));pop=8
        elif address==0x40e5c0:
            out,script=o.unpack(sp+4,'2I');o.pack(out,'I',88);events.extend((2,script));result=out;pop=24
        elif address==0x40e6c0:result=current['effect_slot']&0xffffffff
        elif address in(0x42c390,0x42c280):events.extend((3,1 if address==0x42c390 else 2));pop=8
        elif address==0x407b20:events.extend((4,o.unpack(sp+8,'i')[0]));pop=8
        elif address==0x46f0b0:events.extend((5,*o.unpack(sp+4,'2I')));pop=8
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x45e150,0x40e5c0,0x40e6c0,0x42c390,0x42c280,0x407b20,0x45f980,0x46f0b0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[]
    for mode,flags,age,bombing,control,lives in itertools.product(('contact','lose','recover'),(0,3,0x63,0xff),(59,60),(0,1),(0,3),(0,2)):
        n=len(cases);cases.append(dict(mode=mode,spell=flags,age=age,bomb=bombing,control=control,lives=lives,misses=(0,999998,999999,1000000)[n%4],silent=n%3==0,effect_slot=-1 if n%5==0 else 2))
    for current in cases:
        o.write(owner,bytes(0x2c900));o.write(effects+0x1c,bytes(4096));o.pack(owner+0x165a8,'i',1);o.pack(owner+0x165f4,'i',4);o.pack(owner+0x1664c,'I',8 if current['silent']else 0)
        for at in(0x624,0x16638):o.pack(owner+at,'iifII',42,43,43.25,7,current['control'])
        for i in range(4):o.pack(owner+0x660+i*0xe4,'i',2);o.pack(owner+0x710+i*0xe4,'2I',11+i,21+i)
        o.pack(0x4a57f4,'i',current['lives']);o.pack(0x4a5800,'i',2);o.pack(0x4a57cc,'i',current['misses']);o.pack(manager+0x3c,'3i',7,0,1)
        o.pack(spell+0x24,'i',current['age']);o.pack(spell+0x78,'Ii',current['spell'],123456);o.pack(bomb+0x30,'i',current['bomb']);events.clear()
        o.call({'contact':0x443f10,'lose':0x443cd0,'recover':0x444070}[current['mode']],ecx=owner)
        tracked=o.unpack(effects+0x1c+8,'I')[0]
        out=[o.unpack(owner+0x165a8,'i')[0],o.unpack(owner+0x165f4,'i')[0],o.unpack(0x4a57f4,'i')[0],o.unpack(0x4a5800,'i')[0],o.unpack(0x4a57cc,'i')[0],o.unpack(manager+0x3c,'i')[0],o.unpack(manager+0x44,'i')[0],*o.unpack(spell+0x78,'Ii'),tracked]
        for at in(0x624,0x16638):out.extend(o.unpack(owner+at,'iifII'))
        out.extend(o.unpack(owner+0x660+i*0xe4,'i')[0]for i in range(4));out.extend(events);expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-player-death-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,cases[n],got,want)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=0,
        scope='完整443F10/443CD0/444070；中弹、静默标志、计时器初始化、八帧窗口之外的丢命入口、资源/子机、60帧符卡奖励门和全局miss上限；ANM创建/运行/中断、特效槽和HUD/声音为显式记录边界，不含逐帧主状态或实际Bomb。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/player_state.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-player-death.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16中弹/丢命/恢复通过',len(cases),'组，完全一致')
if __name__=='__main__':main()
