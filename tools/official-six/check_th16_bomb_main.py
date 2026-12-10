#!/usr/bin/env python3
"""原始文/琪露诺/魔理沙Bomb启动与逐帧更新，保留真实RNG和伤害源分配。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local old=dofile;local bit=require('bit');local ffi=require('ffi');local VM=old('mod/GAME/original/modern_vm.lua');local D=old('mod/GAME/original/16/player_damage.lua')
local T=old('mod/GAME/original/16/timer.lua');local R=old('mod/GAME/original/16/random.lua');local events,ids,vms,nextid
local function log(...)for _,x in ipairs({...})do events[#events+1]=x end end
local function rect(which,pos,size,angle,mode)log(which,pos.x,pos.y,pos.z,size.x,size.y,angle,mode)end
function dofile(path)
 if path=='mod/GAME/original/16/anm_manager.lua'then return{
  create=function(m,a,id,pos)nextid=nextid+1;log(1,id,unpack(pos));return{manager_id=nextid}end,
  get=function(m,id)return vms[id]end,interrupt_tree=function(v)if v then log(2,v.manager_id,1)end end}
 elseif path=='mod/GAME/original/16/effects.lua'then return{create=function(e,kind,pos)log(3,kind,unpack(pos));return vms[3]end}
 elseif path=='mod/GAME/original/16/bullets.lua'then return{
  clear_rectangle=function(m,pos,size,angle,mode)rect(4,pos,size,angle,mode)end,
  clear=function(m,pos,radius,mode)log(6,pos[1],pos[2],pos[3],radius,mode)end}
 elseif path=='mod/GAME/original/16/laser_manager.lua'then return{
  cancel_rectangle=function(m,pos,size,angle)rect(5,pos,size,angle,1)end,
  cancel_radius=function(m,pos,radius,mode,skip)log(7,pos.x,pos.y,pos.z,radius,mode,skip)end}
 else return old(path)end
end
local Main=dofile('mod/GAME/original/16/bomb_main.lua');dofile=old
for _,c in ipairs(old(arg[1]))do
 events={};nextid=0;vms={};for n=1,3 do vms[n]={manager_id=n,flags_lo=0x1e7,flags_hi=0,rotation={0,0,.25},entity_pos={12.25,128.125,.5},scale={c.vm_scale,c.vm_scale},children={}}end
 local p={character=c.character,archive='pl',animations={},areas=D.new({}),pos={x=12.25,y=389.125,z=.5},attempted_velocity={x=c.dx},iframes=T.new(),flags=8,multiplier=1}
 T.set(p.iframes,7);local w={player=p,spell={flags=c.flags,bonus=123456,time={current=c.age}},manager={bomb_count=5},random=R.new(c.seed),bullets={},lasers={},effects={}}
 local b=Main.new(w,{centered_sound=function(id)log(8,id)end,screen_effect=function(...)log(9,...)end,scale=function()return c.scale end});w.main_bomb=b;b.in_use=c.in_use;b.timer=c.timer
 b.pos={17.5,128.25,.125};b.speed=c.speed;b.angle=c.angle;b.anm_id,b.anm_id_secondary=1,2
 if not c.alive then vms[1]=nil end
 local result=c.mode=='begin'and Main.begin(b)or Main.tick(b)
 local out={result,b.pos[1],b.pos[2],b.pos[3],b.speed,b.angle,b.anm_id,b.anm_id_secondary,w.spell.flags,w.spell.bonus,w.manager.bomb_count,w.random.seed,w.random.calls}
 for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=p.iframes[k]end
 for n=1,3 do local v=vms[n];if v then out[#out+1]=v.flags_lo;for _,x in ipairs(v.rotation)do out[#out+1]=x end;for _,x in ipairs(v.entity_pos)do out[#out+1]=x end else for _=1,7 do out[#out+1]=0 end end end
 out[#out+1]=p.flags;out[#out+1]=p.multiplier;out[#out+1]=p.areas.last
 for n=1,p.areas.last do local a=p.areas.records[n];local bytes=ffi.string(a,ffi.sizeof(D.Type));for j=1,#bytes,4 do out[#out+1]=ffi.cast('const uint32_t*',ffi.cast('const uint8_t*',p.areas.records)+n*ffi.sizeof(D.Type)+j-1)[0]end end
 for _,x in ipairs(events)do out[#out+1]=x end
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    bomb=o.scratch;player=bomb+0x10000;spell=bomb+0x30000;manager=spell+0x1000;effects=manager+0x1000;laser_manager=effects+0x2000;laser=laser_manager+0x1000;vt=laser+0x1000;laser_cancel=vt+0x100
    animation={n:bomb+0x40000+n*0x1000 for n in(1,2,3)};events=[];current={};nextid=0
    for address,value in((0x4a6ef8,player),(0x4a6db0,spell),(0x4a6dc0,manager),(0x4a6da8,bomb),(0x4a6db8,effects),(0x4a6ee0,laser_manager)):o.pack(address,'I',value)
    o.pack(laser_manager+0x14,'I',laser);o.pack(laser,'I',vt);o.pack(laser+8,'I',0);o.pack(laser+0x10,'I',0);o.pack(vt+0x24,'I',laser_cancel)
    def xmm(reg):return struct.unpack('<f',struct.pack('<I',o.uc.reg_read(reg)&0xffffffff))[0]
    def boundary(uc,address,size,user):
        nonlocal nextid
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0;result=0
        if address==0x40e5c0:
            out,script,pos=o.unpack(sp+4,'3I');nextid+=1
            if current['character']==3 and nextid==2:
                screen=bomb+0x80000;assert o.unpack(screen+0xc,'I')[0]==8 and o.unpack(screen+0x18,'4i')==(3,60,240,30)
                events.extend((9,8,3,60,240,30,0))
            events.extend((1,script,*o.unpack(pos,'3f')));o.pack(out,'I',nextid);result=out;pop=24
        elif address==0x46efa0:
            id=o.unpack(sp+4,'I')[0];result=animation.get(id,0)if id!=1 or current['alive']else 0;pop=4
        elif address==0x46f0b0:
            id,event=o.unpack(sp+4,'2I')
            if id in animation and(id!=1 or current['alive']):events.extend((2,id,event))
            pop=8
        elif address in(0x40e730,0x418af0):
            if address==0x418af0:out,kind,pos=o.unpack(sp+4,'3I');o.pack(out,'I',3);result=out;pop=16
            else:kind,pos=o.unpack(sp+4,'2I');result=0x80000000;pop=12
            events.extend((3,kind,*o.unpack(pos,'3f')))
        elif address==0x40e6c0:result=0
        elif address==0x416e20:
            pos,size,mode=o.unpack(sp+4,'3I');events.extend((4,*o.unpack(pos,'3f'),*o.unpack(size,'2f'),xmm(UC_X86_REG_XMM3),mode));pop=12
        elif address==0x431950:
            pos,size=o.unpack(sp+4,'2I');events.extend((5,*o.unpack(pos,'3f'),*o.unpack(size,'2f'),xmm(UC_X86_REG_XMM3),1));pop=16
        elif address==0x416d20:
            pos,mode=o.unpack(sp+4,'2I');events.extend((6,*o.unpack(pos,'3f'),xmm(UC_X86_REG_XMM2),mode));pop=8
        elif address==laser_cancel:
            pos=o.unpack(sp+4,'I')[0];radius,mode,skip=o.unpack(sp+8,'fii');events.extend((7,*o.unpack(pos,'3f'),radius,mode,skip));pop=16
        elif address==0x45e150:events.extend((8,o.unpack(sp+4,'i')[0]));pop=8
        elif address==0x4749ac:assert o.unpack(sp+4,'I')[0]==0x40;result=bomb+0x80000
        elif address==0x477920:
            dest,value,length=o.unpack(sp+4,'3I');o.write(dest,bytes([value&255])*length);result=dest
        elif address==0x401730:result=bomb+0x81000;pop=4
        elif address==0x401300:pop=8
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x40e5c0,0x46efa0,0x46f0b0,0x40e730,0x418af0,0x40e6c0,0x416e20,0x431950,0x416d20,laser_cancel,0x45e150,0x4749ac,0x477920,0x401730,0x401300):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[]
    for character,mode,n in itertools.product((1,2,3),('begin','tick'),range(160)):
        time=(0,1,29,30,59,60,61,249,250,299,300,301)[n%12]
        current=dict(character=character,mode=mode,dx=(-576,-128,0,128,576)[n%5],flags=(0,1,3,35)[n%4],age=(59,60)[n%2],in_use=(0,1,2)[n%3],alive=n%11!=0 or mode=='begin',seed=(0,1,0x1234,0xffff)[n%4],scale=(.5,1,1.5)[n%3],speed=(-.125,0,.225)[n%3],angle=(-1.75,-1.5,.25)[n%3],vm_scale=(.5,16,173.25)[n%3],timer=dict(previous=time-(n%2),current=time,fraction=time+.25,speed_index=0,control=1));cases.append(current)
        o.write(bomb,bytes(0x200));o.pack(bomb,'I',0x491de8 if character==2 else 0x491db0);o.pack(bomb+0x14,'4f',17.5,128.25,.125,current['speed']);o.pack(bomb+0x2c,'fi',current['angle'],current['in_use']);t=current['timer'];o.pack(bomb+0x34,'iifII',t['previous'],t['current'],t['fraction'],t['speed_index'],t['control']);o.pack(bomb+0x5c,'III',1,0,2)
        # 原Cirno虚表的cancel指针独立记录，避免依赖虚表版本号猜测。
        if character in(1,3):
            o.pack(vt+0x200,'5I',0,0,0,0,0x40f4c0 if character==1 else 0x40fe80);o.pack(bomb,'I',vt+0x200)
        o.write(player+0xd110,bytes(4+256*0x94));o.pack(player+0x610,'3f',12.25,389.125,.5);o.pack(player+0x16660,'f',current['dx']);o.pack(player+0x16638,'iifII',6,7,7,0,1);o.pack(player+0x1664c,'I',8);o.pack(player+0x16688,'f',1)
        o.pack(spell+0x78,'Ii',current['flags'],123456);o.pack(spell+0x24,'i',current['age']);o.pack(manager+0x40,'i',5);o.pack(0x4a6d88,'H2xI',current['seed'],0);o.pack(0x4a5788,'f',current['scale']);o.pack(effects+0x1c,'I',3);nextid=0;events.clear()
        for vm in animation.values():o.write(vm,bytes(0x600));o.pack(vm+0x40,'f',.25);o.pack(vm+0x50,'2f',current['vm_scale'],current['vm_scale']);o.pack(vm+0x530,'I',0x1e7);o.pack(vm+0x5e0,'3f',12.25,128.125,.5)
        address={(1,'begin'):0x40f070,(2,'begin'):0x40e780,(3,'begin'):0x40f930,(1,'tick'):0x40f240,(2,'tick'):0x40e9d0,(3,'tick'):0x40fb00}[character,mode];result=o.call(address,ecx=bomb)
        if mode=='begin'and character!=3:
            screen=bomb+0x80000;assert o.unpack(screen+0xc,'I')[0]==8 and o.unpack(screen+0x18,'4i')==(0,8,300,30)
            events.extend((9,8,0,8,300,30,0))
        row=[-1 if result==0xffffffff else result,*o.unpack(bomb+0x14,'4f'),o.unpack(bomb+0x2c,'f')[0],o.unpack(bomb+0x5c,'I')[0],o.unpack(bomb+0x64,'I')[0],*o.unpack(spell+0x78,'Ii'),o.unpack(manager+0x40,'i')[0],*o.unpack(0x4a6d88,'H2xI'),*o.unpack(player+0x16638,'iifII')]
        for id,vm in animation.items():row.extend((*o.unpack(vm+0x530,'I'),*o.unpack(vm+0x38,'3f'),*o.unpack(vm+0x5e0,'3f'))if id!=1 or current['alive']else[0]*7)
        row.extend((o.unpack(player+0x1664c,'I')[0],o.unpack(player+0x16688,'f')[0]));last=o.unpack(player+0xd110,'i')[0];row.append(last)
        for i in range(1,last+1):row.extend(o.unpack(player+0xd114+i*0x94,'37I'))
        row.extend(events);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-bomb-main-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,cases[n],len(got),len(want),got,want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,cases[n],field,x,y)
    paths=['mod/GAME/original/16/bomb_main.lua','mod/GAME/original/16/anm_world.lua'];receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,scope='完整40E780/40E9D0/40F070/40F240/40F930/40FB00及40F4C0半径计算，实际safe RNG和4449B0/444B20伤害源分配；ANM创建/查找/中断、Effect工厂、消弹副作用、声音及屏幕效果注册/分配为记录边界。魔理沙的光炮子树为空，未覆盖光炮矩形消弹。不含Reimu、完整ANM、GPU或整游戏。',code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-bomb-main.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16文/琪露诺/魔理沙Bomb原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
