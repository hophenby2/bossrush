#!/usr/bin/env python3
"""原始TH16整颗子弹更新与Lua弹池交接；ANM/玩家接触明确使用边界夹具。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from lua_data import lua
from pe32_oracle import PE32Oracle
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX,UC_X86_REG_ESP,UC_X86_REG_EIP,UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
PROGRAMS=([],[dict(type=0x80000000,a=3),dict(type=0x40000,r=-.5,s=1.25)],
 [dict(type=256,a=20),dict(type=4,r=.03125,s=.125,a=3),dict(type=0x40000,r=.5,s=1.75)],
 [dict(type=2,a=0),dict(type=8,r=.015625,s=.0625,a=9)],
 [dict(type=0x4000000,a=3),dict(type=0x400000,r=.5,s=2,a=9,b=4),dict(type=0x40000,r=-.25,s=1.5)],
 [dict(type=0x8000,a=7),dict(type=0x80000000,a=1),dict(type=0x10000,a=0,b=2),dict(type=0x40000,r=.125,s=2.5)])
LUA=r'''
local ffi=require('ffi');local B=dofile('mod/GAME/original/16/bullets.lua');local G=dofile('mod/GAME/original/16/emitters.lua')
local R=dofile('mod/GAME/original/16/random.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
local function u(x)return x<0 and x+4294967296 or x end
for _,c in ipairs(dofile(arg[1]))do
 local ready=0;local A={new=function()return{}end,release=function()end,signal=function()end,run=function()return false end,
  sprite=function()return 16,24 end,visible=function()return true end,variable=function()return ready end,reset_contact=function()end,blend=function()end}
 local p=B.new({animation=A,random=R.new(123),aim=function(o)return V.f32(math.atan2(V.f32(400-o.y),V.f32(-o.x)))end,
  bounce_size=function()return{0,0}end,protect_range=function()return 0 end,collision=function()return 0 end,
  cancel_sound=44,event=function(name)assert(name=='spawn'or name=='update'or name=='delete')end})
 local r=ffi.new(G.Record);r.count,r.layers,r.aim_type,r.spd1,r.shot_transform_sfx=1,1,1,2,-1
 r.pos.x,r.pos.y,r.ang_aim=c.x,c.y,.7
 for n,values in ipairs(c.program)do for k,v in pairs(values)do r.ex[n-1][k]=v end end
 B.emit(p,r,{},c.scale);local b=p.slots[2000]
 local function dump()
  local out={b.state,u(b.flags),b.x,b.y,b.z,b.vx,b.vy,b.vz,b.speed,b.angle,b.invuln,b.offscreen_grace,b.command_index,b.loop_count,u(b.ex_flags),b.tag or 0,b.layer,b.scale,b.scale_i.duration}
  for _,t in ipairs({b.state_time,b.time_alive})do for _,x in ipairs({t.previous,t.current,t.fraction,t.speed_index,t.control})do out[#out+1]=x end end
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
 dump();for frame=1,40 do ready=frame>=5 and 1 or 0;B.update(p,c.scale,c.paused and frame<8);dump()end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    b=o.scratch;mgr=b+0x20000;o.pack(0x4a6dac,'I',mgr);o.pack(0x4a6ef8,'I',b+0x10000);o.pack(b+0x10610,'3f',0,400,0)
    o.pack(0x4c0f48,'I',0x5000000);o.uc.mem_map(0x684f000,4096);o.pack(0x684f4f0,'I',b+0x30000);o.pack(b+0x3011c,'I',b+0x40000);o.pack(b+0x40034,'2f',24,16)
    # 仅动画执行和玩家碰撞这两个边界返回0；不把本检查写成动画/碰撞验收。
    def boundary(uc,address,size,user):
        sp=uc.reg_read(UC_X86_REG_ESP);pc=o.unpack(sp,'I')[0]
        uc.reg_write(UC_X86_REG_EAX,0);uc.reg_write(UC_X86_REG_ESP,sp+4+(4 if address==0x4124b0 else 0));uc.reg_write(UC_X86_REG_EIP,pc)
    for at in(0x45f980,0x4124b0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    expected=[];cases=[]
    def snapshot():
        row=[o.unpack(b+0xc72,'H')[0],o.unpack(b+0x20,'I')[0],*o.unpack(b+0xc20,'8f'),o.unpack(b+0x24,'i')[0],
            *o.unpack(b+0xc58,'i'),*o.unpack(b+0xc60,'iiI'),o.unpack(b+0xc4c,'i')[0],o.unpack(b+0xc84,'i')[0],o.unpack(b+0x141c,'f')[0],o.unpack(b+0x1414,'i')[0]]
        for at in(0x144c,0x1460):row.extend(o.unpack(b+at,'iifII'))
        expected.append(row)
    for program,scale,(x,y),paused in itertools.product(PROGRAMS,(.5,1,1.5),((12.5,128),(-200,-50),(180,430)),(False,True)):
        c=dict(program=program,scale=scale,x=x,y=y,paused=paused);cases.append(c);o.write(b,bytes(0x1500));o.write(mgr,bytes(0x100))
        theta=struct.unpack('<f',struct.pack('<f',.7))[0];vx,vy=math.cos(theta)*2,math.sin(theta)*2
        vx,vy=struct.unpack('<2f',struct.pack('<2f',vx,vy))
        o.pack(b+0xc20,'8f',x,y,.1,vx,vy,0,2,theta);o.pack(b+0xc80,'2i',-1,5);o.pack(b+0xc72,'H',1);o.pack(b+0x20,'I',19)
        o.pack(b+0xc58,'i',5);o.pack(b+0x141c,'f',1);o.pack(b+0xc38,'4f',2,theta,2.4,2.4)
        for at in(0x1420,0x1434,0x144c,0x1460):o.pack(b+at,'iifII',-1,0,0,0,1)
        for n,command in enumerate(program):
            values=dict(r=0,s=0,m=0,n=0,a=0,b=0,c=0,d=0,type=0,slot=0,string_id=0);values.update(command)
            o.pack(b+0xc88+n*0x2c,'4f4iIiI',*[values[k]for k in('r','s','m','n','a','b','c','d','type','slot','string_id')])
        o.pack(0x4a5788,'f',scale)
        if program and program[0]['type']==2:
            o.pack(b+0xc72,'H',2);o.pack(b+0xc20,'3f',x-vx*4,y-vy*4,.1);o.pack(b+0xc60,'i',1)
        o.call(0x413860,ecx=b);snapshot()
        for frame in range(1,41):
            if o.unpack(b+0xc72,'H')[0]:
                o.pack(b+0x4c8,'i',int(frame>=5))
                result=0 if paused and frame<8 else o.call(0x411e70,ecx=b)
                if result!=0xffffffff:o.call(0x406190,args=(0,),ecx=b+0x144c)
            snapshot()
    with tempfile.TemporaryDirectory(prefix='th16-bullet-pool-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n//41,cases[n//41],n%41,field,x,y)
    files=('mod/GAME/original/16/bullets.lua','mod/GAME/original/16/bullet_motion.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/emitters.lua','mod/GAME/original/16/bullet_types.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=len(actual),max_absolute_error=maximum,
        scope='原始411E70/413860/406190；出生、活动、离屏回收、等待/延迟、插值、同帧重入、有限循环和暂停状态；ANM执行/玩家接触使用明确返回0的边界夹具，不含其内部行为，不代表游戏内实测。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-bullet-pool.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 弹池生命周期原EXE对照通过',len(cases),'组、',len(actual),'份状态，最大差值',maximum)
if __name__=='__main__':main()
