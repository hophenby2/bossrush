#!/usr/bin/env python3
"""原始442560的正常/脚本状态、伤害源推进、闪烁、判定盒与射击门。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local real=dofile;local ffi=require('ffi');local M=real('mod/GAME/original/16/player_motion.lua');local S=real('mod/GAME/original/16/player_shooting.lua')
local moves,fires,updates,stops,after,clears,cancelb,cancell,resources,items=0,0,0,0,0,0,0,0,0,{}
local fakeM={move=function()moves=moves+1 end,quantize=M.quantize,refresh=function()end}
local fakeC={shooting={tick=function()fires=fires+1 end,disable=S.disable},update=function()updates=updates+1 end}
dofile=function(path)if path=='mod/GAME/original/16/player_motion.lua'then return fakeM elseif path=='mod/GAME/original/16/player_shots.lua'then return fakeC end;return real(path)end
local State=real('mod/GAME/original/16/player_state.lua');dofile=real
local D=real('mod/GAME/original/16/player_damage.lua');local T=real('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 moves,fires,updates,stops,after,clears,cancelb,cancell,resources,items=0,0,0,0,0,0,0,0,0,{}
 local p=M.new(c.character,0,400,6,{},true);p.pos={x=-12.25,y=300.5,z=.25};p.vm={flags_lo=0x67003,color_2={10,20,30,40},scale={2,3}}
 local scale=c.scale;local w={power=400,lives=3,bombs=2,replay_mode=0,manager=c.manager and{enemy_count_real=c.enemies}or nil}
 State.init(p,w,{scale=function()return scale end,set_scale=function(n)scale=n end,update_body=function()end,afterimage=function(red)after=red and 2 or 1 end,
  cancel_bullets=function()cancelb=cancelb+1 end,cancel_lasers=function()cancell=cancell+1 end,resource=function()resources=resources+1 end,
  item=function(kind,pos,angle,speed)items[#items+1]={kind,pos.x,pos.y,pos.z,angle,speed}end,
  dialogue=function()return c.dialogue end,game_cleared=function()return c.cleared end,clear_lasers=function()clears=clears+1 end})
 p.state=c.state;p.flags=c.flags;p.multiplier=c.multiplier;p.player_scale=c.player_scale;p.push_velocity={x=1,y=2,z=3}
 for _,r in ipairs({{p.state_time,c.time},{p.stage_time,10},{p.shot_stage_time,c.shot_time},{p.iframes,c.iframes}})do
  r[1].previous,r[1].current,r[1].fraction,r[1].speed_index,r[1].control=r[2]-1,r[2],r[2]+.25,2,3
 end
 S.init(p,{stop_sound=function()stops=stops+1 end});T.set(p.short_time,11);T.set(p.long_time,34)
 p.areas=D.new({})
 for i=0,3 do local a=p.areas.records[i];a.flags=i==3 and 0 or i==0 and 1 or i==1 and 3 or 7
  a.radius,a.growth,a.angle,a.angular_speed=2+i,-.125,-.3+i,.025;a.motion.pos.x,a.motion.pos.y,a.motion.pos.z=-3,120,.25;a.motion.speed,a.motion.angle=1.125,1.3
  local time=({1,2,30,7})[i+1];a.time.previous,a.time.current,a.time.fraction,a.time.speed_index,a.time.control=time-1,time,time+.25,2,3;a.last_enemy=17
 end
 State.update(p,{},c.scale)
 local out={p.state,moves,fires,updates,stops,after,clears,p.vm.flags_lo,unpack(p.vm.color_2)};out[#out+1]=p.vm.scale[1];out[#out+1]=p.vm.scale[2];out[#out+1]=p.multiplier
 for _,v in ipairs({p.state_time,p.stage_time,p.shot_stage_time,p.iframes,p.short_time,p.long_time})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=v[k]end end
 for _,v in ipairs({p.item_collect_box,p.item_attract_box_focused,p.item_attract_box_unfocused})do for _,side in ipairs({'min','max'})do for _,k in ipairs({'x','y','z'})do out[#out+1]=v[side][k]end end end
 out[#out+1]=p.hurtbox_min.x;out[#out+1]=p.hurtbox_min.y;out[#out+1]=p.hurtbox_max.x;out[#out+1]=p.hurtbox_max.y
 for _,v in ipairs({cancelb,cancell,resources,scale,w.power,w.bombs,p.power,p.areas.last,p.pos.x,p.pos.y,p.pos.z,p.fixed.x,p.fixed.y,p.death_pos.x,p.death_pos.y,p.death_pos.z,#items})do out[#out+1]=v end
 for _,r in ipairs(items)do for _,v in ipairs(r)do out[#out+1]=v end end
 for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end
 local bytes=ffi.string(p.areas.records,4*ffi.sizeof(D.Type));print(table.concat(out,' ')..' | '..bytes:gsub('.',function(s)return string.format('%02x',s:byte())end))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;manager=owner+0x40000;gui=manager+0x1000;thread=gui+0x1000;effect=thread+0x1000;vm=effect+0x1000;events={};current={}
    for address,ptr in((0x4a6ef8,owner),(0x4a6dcc,gui),(0x4a6dd4,thread),(0x4c0f48,manager),(0x4a6db8,effect)):o.pack(address,'I',ptr)
    o.pack(0x4a6da8,'I',0);o.pack(0x4a6da4,'I',0)
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;pop=0
        key={0x441cf0:'moves',0x4455d0:'fires',0x4456d0:'updates',0x45e2a0:'stops',0x431af0:'clears',0x416d20:'cancelb',0x431a70:'cancell',0x42c390:'resources'}.get(address)
        if key:events[key]=events.get(key,0)+1
        if address==0x40e5c0:
            out=o.unpack(sp+4,'I')[0];o.pack(out,'I',88);o.pack(vm+0x520,'I',0);result=out;pop=24;events['after']=1
        elif address==0x46efa0:result=vm;pop=4
        elif address==0x45edb0:pop=4
        elif address==0x431af0:pop=8
        elif address==0x45e2a0:pop=4
        elif address==0x416d20:pop=8
        elif address==0x431a70:pop=12
        elif address==0x42c390:pop=8
        elif address==0x430960:
            kind,pos=o.unpack(sp+4,'2I');angle,speed=o.unpack(sp+16,'2f');events.setdefault('items',[]).append((kind,*o.unpack(pos,'3f'),angle,speed));pop=28
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x441cf0,0x4455d0,0x4456d0,0x45e2a0,0x431af0,0x45f980,0x40e5c0,0x46efa0,0x45edb0,0x416d20,0x431a70,0x42c390,0x430960,0x4440e0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[];areas=[]
    for n in range(384):cases.append(dict(character=n%4,state=3 if n%7==0 else 1,flags=(0,4,16,32)[n%4],multiplier=1.5 if n%5==0 else 1,player_scale=(.5,1,1.25)[n%3],scale=(.5,.995,1,1.5)[(n//16)%4],time=(0,3,7,15,60)[n%5],iframes=(-1,0,1,8)[(n//4)%4],shot_time=(0,18,19,20)[(n//64)%4],manager=n%11!=0,enemies=0 if n%13==0 else 1,dialogue=n%17==0,cleared=n%19==0))
    for n in range(192):
        state=(0,2,4)[n%3];time=(0,3,7,15,29,30,59,60)[(n//3)%8]
        if state==4:time=min(time,7)
        cases.append(dict(character=n%4,state=state,flags=(0,16)[n%2],multiplier=1,player_scale=1.25,scale=(.5,.995,1,1.5)[(n//24)%4],time=time,iframes=8,shot_time=20,manager=True,enemies=1,dialogue=False,cleared=False))
    for current in cases:
        o.write(owner,bytes(0x2c900));o.write(vm,bytes(0x600));o.pack(owner+0x610,'3f',-12.25,300.5,.25);o.pack(owner+0x61c,'2i',0,51200);o.pack(owner+0x165a8,'i',current['state']);o.pack(owner+0x1664c,'I',current['flags']);o.pack(owner+0x16688,'4f',current['multiplier'],1,2,3)
        for at,time in((0x624,current['time']),(0x638,10),(0x64c,current['shot_time']),(0x16638,current['iframes'])):o.pack(owner+at,'iifII',time-1,time,time+.25,2,3)
        for at,time in((0x165cc,11),(0x165e0,34)):o.pack(owner+at,'iifII',time-1,time,time,0,1)
        o.pack(owner+0x2c748,'9f',1.5,1.5,5,30,30,5,50,50,5);o.pack(owner+0x2c7c8,'f',current['player_scale']);o.pack(owner+0x14+0x530,'I',0x67003);o.pack(owner+0x14+0x524,'4B',30,20,10,40);o.pack(owner+0x14+0x50,'2f',2,3)
        o.pack(0x4a5788,'f',current['scale']);o.pack(0x4a57a4,'i',current['character']);o.pack(0x4a6dc0,'I',manager if current['manager']else 0);o.pack(manager+0x18c,'i',current['enemies']);o.pack(gui+0x1c8,'I',int(current['dialogue']));o.pack(thread+0x88,'I',0x4000 if current['cleared']else 0)
        o.pack(0x4a57e4,'3i',400,400,100);o.pack(0x4a57f4,'i',3);o.pack(0x4a5800,'i',2)
        for i,time in enumerate((1,2,30,7)):
            at=owner+0xd114+i*0x94;o.pack(at,'I',0 if i==3 else 1 if i==0 else 3 if i==1 else 7);o.pack(at+4,'4f',2+i,-.125,-.3+i,.025);o.pack(at+0x1c,'3f',-3,120,.25);o.pack(at+0x34,'2f',1.125,1.3);o.pack(at+0x60,'iifII',time-1,time,time+.25,2,3);o.pack(at+0x84,'i',17)
        o.write(0x4d9e2c,b'\xff'*48);o.write(0x4d9e5c,bytes(48));events.clear();o.call(0x442560,ecx=owner,budget=200000)
        events['stops']=sum(id in(30,55)and count==-1 for id,count in zip(o.unpack(0x4d9e2c,'12i'),o.unpack(0x4d9e5c,'12i')))
        color=o.unpack(owner+0x14+0x524,'4B');after=2 if events.get('after')and o.unpack(vm+0x520,'I')[0]==0xffff0000 else events.get('after',0)
        out=[o.unpack(owner+0x165a8,'i')[0],*(events.get(k,0)for k in('moves','fires','updates','stops')),after,events.get('clears',0),o.unpack(owner+0x14+0x530,'I')[0],color[2],color[1],color[0],color[3],*o.unpack(owner+0x14+0x50,'2f'),o.unpack(owner+0x16688,'f')[0]]
        for at in(0x624,0x638,0x64c,0x16638,0x165cc,0x165e0):out.extend(o.unpack(owner+at,'iifII'))
        for at in(0x2c7dc,0x2c7f4,0x2c80c):out.extend(o.unpack(owner+at,'6f'))
        lo=o.unpack(owner+0x2c730,'6f');out.extend((lo[0],lo[1],lo[3],lo[4]));expected.append(out);areas.append(o.read(owner+0xd114,4*0x94).hex())
        items=events.get('items',[]);out.extend((events.get('cancelb',0),events.get('cancell',0),events.get('resources',0),o.unpack(0x4a5788,'f')[0],o.unpack(0x4a57e4,'i')[0],o.unpack(0x4a5800,'i')[0],o.unpack(0x4a57e4,'i')[0],o.unpack(owner+0xd110,'i')[0],*o.unpack(owner+0x610,'3f'),*o.unpack(owner+0x61c,'2i'),*o.unpack(owner+0x2c76c,'3f'),len(items)))
        for row in items:out.extend(row)
    with tempfile.TemporaryDirectory(prefix='th16-player-frame-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        left,right=line.split(' | ');got=list(map(float,left.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert abs(x-y)<=1e-6,(n,cases[n],field,x,y)
        assert right==areas[n],(n,'持续伤害源逐帧字节不同')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,damage_bytes_compared=len(cases)*4*0x94,
        scope='完整442560的正常/脚本、死亡掉火/复活和未按Bomb的8帧窗口前状态；伤害源运动/增长/寿命、闪烁、缩放/物品盒、三时钟、20帧射击门。移动/射击实现、ANM、声音/清弹/物品/HUD为显式边界；不含丢命函数、负残机游戏结束或实际Bomb。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/player_state.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-player-frame.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16自机逐帧后半段通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
