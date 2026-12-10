#!/usr/bin/env python3
"""TH16完整敌机更新41D1E0/41D2E0；ECL为空闲线程边界，其余执行原代码。"""
import argparse, hashlib, itertools, json, math, struct, subprocess, tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from lua_data import lua
from pe32_oracle import REGISTERS
from unicorn import UC_HOOK_CODE

ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local A=dofile('mod/GAME/original/16/actor.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local ffi,bit=require('ffi'),require('bit')
for _,c in ipairs(dofile(arg[1]))do
 local scale=c.scale
 local world={difficulty=3,chapter=3,gui={},manager={},player={},spell={},main_bomb={in_use=0},subseason_bomb={in_use=0}}
 local host={scale=function()return scale end,set_scale=function(n)scale=n end,vm=function()return nil end,update_fog=function()end,
  camera_delta=function()return{.25,-.5,.125}end}
 local script={{time=99999,op=1,mask=31,args={}}}
 if c.change then table.insert(script,1,{time=0,op=547,mask=31,args={{type='f',value=.75}}})end
 local a=A.new({game=16,programs={main=script}},'main',world,host,{id=17,life=1000})
 a.flags_low=c.flags;a.slowdown=c.slowdown
 for n,name in ipairs({'abs_pos','rel_pos'})do local p=a[name];local words=ffi.cast('float*',p)
  for j=1,16 do words[j-1]=c.positions[n][j]end;p.flags=c.positions[n][17]
 end
 T.set(a.no_hitbox_dur,3);T.set(a.damaged_timer,3)
 for frame=1,16 do
  a.flags_low=bit.band(a.flags_low,bit.bnot(0x40000));local result=A.update(a);local out={result,scale,a.flags_low,a.flags_high}
  for _,name in ipairs({'prev_final_pos','final_pos','abs_pos','rel_pos'})do local words=ffi.cast('float*',a[name])
   for j=0,15 do out[#out+1]=tonumber(words[j])end;out[#out+1]=tonumber(a[name].flags)
  end
  for _,t in ipairs({a.time_in_ecl,a.time_alive,a.set_invuln,a.no_hitbox_dur,a.damaged_timer,a.drop_season.bonus_timer})do
   for _,key in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[key]end
  end
  for j,x in ipairs(out)do out[j]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    full=o.scratch;a=full+0x120c;o.pack(full+0xc,'I',o.context);o.pack(o.context+0x1018,'I',full)
    o.pack(0x4a6da8,'I',full+0xd0000);o.pack(0x4a6da4,'I',full+0xe0000)
    state={}
    def idle_ecl(uc,address,size,user):
        if state['change']and not state['changed']:o.pack(0x4a5788,'f',.75);state['changed']=True
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,idle_ecl,begin=0x473bc0,end=0x473bc0)
    o.pack(0x4c140c,'3f',.25,-.5,.125)
    cases=[];expected=[]
    for mode,scale,slowdown,change in itertools.product(range(5),(0,.5,1,1.5),(-.25,0,.25,1,1.5),(False,True)):
        relative=(mode+2)%5;flags=0x2d|(0x4000000 if mode%2 else 0)
        c=dict(scale=scale,slowdown=slowdown,change=change,flags=flags,
               positions=[[-24.25,150.125,.25,0,180,.5,.25,.4,32,.125,.2,.75,.1,.25,180,.75,mode],
                          [12.25,-12.5,.125,0,0,0,.125,-.25,8,.0625,-.5,1.25,.25,0,0,.5,relative]])
        cases.append(c);state={'change':change,'changed':False};o.write(a,bytes(0x4530));o.pack(a+0x44b8,'I',full)
        o.pack(a+0x110,'4f',24,24,24,24);o.pack(a+0x4060,'I',flags);o.pack(a+0x2e4,'f',slowdown)
        for n,values in enumerate(c['positions']):o.pack(a+0x88+n*0x44,'16fI',*values)
        for i in range(8):o.pack(a+0x4078+i*0x88,'2i',-1,-1)
        for offset,value in((0x2bc,0),(0x2d0,0),(0x3ffc,2),(0x4010,3),(0x4024,3),(0x403c,60)):
            o.pack(a+offset,'iifII',value-1,value,value,0,1)
        o.pack(0x4a5788,'f',scale)
        for frame in range(16):
            o.pack(a+0x4060,'I',o.unpack(a+0x4060,'I')[0]&~0x40000)
            result=o.call(0x41d1e0,ecx=full);result=result if result<0x80000000 else result-0x100000000
            out=[result,o.unpack(0x4a5788,'f')[0],*o.unpack(a+0x4060,'2I')]
            for offset in(0,0x44,0x88,0xcc):out.extend(o.unpack(a+offset,'16fI'))
            for offset in(0x2bc,0x2d0,0x3ffc,0x4010,0x4024,0x403c):out.extend(o.unpack(a+offset,'iifII'))
            expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-actor-tick-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=1e-6),(n//16,n%16,field,cases[n//16],got,want)
    files=('actor.lua','enemy_commands.lua','enemy_logic.lua','enemy_variables.lua','actor_motion.lua','timer.lua','../modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
                 scope='完整41D1E0/41D2E0及原始运动/逻辑/定时器/空fog；五种运动、全局倍率、敌机slowdown钳位/还原、重复更新门及ECL内改倍率的先后次序。仅ECL运行为空闲线程边界，ANM ID=0且无伤害/体术/回调，不含真实关卡。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-actor-tick.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机主更新原EXE对照通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)

if __name__=='__main__':main()
