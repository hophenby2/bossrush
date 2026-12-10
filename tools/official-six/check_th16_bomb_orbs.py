#!/usr/bin/env python3
"""真实灵梦球410550逐帧运动与敌机查找；ANM查询是记录边界。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local old=dofile;local ffi=require('ffi');local vm
dofile=function(p)if p=='mod/GAME/original/16/anm_manager.lua'then return{get=function()return vm end}else return old(p)end end
local O=old('mod/GAME/original/16/bomb_orbs.lua');dofile=old
local T=old('mod/GAME/original/16/timer.lua')
for _,c in ipairs(old(arg[1]))do
 local p={pos={x=12.25,y=389.125,z=.5},animations={}};local e={id=17,flags_low=c.flags,final_pos={pos={x=20,y=180,z=0}}}
 local b={world={player=p,manager=c.manager and{first=e}or nil},host={scale=function()return c.scale end}}
 local o=O.new()[1];o.index=c.index;o.anm_id=1;T.set(o.timer,c.time);o.timer.speed_index=7
 local m=o.motion;m.pos.x,m.pos.y,m.pos.z=-12,300,.25;m.velocity.x,m.velocity.y,m.velocity.z=12,389,.5
 m.angle,m.speed,m.radial.distance,m.radial.speed,m.flags=-1.8,c.speed,120,.049087386, c.time<=90 and 2 or 0
 o.move={x=2.25,y=-3.125,z=0};vm=c.alive and{entity_pos={1,2,3}}or nil
 for _=1,48 do
  O.update(b,o)
  local out={};local values=ffi.cast('const float*',m);for n=0,15 do out[#out+1]=tonumber(values[n])end;out[#out+1]=tonumber(m.flags)
  for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=o.timer[k]end
  for _,k in ipairs({'x','y','z'})do out[#out+1]=o.move[k]end;out[#out+1]=o.target_id
  for _,x in ipairs(vm and vm.entity_pos or{1,2,3})do out[#out+1]=x end
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    orb=o.scratch;player=orb+0x10000;manager=orb+0x20000;enemy=orb+0x30000;node=orb+0x40000;vm=orb+0x50000;current={}
    o.pack(0x4a6ef8,'I',player);o.pack(manager+0x180,'I',node);o.pack(node,'3I',enemy,0,0);o.pack(enemy+0x5740,'I',17);o.pack(enemy+0x1250,'3f',20,180,0)
    def lookup(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],vm if current['alive']else 0);uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,lookup,begin=0x46efa0,end=0x46efa0);cases=[];expected=[]
    for index,scale,time,variant in itertools.product((0,3,7),(.5,1,1.5),(80,89,90,119,159,170),(0,1,2)):
        current=dict(index=index,scale=scale,time=time,manager=variant!=2,flags=0 if variant!=1 else 0xc000021,alive=variant!=1,speed=(1.125,4.25,7.875)[variant]);cases.append(current)
        o.write(orb,bytes(0xe0));o.pack(orb,'I',1);o.pack(orb+4,'3f',-12,300,.25);o.pack(orb+0x1c,'4f',current['speed'],-1.8,120,.049087386);o.pack(orb+0x38,'3f',12,389,.5);o.pack(orb+0x44,'I',2 if time<=90 else 0);o.pack(orb+0xa4,'iifII',time-1,time,time,7,1);o.pack(orb+0xb8,'3f',2.25,-3.125,0);o.pack(orb+0xcc,'i',index)
        o.pack(player+0x610,'3f',12.25,389.125,.5);o.pack(0x4a6dc0,'I',manager if current['manager']else 0);o.pack(enemy+0x526c,'I',current['flags']);o.pack(0x4a5788,'f',scale);o.pack(vm+0x5e0,'3f',1,2,3)
        for _ in range(48):
            o.call(0x410550,ecx=orb,budget=100000);expected.append([*o.unpack(orb+4,'16fI'),*o.unpack(orb+0xa4,'iifII'),*o.unpack(orb+0xb8,'3f'),o.unpack(orb+0xc4,'i')[0],*o.unpack(vm+0x5e0,'3f')])
    with tempfile.TemporaryDirectory(prefix='th16-bomb-orbs-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for k,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-5,rel_tol=1e-7),(n//48,n%48,cases[n//48],k,x,y)
    path='mod/GAME/original/16/bomb_orbs.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,scope='完整410550，真实PosVel/计时/最近敌机查找/引用/atan2/sqrt；覆盖三倍率、盘旋/发射/追踪/出界减速及不可锁定敌机，ANM查询为明确边界。不含球创建/爆炸、Bomb总调度、GPU或整游戏。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-bomb-orbs.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16灵梦球原EXE通过',len(cases),'组、',len(expected),'帧，最大差',maximum)
if __name__=='__main__':main()
