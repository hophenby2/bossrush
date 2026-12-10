#!/usr/bin/env python3
"""原始42F4E0物品六状态运动、吸引门、减速抖动与回收。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local old=dofile;local events
dofile=function(path)
 if path=='mod/GAME/original/16/anm_manager.lua'then return{copy_into=function(m,a,id,v)events[#events+1]=id;return v end}
 elseif path=='mod/GAME/original/16/anm_vm.lua'then return{run=function()end}
 else return old(path)end
end
local I=old('mod/GAME/original/16/items.lua');dofile=old
local T=old('mod/GAME/original/16/timer.lua');local R=old('mod/GAME/original/16/random.lua')
for _,c in ipairs(old(arg[1]))do
 local function box(low,high)return{min={x=low,y=low,z=-5},max={x=high,y=high,z=5}}end
 local p={character=c.character,state=c.player_state,pos={x=12.25,y=389.125,z=.5},item_collect_box=box(1000,1100),item_attract_box_focused=box(-1000,1000),item_attract_box_unfocused=box(c.attract and-1000 or 1000,c.attract and 1000 or 1100)}
 local w={player=p,animations={},subseason=c.season,gui={msg=c.dialogue and 99 or nil},main_bomb={in_use=c.main and 1 or 0,timer={current=c.bomb_time}},subseason_bomb={in_use=c.release and 1 or 0,timer={current=c.bomb_time}},unk_dc=0}
 local random=R.new(1234);local m=I.new(w,{scale=function()return c.scale end,unsafe_random=random});m.normal_free={};m.cancel_free={};m.count=1;m.slowdown=c.slowdown
 local index=c.kind>=9 and 601 or 1;local i={index=index,state=c.state,kind=c.kind,position={x=c.x,y=128.125,z=.5},velocity={x=1.25,y=-.5,z=.125},speed=2.2,angle=-1.125,time=T.new(),intangibility=c.delay,force=c.force,speed_towards_player=3,unk_c58=0,
  vm={flags_lo=0,color_1={0,0,0,0},pos={0,0,0},children={}},vm_2={flags_lo=0,color_1={0,0,0,0},pos={0,0,0},children={}}}
 local f=old('mod/GAME/original/modern_vm.lua').f32;i.speed=f(i.speed);T.set(i.time,c.time);m.items[index]=i
 for _=1,48 do
  events={};I.update(m,c.scale,c.focused)
  local out={i.state,i.position.x,i.position.y,i.position.z,i.velocity.x,i.velocity.y,i.velocity.z,i.speed,i.angle,i.intangibility,i.force,i.speed_towards_player,m.count,m.num_items_onscreen,m.slowdown,w.unk_dc,random.seed,random.calls}
  for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=i.time[k]end
  for _,x in ipairs(i.vm.pos)do out[#out+1]=x end;for _,x in ipairs(i.vm.color_1)do out[#out+1]=x end
  for _,x in ipairs(events)do out[#out+1]=x end;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    manager=0x5000000;o.uc.mem_map(manager,0x2000000);player=o.scratch;main=player+0x40000;release=main+0x1000;gui=release+0x1000;sht=gui+0x1000;bullet=0x8000000;o.uc.mem_map(bullet,4096);o.uc.mem_map((bullet+0x1403b24)&~4095,4096);events=[]
    for at,pointer in((0x4a6ddc,manager),(0x4a6ef8,player),(0x4a6da8,main),(0x4a6da4,release),(0x4a6dcc,gui),(0x4a6dac,bullet)):o.pack(at,'I',pointer)
    def copy_vm(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0
        if address!=0x45f980:events.append(o.unpack(sp+8,'i')[0]);pop=8
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x40d460,0x407b20,0x45f980):o.uc.hook_add(UC_HOOK_CODE,copy_vm,begin=at,end=at)
    cases=[];expected=[]
    for state,kind,variant in itertools.product(range(1,7),(1,9,16),range(12)):
        c=dict(state=state,kind=kind,scale=(.5,1,1.5)[variant%3],slowdown=.75 if variant%4==0 else 1,time=(0,31,32,90)[variant%4],delay=(-1,0,1,7)[variant%4],force=variant%2,x=(12.25,190,198,-199)[variant%4],character=3 if variant%2 else 0,season=variant%5,
            player_state=(1,2,4)[variant%3],main=variant==5,release=variant==6,dialogue=variant==7,bomb_time=(59,60,9999,10000)[variant%4],focused=variant%2==0,attract=variant%4==0);cases.append(c)
        for index in(0,600):o.pack(manager+0x14+index*0xc78+0xc50,'i',0)
        item=manager+0x14+(600 if kind>=9 else 0)*0xc78;o.write(item,bytes(0xc78));head=manager+(0xe4b964 if kind>=9 else 0xe4b954);o.pack(head,'4I',0,0,0,0);o.pack(item,'I',head)
        o.pack(item+0xc08,'8f',c['x'],128.125,.5,1.25,-.5,.125,2.2,-1.125);o.pack(item+0xc28,'iifII',c['time']-1,c['time'],c['time'],0,1);o.pack(item+0xc50,'3ifi2i',state,kind,0,3,c['delay'],0,c['force']);o.pack(manager+0xe4b974,'f',c['slowdown'])
        o.pack(player+0x610,'3f',12.25,389.125,.5);o.pack(player+0x165a8,'i',c['player_state']);o.pack(player+0x2c788,'I',sht);o.pack(sht+8,'f',5)
        for ptr,low,high in((player+0x2c7dc,1000,1100),(player+0x2c7f4,-1000,1000),(player+0x2c80c,-1000 if c['attract']else 1000,1000 if c['attract']else 1100)):o.pack(ptr,'6f',low,low,-5,high,high,5)
        o.pack(0x4a52c8,'I',8 if c['focused']else 0);o.pack(0x4a57a4,'i',c['character']);o.pack(0x4a57ac,'i',c['season']);o.pack(0x4a586c,'i',0);o.pack(0x4a6d80,'H2xI',1234,0);o.pack(0x4a5788,'f',c['scale']);o.pack(gui+0x1c8,'I',99 if c['dialogue']else 0)
        for pointer,active in((main,c['main']),(release,c['release'])):o.pack(pointer+0x30,'i',int(active));o.pack(pointer+0x38,'i',c['bomb_time'])
        for frame in range(48):
            events.clear()
            try:o.call(0x42f4e0,ecx=manager,budget=1000000)
            except Exception as error:raise RuntimeError((c,frame,hex(o.uc.reg_read(REGISTERS['eip']))))from error
            alive=o.unpack(item+0xc50,'i')[0];blue,green,red,alpha=o.unpack(item+0x10+0x520,'4B')
            expected.append([alive,*o.unpack(item+0xc08,'8f'),o.unpack(item+0xc60,'i')[0],o.unpack(item+0xc68,'i')[0],o.unpack(item+0xc5c,'f')[0],int(alive!=0),o.unpack(manager+0x1c972dc,'i')[0],o.unpack(manager+0xe4b974,'f')[0],o.unpack(0x4a586c,'i')[0],*o.unpack(0x4a6d80,'H2xI'),*o.unpack(item+0xc28,'iifII'),*o.unpack(item+0x10+0x2c,'3f'),red,green,blue,alpha,*events])
    with tempfile.TemporaryDirectory(prefix='th16-items-motion-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n//48,n%48,cases[n//48],got,want)
        for k,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-5,rel_tol=1e-7),(n//48,n%48,cases[n//48],k,x,y)
    path='mod/GAME/original/16/items.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,scope='完整42F4E0六状态、三倍率、抖动RNG、吸引/自动收集门、延迟/减速/出界与池回收；物品不可拾取、VM不可见，ANM复制是明确边界。未覆盖实际拾取结算/ANM时间轴/绘制或整游戏。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-items-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16物品运动原EXE通过',len(cases),'组、',len(expected),'帧，最大差',maximum)
if __name__=='__main__':main()
