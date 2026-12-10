#!/usr/bin/env python3
"""五季节释放全部等级的原EXE启动/逐帧/冷却及真实伤害源对照。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local old=dofile;local ffi=require('ffi');local events,vms,nextid
local function log(...)for _,x in ipairs({...})do events[#events+1]=x end end
dofile=function(path)
 if path=='mod/GAME/original/16/anm_manager.lua'then return{
  get=function(_,id)return vms[id]end,
  create=function(m,a,script,pos)nextid=nextid+1;log(1,script,unpack(pos));return vms[nextid]end}
 elseif path=='mod/GAME/original/16/bullets.lua'then return{clear=function(m,pos,radius,mode)log(2,pos[1],pos[2],pos[3],radius,mode)end}
 elseif path=='mod/GAME/original/16/laser_manager.lua'then return{cancel_radius=function(m,pos,radius,mode,skip)log(3,pos.x,pos.y,pos.z,radius,mode,skip)end}
 else return old(path)end
end
local S=old('mod/GAME/original/16/bomb_sub.lua');dofile=old
local Core=old('mod/GAME/original/16/bomb.lua');local T=old('mod/GAME/original/16/timer.lua');local D=old('mod/GAME/original/16/player_damage.lua')
for _,c in ipairs(old(arg[1]))do
 events={};vms={};nextid=0
 for n=1,2 do vms[n]={manager_id=n,entity_pos={12.25,128.125,.5},pos={1.25,-2.5,.125},pos_2={3.75,4.5,.25},flags_hi=0,scale={c.radius,c.radius},vars={[10003]=7,[10004]=.125,[10005]=.25}}end
 if not c.alive then vms[1]=nil end
 local p={animations={},season_archive='sub',pos={x=12.25,y=389.125,z=.5},areas=D.new({}),iframes=T.new(),multiplier=1,damage_multiplier=1};T.set(p.iframes,7)
 local w={player=p,subseason=c.season,season_power=c.power,manager={bomb_count=5},bullets={},lasers={}};Core.init_season(w)
 local b=S.new(w,{centered_sound=function(id)log(4,id)end,scale=function()return 1 end});b.pos={17.5,128.25,.125};b.angle=.25;b.timer=c.timer;b.season_level=4;b.release_bonus_level=3;b.release_bonus_shown=19.75;T.set(b.release_bonus_timer,99);b.anm_id,b.anm_id_secondary=1,2
 local result=c.mode=='begin'and S.begin(b)or S.tick(b)
 local out={result,b.pos[1],b.pos[2],b.pos[3],b.angle,b.anm_id,b.anm_id_secondary,b.release_bonus_level,b.release_bonus_shown,p.multiplier,p.damage_multiplier,w.manager.bomb_count}
 for _,t in ipairs({b.timer,b.release_bonus_timer,p.iframes})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 for n=1,2 do local v=vms[n];if v then for _,x in ipairs(v.entity_pos)do out[#out+1]=x end;for _,k in ipairs({10003,10004,10005})do out[#out+1]=v.vars[k]end else for _=1,6 do out[#out+1]=0 end end end
 out[#out+1]=p.areas.last
 for n=1,p.areas.last do local a=ffi.cast('const uint32_t*',p.areas.records+n);for j=0,36 do out[#out+1]=tonumber(a[j])end end
 for _,x in ipairs(events)do out[#out+1]=x end;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    bomb=o.scratch;player=bomb+0x10000;manager=bomb+0x40000;vm={1:bomb+0x50000,2:bomb+0x51000};lasers=bomb+0x60000;laser=lasers+0x1000;vt=laser+0x1000;laser_cancel=vt+0x100;events=[];current={};nextid=0
    for at,value in((0x4a6ef8,player),(0x4a6dc0,manager),(0x4a6ee0,lasers)):o.pack(at,'I',value)
    o.pack(lasers+0x14,'I',laser);o.pack(laser,'I',vt);o.pack(laser+8,'I',0);o.pack(vt+0x24,'I',laser_cancel)
    def boundary(uc,address,size,user):
        nonlocal nextid
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0;result=0
        if address==0x40e5c0:
            out,script,pos=o.unpack(sp+4,'3I');nextid+=1;events.extend((1,script,*o.unpack(pos,'3f')));o.pack(out,'I',nextid);result=out;pop=24
        elif address==0x46efa0:
            id=o.unpack(sp+4,'I')[0];result=vm.get(id,0)if id!=1 or current['alive']else 0;pop=4
        elif address==0x416d20:
            pos,mode=o.unpack(sp+4,'2I');radius=struct.unpack('<f',struct.pack('<I',uc.reg_read(UC_X86_REG_XMM2)&0xffffffff))[0];events.extend((2,*o.unpack(pos,'3f'),radius,mode));pop=8
        elif address==laser_cancel:
            pos=o.unpack(sp+4,'I')[0];events.extend((3,*o.unpack(pos,'3f'),*o.unpack(sp+8,'fii')));pop=16
        else:assert address==0x45e150;events.extend((4,o.unpack(sp+4,'i')[0]));pop=8
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x40e5c0,0x46efa0,0x416d20,laser_cancel,0x45e150):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    begins=(0x411460,0x40f590,0x40ec70,0x410150,0x40e0f0);ticks=(0x4116a0,0x40f7d0,0x40eeb0,0x4103e0,0x40e330);cancels=(0x411790,0x40f860,0x40efa0,0x410480,0x40e3c0);thresholds=(0,100,230,390,590,840,1140);cases=[];expected=[]
    for season,mode,level,variant in itertools.product(range(5),('begin','tick'),range(7),range(4)):
        time=(0,15,16,99)[variant];current=dict(season=season,mode=mode,power=thresholds[level],alive=mode=='begin'or variant!=3,radius=(0,30.25,176.5,300)[variant],timer=dict(previous=time-1,current=time,fraction=time+.25,speed_index=0,control=1));cases.append(current)
        o.write(bomb,bytes(0x200));o.pack(vt+0x200,'5I',0,0,0,0,cancels[season]);o.pack(bomb,'I',vt+0x200);o.pack(bomb+0x14,'3f',17.5,128.25,.125);o.pack(bomb+0x2c,'f',.25);o.pack(bomb+0x5c,'3I',1,0,2);o.pack(bomb+0xd8,'i',4);o.pack(bomb+0xe0,'f',19.75);o.pack(bomb+0xe4,'iifII',98,99,99,0,1);o.pack(bomb+0xf8,'i',3);t=current['timer'];o.pack(bomb+0x34,'iifII',t['previous'],t['current'],t['fraction'],0,1)
        o.write(player,bytes(0x2c900));o.pack(player+0x610,'3f',12.25,389.125,.5);o.pack(player+0x16638,'iifII',6,7,7,0,1);o.pack(player+0x16688,'f',1);o.pack(player+0x2c7cc,'f',1);o.pack(manager+0x40,'i',5);o.pack(0x4a5808,'i',current['power']);o.pack(0x4a5838,'8i',*thresholds,1140);o.pack(0x4a5788,'f',1);nextid=0;events.clear()
        for ptr in vm.values():o.write(ptr,bytes(0x600));o.pack(ptr+0x2c,'3f',1.25,-2.5,.125);o.pack(ptr+0x4ac,'i2f',7,.125,.25);o.pack(ptr+0x4e0,'3f',3.75,4.5,.25);o.pack(ptr+0x50,'2f',current['radius'],current['radius']);o.pack(ptr+0x5e0,'3f',12.25,128.125,.5)
        result=o.call(begins[season]if mode=='begin'else ticks[season],ecx=bomb)
        row=[-1 if result==0xffffffff else result,*o.unpack(bomb+0x14,'3f'),o.unpack(bomb+0x2c,'f')[0],o.unpack(bomb+0x5c,'I')[0],o.unpack(bomb+0x64,'I')[0],o.unpack(bomb+0xf8,'i')[0],o.unpack(bomb+0xe0,'f')[0],o.unpack(player+0x16688,'f')[0],o.unpack(player+0x2c7cc,'f')[0],o.unpack(manager+0x40,'i')[0]]
        for ptr in(bomb+0x34,bomb+0xe4,player+0x16638):row.extend(o.unpack(ptr,'iifII'))
        for id,ptr in vm.items():row.extend((*o.unpack(ptr+0x5e0,'3f'),*o.unpack(ptr+0x4ac,'i2f'))if id!=1 or current['alive']else[0]*6)
        last=o.unpack(player+0xd110,'i')[0];row.append(last)
        for n in range(1,last+1):row.extend(o.unpack(player+0xd114+n*0x94,'37I'))
        row.extend(events);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-bomb-sub-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,cases[n],len(got),len(want))
        for k,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-7),(n,cases[n],k,x,y)
    paths=['mod/GAME/original/16/bomb_sub.lua','mod/GAME/original/16/anm_world.lua'];receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,scope='五季节完整begin/on_tick/cancel，0至6等级，实际世界坐标和伤害源创建/冷却；ANM创建/查找、声音及消弹副作用为明确记录边界。不含ANM逐帧/实际物品/GPU或整游戏。',code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-bomb-sub.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16五季节释放原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
