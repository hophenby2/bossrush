#!/usr/bin/env python3
"""原始41DCB0状态指令及真实参数/写指针对照；不替换原作函数。"""
import argparse, hashlib, itertools, json, math, struct, subprocess, tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from lua_data import lua

ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/enemy_commands.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
local bit=require('bit')
local function hex(s)return(s:gsub('.',function(c)return string.format('%02x',c:byte())end))end
for _,c in ipairs(dofile(arg[1]))do
 local a=C.new();a.flags_low=bit.tobit(c.flags);a.chapter_count=c.count;a.own_chapter=c.own;a.life.total_damage_including_ignored=123
 a.anm_set_main=27;a.is_func_set_2=0
 for i=0,16 do a.drops.extra_counts[i]=i+1 end
 local w={chapter=3,enemies_spawned_in_chapter=17,enemies_destroyed_in_chapter=19,difficulty=c.difficulty,rank=c.rank,
  gui={boss_star_count=2},spell={flags=0x23},manager={life_bar_hidden=1,enemy_limit=100},spell_practice=c.practice,stage_num=c.stage}
 local v=V.new({game=16,programs={main={}}},'main',{});v.frame=0;v.time=120;v.memory[0][c.kind]=c.initial
 local h={visibility=function()end}
 assert(C.command(a,v,c.row,w,h)==true)
 local l,s,d=a.life,a.drop_season,a.drops
 local out={a.hurtbox_size[1],a.hurtbox_size[2],a.hitbox_size[1],a.hitbox_size[2],a.rotation,
  l.current,l.maximum,l.remaining_for_cur_attack,l.current_scaled_by_seven,l.starting_value_for_next_attack,l.total_damage_including_ignored,l.is_spell,
  a.flags_low,a.hit_sound,a.anm_layers,a.kill_group,a.et_protect_range,a.bomb_damage_multiplier,a.bombshield_on_anm_main,a.bombshield_off_anm_main,
  a.chapter_count,a.own_chapter,w.enemies_spawned_in_chapter,w.enemies_destroyed_in_chapter,w.gui.boss_star_count,w.spell.flags,
  w.manager.life_bar_hidden,w.manager.enemy_limit,d.main_type,d.area[1],d.area[2],s.max_time,s.min_count,s.damage_per_season_drop,s.damage_accounted_for_season_drops,
  a.func_from_ecl_func_set or 0,a.is_func_set_2 or 0,a.func_from_ecl_flag_ext_dmg or 0,a.hit_check_callback or 0,v.time,tonumber(v.memory[0][c.kind])}
 for _,t in ipairs({a.time_in_ecl,a.set_invuln,a.no_hitbox_dur,s.bonus_timer})do for _,key in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[key]end end
 for i=0,16 do out[#out+1]=d.extra_counts[i]end
 local strings={hex(a.set_death)}
 for i=0,7 do local slot=a.interrupts[i];out[#out+1]=slot.life;out[#out+1]=slot.time;strings[#strings+1]=hex(slot.sub_for_set_next);strings[#strings+1]=hex(slot.sub_for_set_timeout)end
 for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' ')..'|'..table.concat(strings,','))
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    o.full=o.scratch;o.data=o.full+0x120c
    o.pack(o.full+0xc,'I',o.context);o.pack(o.full+0x11f8,'I',o.scratch+0x30000)
    o.pack(o.context+0x1018,'I',o.full)
    gui=o.scratch+0xa0000;manager=o.scratch+0x80000;spell=o.scratch+0xb0000
    for address,value in((0x4a6dcc,gui),(0x4a6dc0,manager),(0x4a6db0,spell)):o.pack(address,'I',value)
    cases=[]
    def add(op,spec,values,k,kind='i',variable=False):
        arguments=[]
        for n,(t,value)in enumerate(zip(spec,values)):
            arguments.append(dict(type=t,**({'var':0}if variable and n==0 else{'value':value})))
        cases.append(dict(row=dict(op=op,args=arguments),flags=(0,0x800000,0x30000001,0x80000000)[k%4],
                          count=(0,1,3,-2)[k%4],own=(3,4)[k%2],rank=(-1024,-601,-600,-401,-400,-201,-200,-1,0,199,200,511,512,599,600,1024)[k%16],
                          difficulty=k%5,practice=bool(k%2),stage=(1,7)[k%2],kind=kind,initial=3.25 if kind=='f'else 17))
    for op,k in itertools.product((500,501,502,503,506,507,508,510,511,513,514,515,521,526,540,541,542,544,546,548,549,550,552,553,556,558,559,563,564,565,567,568,569,570,572,631,632,633,634,639,1000,1001),range(24)):
        if op in(500,501,508):spec,values='ff',(24.5,36.25)
        elif op in(506,513,542,570):spec,values='',()
        elif op==507:spec,values='ii',(k%17+1,-3 if k%2 else 31)
        elif op==514:spec,values='iiis',(k%8,(-1,0,100)[k%3],600,'NextAttack')
        elif op==521:spec,values='is',(k%8,'TimeAttack')
        elif op==556:spec,values='s',('Dead',)
        elif op==546:spec,values='ii',(k%5-1,25)
        elif op==548:spec,values='iiii',(11,23,37,49)
        elif op in(526,564,565):spec,values='f',((.125,-.5,1,2)[k%4],)
        elif op==1000:spec,values='iii',(k*8,29,3)
        elif op in(632,633,639):spec,values='i',(k%3,)
        elif op==634:spec,values='i',(0,)
        else:spec,values='i',((0,1,-1,2,3,0x20)[k%6],)
        add(op,spec,values,k)
    for op,k in itertools.product(range(529,537),range(80)):
        kind='f'if op in(529,530,531,536)else'i'
        spec=kind*6 if op in(530,533)else kind*5 if op in(535,536)else kind*4 if op in(529,532)else kind*3
        values=[0]+[n*1.25 if kind=='f'else n*11 for n in range(1,len(spec))]
        add(op,spec,values,k,kind=kind,variable=True)
    expected=[]
    for c in cases:
        a=o.data;o.write(a,bytes(0x4530));o.pack(a+0x44b8,'I',o.full)
        o.pack(a+0x110,'5f',24,24,24,24,0);o.pack(a+0x4060,'I',c['flags']);o.pack(a+0x4528,'2i',c['own'],c['count'])
        o.pack(a+0x3f88,'i',123);o.pack(a+0x270,'i',27);o.pack(a+0x3ff8,'i',-1);o.pack(a+0x27c,'i',1);o.pack(a+0x4070,'i',-1)
        for offset in(0x2bc,0x2d0,0x3ffc,0x4010):o.pack(a+offset,'iifII',-1,0,0,0,1)
        o.pack(a+0x4038,'f',1);o.pack(a+0x3fd8,'2f',32,32)
        for i in range(17):o.pack(a+0x3f94+i*4,'i',i+1)
        for i in range(8):o.pack(a+0x4078+i*0x88,'2i',-1,-1)
        o.pack(0x4a5798,'i',3);o.pack(0x4a5880,'i',17);o.pack(0x4a5884,'i',19)
        o.pack(0x4a57b4,'i',c['difficulty']);o.pack(0x4a57bc,'i',c['rank']);o.pack(0x4a5790,'i',c['stage']);o.pack(0x4a5bec,'I',0x20 if c['practice']else 0)
        o.pack(gui+0x188,'i',2);o.pack(spell+0x78,'I',0x23);o.pack(manager+0x88,'i',1);o.pack(manager+0x8c,'i',100)
        o.pack(o.context,'f',120);o.pack(o.context+0x1010,'i',0);o.pack(o.context+0xc,c['kind'],c['initial'])
        row=c['row'];payload=bytearray();mask=0
        for n,arg in enumerate(row['args']):
            if arg['type']=='s':
                raw=arg['value'].encode()+b'\0';raw+=bytes(-len(raw)%4);payload.extend(struct.pack('<I',len(raw))+raw)
            else:
                if 'var'in arg:mask|=1<<n
                payload.extend(struct.pack('<'+arg['type'],arg.get('value',arg.get('var'))))
        o.write(o.code,bytes(256));o.pack(o.code,'iHHHBBI',0,row['op'],16+len(payload),mask,31,len(row['args']),0);o.write(o.code+16,payload)
        result=o.call(0x41dcb0,ecx=a);assert result==0,(row,result)
        out=[*o.unpack(a+0x110,'5f'),*o.unpack(a+0x3f74,'7i'),o.unpack(a+0x4060,'i')[0],o.unpack(a+0x3ff8,'i')[0],
             o.unpack(a+0x27c,'i')[0],o.unpack(a+0x278,'i')[0],o.unpack(a+0x4074,'f')[0],o.unpack(a+0x4038,'f')[0],*o.unpack(a+0x4068,'2i'),
             o.unpack(a+0x452c,'i')[0],o.unpack(a+0x4528,'i')[0],o.unpack(0x4a5880,'i')[0],o.unpack(0x4a5884,'i')[0],
             o.unpack(gui+0x188,'i')[0],o.unpack(spell+0x78,'I')[0],o.unpack(manager+0x88,'i')[0]&1,o.unpack(manager+0x8c,'i')[0],
             o.unpack(a+0x3f90,'i')[0],*o.unpack(a+0x3fd8,'2f'),*o.unpack(a+0x4050,'4i')]
        for offset,table in((0x4518,0x4917b8),(0x4520,0x490eb4)):
            ptr=o.unpack(a+offset,'I')[0]
            if offset==0x4520:out.append(o.unpack(a+0x451c,'i')[0])
            out.append(list(o.unpack(table,'3I')).index(ptr))
        out.append(o.unpack(a+0x4524,'I')[0]);out.extend((o.unpack(o.context,'f')[0],o.unpack(o.context+0xc,c['kind'])[0]))
        for offset in(0x2bc,0x3ffc,0x4010,0x403c):out.extend(o.unpack(a+offset,'iifII'))
        out.extend(o.unpack(a+0x3f94,'17i'));strings=[o.read(a+0x44d8,64).split(b'\0')[0].hex()]
        for i in range(8):
            address=a+0x4078+i*0x88;out.extend(o.unpack(address,'2i'));strings.extend(o.read(address+j,64).split(b'\0')[0].hex()for j in(8,0x48))
        expected.append((out,','.join(strings)))
    with tempfile.TemporaryDirectory(prefix='th16-enemy-command-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,(want,strings))in enumerate(zip(actual,expected)):
        numeric,got_strings=line.split('|');got=list(map(float,numeric.split()))
        assert got_strings==strings,(n,cases[n],got_strings,strings)
        assert len(got)==len(want),(n,len(got),len(want),got,want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(n,field,cases[n],got,want)
    path=ROOT/'mod/GAME/original/16/enemy_commands.lua'
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],commands=len(cases),opcodes=sorted({c['row']['op']for c in cases}),
                 max_absolute_error=maximum,runtime_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                 scope='原始41DCB0及真实参数读取/写指针，无原作函数桩；生命、标志、碰撞尺寸、掉落、季节、计时器、八槽/练习中断、回调表、rank/diff及章节计数；ANM ID均0，不含声音/画面/ECL生命周期等外部指令或整游戏。')
    (ROOT/'tools/official-six/verification-th16-enemy-commands.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机状态指令原EXE对照通过',len(receipt['opcodes']),'种、',len(cases),'条，最大差值',maximum)

if __name__=='__main__':main()
