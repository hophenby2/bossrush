#!/usr/bin/env python3
"""执行完整41C330；外部伤害/碰撞/显示和ECL生命周期为显式边界。"""
import argparse, hashlib, itertools, json, math, random, struct, subprocess, tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle, REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW, UC_X86_REG_MXCSR, UC_X86_REG_XMM2, UC_X86_REG_XMM3

ROOT = Path(__file__).resolve().parents[2]
LUA = r'''
local M=dofile('mod/GAME/original/16/enemy_logic.lua')
local L=dofile('mod/GAME/original/16/enemy_life.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local bit=require('bit')
for _,c in ipairs(dofile(arg[1]))do
 local events={};local function e(...)for _,x in ipairs({...})do events[#events+1]=x end end
 local p=P.new();p.pos.x,p.pos.y,p.pos.z=32,128,.25
 local a={life=L.new(c.life),flags_low=bit.tobit(c.flags),time_in_ecl={previous=c.frame-1,current=c.frame,fraction=c.frame,speed_index=0,control=1},
  final_pos=p,rotation=.25,hurtbox_size={c.hurt,24},hitbox_size={16,24},last_damage_pos={-1,-2,-3},pending_damage=c.pending,
  set_invuln={current=c.invuln},no_hitbox_dur={current=c.contact_delay},damaged_timer={previous=4,current=5,fraction=5,speed_index=0,control=1},
  drop_season={damage_per_season_drop=c.per_drop,damage_accounted_for_season_drops=0},bomb_damage_multiplier=c.bomb_multiplier,
  bombshield_on_anm_main=7,bombshield_off_anm_main=9,anm_set_main=5,hit_flash_timer=c.flash,hit_sound=c.sound,
  chapter_count=3,own_chapter=3,interrupts={},stored=c.stored,func_from_ecl_flag_ext_dmg=c.extension}
 a.life.is_spell=c.life_flags;a.life.current_scaled_by_seven=c.life*7
 for i=0,7 do a.interrupts[i]={life=-1,time=-1}end
 if c.limit>=0 then a.interrupts[0]={life=c.limit,time=c.timeout,sub_for_set_next=1,sub_for_set_timeout=2}end
 local w={player={state=c.state,damage_multiplier=c.multiplier},gui={msg=c.dialog and{}or nil,boss_timer_seconds=-7,boss_timer_hundredths=-9},
  main_bomb={in_use=c.bomb},subseason_bomb={in_use=c.sub_bomb},spell={flags=c.spell,bonus=123456,time={current=120}},
  manager={damage_this_frame={[0]=17,[1]=-7},can_still_capture_spell=1},chapter=3,enemies_destroyed_in_chapter=17}
 local vm=c.vm and{rotation={0,0,c.angle},flags_lo=0x60000,color_2={11,22,33,44}}or nil
 local rng=R.new(0x1234,0)
 local h={safe_random=rng,scale=function()return c.scale end,
  sample_damage=function(_,no_score)
   local rect=bit.band(a.flags_low,0x1000)~=0;local r=rect and 0 or a.hurtbox_size[1]*.5
   e(1,no_score and 1 or 0,rect and 1 or 0,32,128,.25,rect and a.hurtbox_size[1]or 0,rect and 24 or 0,rect and .25 or 0,r,17)
   a.last_damage_pos={30,120,0};return c.damage,c.hit
  end,
  die=function()e(2);return c.die end,
  replace_main=function(_,id)e(3,id)end,
  sound=function(id,x)e(4,id,x)end,
  season_item=function(_,angle,speed)e(5,16,32,128,.25,angle,speed)end,
  transition=function(_,sub,reason)e(6,reason=='timeout'and 2 or 1);return c.run_result end,
  contact_circle=function(p,r,g)e(7,p.x,p.y,p.z,r,g);return c.contact end,
  contact_rect=function(p,angle,w,h,g)e(8,p.x,p.y,p.z,angle,w,h,g);return c.contact end,
  graze=function()e(9)end,
  extra_damage=function(_,damage)
   if a.stored>0 then local result=bit.tobit(a.stored+damage);a.stored=0;return result end;return damage
  end,
  main_vm=function()return vm end}
 local result=M.step(a,w,h)
 local l=a.life;local out={result,l.current,l.maximum,l.remaining_for_cur_attack,l.current_scaled_by_seven,l.starting_value_for_next_attack,
  l.total_damage_including_ignored,l.is_spell,a.flags_low,a.pending_damage,a.anm_set_main,a.hit_flash_timer,a.stored,
  a.drop_season.damage_accounted_for_season_drops,a.chapter_count,w.enemies_destroyed_in_chapter,
  w.manager.damage_this_frame[0],w.manager.damage_this_frame[1],w.manager.can_still_capture_spell,w.spell.flags,w.spell.bonus,
  w.gui.boss_timer_seconds,w.gui.boss_timer_hundredths,rng.seed,rng.calls,a.interrupts[0].life}
 for _,t in ipairs({a.time_in_ecl,a.damaged_timer})do for _,key in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[key]end end
 for _,x in ipairs(a.last_damage_pos)do out[#out+1]=x end
 if vm then out[#out+1]=vm.flags_lo;for _,x in ipairs(vm.color_2)do out[#out+1]=x end end
 out[#out+1]=#events;for _,x in ipairs(events)do out[#out+1]=x end
 for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs', required=True, type=Path)
    args = ap.parse_args()
    meta = json.loads((args.inputs/'sources.json').read_text())['games']['16']
    identity = meta['inputs']['exe']
    o = PE32Oracle(identity['path'], identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW, 0x37f)
    o.uc.reg_write(UC_X86_REG_MXCSR, 0x1f80)
    full = o.scratch
    a = full+0x120c
    player, gui, manager, spell, bomb, sub_bomb, vm, context = (full+i*0x10000 for i in (2,5,6,7,8,9,10,11))
    for address, value in ((0x4a6ef8,player),(0x4a6dcc,gui),(0x4a6dc0,manager),(0x4a6db0,spell),(0x4a6da8,bomb),(0x4a6da4,sub_bomb),(0x4c0f48,full+0xc0000)):
        o.pack(address,'I',value)
    o.pack(0x4c10b6,'B',0)
    cases=[]

    def case(**values):
        c=dict(life=1000,damage=8,hit=0,flags=0,bomb=0,sub_bomb=0,state=1,multiplier=1.0,
               pending=0,invuln=0,contact_delay=0,bomb_multiplier=1.0,spell=0,life_flags=0,dialog=False,
               vm=True,flash=0,sound=-1,hurt=16,angle=.7,contact=2,frame=120,scale=1.0,
               per_drop=0,stored=0,extension=False,limit=-1,timeout=600,die=1,run_result=0)
        c.update(values)
        cases.append(c)

    for damage,hit,flags,state,bomb_multiplier in itertools.product((0,1,8,80,1500,-5),(0,1),(0,1,2,0x10,0x20,0x80,0x800,0x1000,0x2000), (0,1,2), (0,.25,1.0)):
        case(damage=damage,hit=hit,flags=flags,state=state,bomb_multiplier=bomb_multiplier,bomb=1)
    rng=random.Random(1641330)
    for n in range(1600):
        case(life=rng.choice((1,80,1000)),damage=rng.choice((0,1,7,29,30,120,1500,-5)),hit=rng.randrange(2),
             flags=rng.choice((0,0x80000000,0x40800000,0x10000000,0x30000001,0x20000001,0x200,0x1200,0x210000,0x4000000,0x1000)),
             bomb=rng.randrange(3),sub_bomb=rng.randrange(3),state=rng.randrange(4),multiplier=rng.choice((0,.5,1,1.25)),
             pending=rng.choice((-5,0,7,31)),invuln=rng.randrange(2),contact_delay=rng.randrange(2),bomb_multiplier=rng.choice((-1,0,.25,1,2)),
             spell=rng.choice((0,1,3,9,0x21,0x23)),life_flags=rng.randrange(4),dialog=bool(rng.randrange(2)),
             vm=bool(rng.randrange(2)),flash=rng.choice((0,1,4)),sound=rng.choice((-1,34,36)),hurt=rng.choice((0,16)),
             angle=rng.choice((-3,-.75,0,1.5)),contact=rng.randrange(3),frame=rng.choice((0,1,5,6,120,121)),
             scale=rng.choice((.5,1,1.5)),per_drop=rng.choice((0,500)),stored=rng.choice((0,5,31)),extension=bool(rng.randrange(2)),
             limit=rng.choice((-1,0,100)),timeout=rng.choice((1,120,600)),die=rng.randrange(2),run_result=rng.randrange(2))
    events=[]
    current={}
    reason=[0]

    def xmm(register):
        return struct.unpack('<f',struct.pack('<I',o.uc.reg_read(register)&0xffffffff))[0]

    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp'])
        ret=o.unpack(sp,'I')[0]
        result=0
        count=0
        if address==0x445a30:
            pos,sz,radius,hit,hit_pos,no_score,enemy_id=o.unpack(sp+4,'IIf4I')
            rect=bool(sz)
            events.extend((1,no_score,int(rect),*o.unpack(pos,'3f'),*(o.unpack(sz,'2f')if sz else(0,0)),xmm(UC_X86_REG_XMM3),radius,enemy_id))
            o.pack(hit,'i',current['hit'])
            o.pack(hit_pos,'3f',30,120,0)
            result=current['damage']&0xffffffff
            count=7
        elif address==0x41d520:
            events.append(2)
            result=current['die']
        elif address==0x46f440:
            events.extend((3,o.unpack(sp+4,'i')[0]));count=1
        elif address==0x45e1f0:
            events.extend((4,o.unpack(sp+4,'i')[0],xmm(UC_X86_REG_XMM2)));count=1
        elif address==0x430960:
            kind,pos,_,angle,speed,_,_=o.unpack(sp+4,'3I2f2I')
            events.extend((5,kind,*o.unpack(pos,'3f'),angle,speed));count=7
        elif address==0x4439e0:
            pos,g=o.unpack(sp+4,'2I');events.extend((7,*o.unpack(pos,'3f'),xmm(UC_X86_REG_XMM2),g));result=current['contact'];count=2
        elif address==0x443af0:
            pos,height,g=o.unpack(sp+4,'IfI');events.extend((8,*o.unpack(pos,'3f'),xmm(UC_X86_REG_XMM2),xmm(UC_X86_REG_XMM3),height,g));result=current['contact'];count=3
        elif address==0x444cf0:
            events.append(9);count=1
        elif address==0x46efa0:
            result=vm if current['vm']else 0;count=1
        elif address==0x41a4f0:
            reason[0]=2 if ret==0x41c4e8 else 1
        elif address in(0x41a5a0,0x474740,0x474890):
            count=1 if address in(0x474740,0x474890)else 0
        elif address==0x473bc0:
            events.extend((6,reason[0]));result=current['run_result']
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result)
        uc.reg_write(REGISTERS['esp'],sp+4+count*4)
        uc.reg_write(REGISTERS['eip'],ret)

    for at in(0x445a30,0x41d520,0x46f440,0x45e1f0,0x430960,0x4439e0,0x443af0,0x444cf0,0x46efa0,0x41a4f0,0x41a5a0,0x474740,0x474890,0x473bc0):
        o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    # reset_run_context的外部边界保持有效上下文，原始函数仍自行写入sub/time/offset。
    o.pack(full+0xc,'I',context)
    expected=[]
    for c in cases:
        current=c;events.clear();reason[0]=0
        o.write(a,bytes(0x4530));o.write(vm,bytes(0x5fc));o.pack(a+0x44b8,'I',full);o.pack(full+0x5740,'i',17)
        o.pack(a+0x44,'3f',32,128,.25);o.pack(a+0x110,'5f',c['hurt'],24,16,24,.25)
        o.pack(a+0x124,'I',1);o.pack(a+0x270,'i',5);o.pack(a+0x280,'3f',-1,-2,-3);o.pack(a+0x298,'i',c['stored'])
        o.pack(a+0x2bc,'iifII',c['frame']-1,c['frame'],c['frame'],0,1)
        o.pack(a+0x3f74,'7i',c['life'],c['life'],c['life'],c['life']*7,0,0,c['life_flags'])
        o.pack(a+0x3fe0,'i',c['pending']);o.pack(a+0x3ff0,'i',c['flash']);o.pack(a+0x3ff8,'i',c['sound'])
        o.pack(a+0x3ffc,'iifII',c['invuln']-1,c['invuln'],c['invuln'],0,1)
        o.pack(a+0x4010,'iifII',c['contact_delay']-1,c['contact_delay'],c['contact_delay'],0,1)
        o.pack(a+0x4024,'iifII',4,5,5,0,1);o.pack(a+0x4038,'f',c['bomb_multiplier']);o.pack(a+0x4058,'2i',c['per_drop'],0)
        o.pack(a+0x4060,'I',c['flags']);o.pack(a+0x4068,'2i',7,9)
        for i in range(8):o.pack(a+0x4078+i*0x88,'2i',-1,-1)
        if c['limit']>=0:o.pack(a+0x4078,'2i',c['limit'],c['timeout'])
        o.pack(a+0x4520,'I',0x4253f0 if c['extension']else 0);o.pack(a+0x4528,'2i',3,3)
        o.pack(player+0x2c7cc,'f',c['multiplier']);o.pack(player+0x165a8,'i',c['state'])
        o.pack(gui+0x1c8,'I',int(c['dialog']));o.pack(gui+0x1d0,'2i',-7,-9)
        o.pack(manager+0xac,'2i',17,-7);o.pack(manager+0x44,'i',1);o.pack(spell+0x78,'Ii',c['spell'],123456);o.pack(spell+0x24,'i',120)
        o.pack(bomb+0x30,'i',c['bomb']);o.pack(sub_bomb+0x30,'i',c['sub_bomb'])
        o.pack(vm+0x40,'f',c['angle']);o.pack(vm+0x530,'I',0x60000);o.pack(vm+0x524,'4B',33,22,11,44)
        o.pack(0x4a5798,'i',3);o.pack(0x4a5884,'i',17);o.pack(0x4a5788,'f',c['scale']);o.pack(0x4a6d88,'HHI',0x1234,0,0)
        result=o.call(0x41c330,ecx=a)
        if result>=0x80000000:result-=0x100000000
        out=[result,*o.unpack(a+0x3f74,'7i'),o.unpack(a+0x4060,'i')[0],o.unpack(a+0x3fe0,'i')[0],o.unpack(a+0x270,'i')[0],
             o.unpack(a+0x3ff0,'i')[0],o.unpack(a+0x298,'i')[0],o.unpack(a+0x405c,'i')[0],o.unpack(a+0x452c,'i')[0],o.unpack(0x4a5884,'i')[0],
             *o.unpack(manager+0xac,'2i'),o.unpack(manager+0x44,'i')[0],*o.unpack(spell+0x78,'Ii'),*o.unpack(gui+0x1d0,'2i'),
             o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],o.unpack(a+0x4078,'i')[0],
             *o.unpack(a+0x2bc,'iifII'),*o.unpack(a+0x4024,'iifII'),*o.unpack(a+0x280,'3f')]
        if c['vm']:
            b,g,r,alpha=o.unpack(vm+0x524,'4B');out.extend((o.unpack(vm+0x530,'I')[0],r,g,b,alpha))
        out.append(len(events));out.extend(events);expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-enemy-logic-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,cases[n],got,want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y))
            assert math.isclose(x,y,abs_tol=2e-5,rel_tol=1e-6),(n,field,cases[n],got,want)
    files=('enemy_logic.lua','enemy_life.lua','timer.lua','random.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
                 scope='完整41C330及原始生命/阈值/随机/定时器；伤害采样、接触分类、死亡、托管VM查询/替换、声音/掉落及ECL生命周期为显式外部边界。覆盖弹盾、即死、伤害乘数/统计/无敌/早雷/季节掉落、超时与生命转段顺序、体术/擦弹和主VM颜色闪烁；不含真实自机命中或整游戏。',
                 code_sha256={name:hashlib.sha256((ROOT/'mod/GAME/original/16'/name).read_bytes()).hexdigest() for name in files})
    (ROOT/'tools/official-six/verification-th16-enemy-logic.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机伤害/转段主链原EXE对照通过',len(cases),'组，最大差值',maximum)

if __name__=='__main__':main()
