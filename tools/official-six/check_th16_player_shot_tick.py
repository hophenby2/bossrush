#!/usr/bin/env python3
"""完整4456D0的子弹推进、追踪、加速、出屏和伤害源跟随差分检查。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from check_th16_player_shot_create import load_sht
from export_modern_players import parse
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local real=dofile;local ffi=require('ffi');local bit=require('bit');local fake={};local alive=true;local vm
fake.get=function(_,id)return alive and id~=0 and vm or nil end
fake.delete_tree=function()alive=false end
dofile=function(path)if path=='mod/GAME/original/16/anm_manager.lua'then return fake end;return real(path)end
local C=real('mod/GAME/original/16/player_shots.lua');dofile=real
local M=dofile('mod/GAME/original/16/player_motion.lua');local D=dofile('mod/GAME/original/16/player_damage.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local p=M.new(c.character,c.season,400,6,{},true);p.animations={};alive=not c.missing
 vm={manager_id=1,flags_hi=128,flags_lo=3,rotation={0,0,.25},entity_pos={1,2,3}}
 local enemy={id=17,flags_low=c.enemy_flags,final_pos={pos={x=20,y=180,z=0}}};local manager={first=enemy}
 C.init(p,{enemy_manager=function()return c.manager and manager or nil end,
  corners=function()local x=c.outside and 500 or 100;return{{x,100},{x+5,100},{x,105},{x+5,105}}end})
 local row=(c.season_shot and p.season_data or p.data).groups[c.group+1].shots[c.index+1]
 local b=p.shots[0];b.vm=vm;b.row=row;b.state=c.state;b.flags=c.flags;b.ref=c.ref;b.damage=37;b.width=12;b.height=8;b.area=2;b.target_id=c.target
 T.set(b.age,c.age);b.age.speed_index=c.timer_index;b.age.control=3
 local m=b.motion;m.pos.x,m.pos.y,m.pos.z=-12,300,.25;m.angle,m.speed,m.flags=-1.8,9.125,0
 local a=D.get(p.areas,2);a.flags=1;a.angle,a.width,a.height,a.damage=1,2,3,4;p.shot_count=1
 for tick=1,24 do
  C.update(p,c.scale)
  local out={b.state,b.vm and b.vm.manager_id or 0,b.target_id,b.flags,b.area,p.shot_count}
  for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=b.age[k]end
  local floats=ffi.cast('float*',m);for i=0,15 do out[#out+1]=tonumber(floats[i])end;out[#out+1]=tonumber(m.flags)
  out[#out+1]=tonumber(a.flags);for _,k in ipairs({'x','y','z'})do out[#out+1]=tonumber(a.motion.pos[k])end
  for _,k in ipairs({'angle','width','height','damage'})do out[#out+1]=tonumber(a[k])end
  out[#out+1]=vm.flags_lo;out[#out+1]=vm.rotation[3];for _,v in ipairs(vm.entity_pos)do out[#out+1]=v end
  for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;main=owner+0x40000;season=owner+0x50000;vm=owner+0x60000;manager=vm+0x1000;inf=vm+0x2000;node=vm+0x8000
    b=owner+0x1110;area=owner+0xd114+0x94;live=[True];current={}
    o.pack(0x4a6ef8,'I',owner);o.pack(0x4c0f48,'I',manager)
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;pop=4
        if address==0x46efa0:result=vm if live[0] and o.unpack(sp+4,'I')[0]else 0
        elif address==0x46f1c0:live[0]=False
        else:
            out=o.unpack(sp+4,'I')[0];x=500 if current['outside']else 100
            for i,(x,y)in enumerate(((x,100),(x+5,100),(x,105),(x+5,105))):o.pack(out+i*12,'3f',x,y,0)
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x46efa0,0x46f1c0,0x468c00):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    names=('pl00','pl02','pl03','pl01');seasons=('pl00sub','pl02sub','pl03sub','pl01sub','pl04sub');cases=[];expected=[]
    for seasonal in(False,True):
      for selected,name in enumerate(seasons if seasonal else names):
        data=parse((a.inputs/'th16'/(name+'.sht')).read_bytes(),16);seen=set()
        for group,g in enumerate(data['groups']):
          for index,row in enumerate(g['shots']):
            key=(row['kind'],row['callbacks'][1],row['callbacks'][3])
            if key in seen or row['callbacks'][1]==2:continue
            seen.add(key)
            for variant in range(12):
                cases.append(dict(character=0 if seasonal else selected,season=selected if seasonal else 0,
                    season_shot=seasonal,group=group,index=index,ref=(0x10000 if seasonal else 0)|(group<<8)|index,
                    scale=(.5,.995,1,1.5)[variant%4],state=2 if variant==9 else 1,age=(0,14,15,59,60)[variant%5],
                    flags=0 if variant==8 else 1,manager=variant!=6,enemy_flags=0xc000021 if variant==7 else 0,
                    target=17 if variant==3 else 999 if variant==4 else 0,outside=variant==10,missing=variant==11,timer_index=2 if variant==8 else 0))
    for current in cases:
        o.write(owner,bytes(0x2c900));o.write(vm,bytes(0x9000));o.pack(owner+0x2c788,'2I',main,season)
        load_sht(o,main,(a.inputs/'th16'/(names[current['character']]+'.sht')).read_bytes());load_sht(o,season,(a.inputs/'th16'/(seasons[current['season']]+'.sht')).read_bytes())
        o.pack(0x4a5788,'f',current['scale']);o.pack(0x4a6dc0,'I',manager if current['manager']else 0)
        o.pack(manager+0x180,'I',node);o.pack(node,'3I',inf,0,0);o.pack(inf+0x5740,'I',17);o.pack(inf+0x120c+0x4060,'I',current['enemy_flags']);o.pack(inf+0x120c+0x44,'3f',20,180,0)
        o.pack(b,'3I',current['flags'],0,1);o.pack(b+0xc,'iifII',current['age']-1,current['age'],current['age'],current['timer_index'],3)
        o.pack(b+0x48,'3f',-12,300,.25);o.pack(b+0x60,'2f',9.125,-1.8);o.pack(b+0x8c,'3i',current['state'],current['target'],0);o.pack(b+0x9c,'i2f',37,12,8);o.pack(b+0xac,'Ii',current['ref'],2)
        o.pack(area,'I',1);o.pack(area+0xc,'f',1);o.pack(area+0x14,'2f',2,3);o.pack(area+0x74,'i',4);o.pack(vm+0x530,'2I',3,128);o.pack(vm+0x40,'f',.25);o.pack(vm+0x5e0,'3f',1,2,3);live[0]=not current['missing']
        for tick in range(24):
            o.call(0x4456d0,ecx=owner,budget=200000)
            state,vmid,target=o.unpack(b+0x8c,'i')[0],o.unpack(b+8,'I')[0],o.unpack(b+0x90,'i')[0]
            expected.append([state,vmid,target,o.unpack(b,'I')[0],o.unpack(b+0xb0,'i')[0],int(state!=0),*o.unpack(b+0xc,'iifII'),*o.unpack(b+0x48,'16fI'),o.unpack(area,'I')[0],*o.unpack(area+0x1c,'3f'),*o.unpack(area+0xc,'f'),*o.unpack(area+0x14,'2f'),o.unpack(area+0x74,'i')[0],o.unpack(vm+0x530,'I')[0],o.unpack(vm+0x40,'f')[0],*o.unpack(vm+0x5e0,'3f')])
    with tempfile.TemporaryDirectory(prefix='th16-shot-tick-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert abs(x-y)<=1e-5,(n//24,n%24,cases[n//24],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,
        scope='完整4456D0及真实直射/追踪/加速回调、位置推进和敌机查询；四倍率、命中态、15帧出屏门、丢失ANM、不可锁定/消失敌机与伤害源跟随。ANM查询、固定四角与删除为显式边界；持续激光另测，不含渲染或完整游戏。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/player_shots.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-player-shot-tick.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16自机子弹逐帧通过',len(cases),'组',len(expected),'帧，最大差',maximum)
if __name__=='__main__':main()
