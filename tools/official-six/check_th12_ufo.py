#!/usr/bin/env python3
"""44A8A0/44ACA0/44AF00的UFO生成、充能与击破结算原始x86对照。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={signal=function()end}
local U=dofile('mod/GAME/original/12/ufo.lua')
local R=dofile('mod/GAME/original/12/resources.lua')
for _,v in ipairs(dofile(arg[1]))do
 local drops,effects,spawns={},{},{}
 local r=R.new({player={power=v.power,power_unit=100,maximum_power=400}},1,{event=function()end})
 r.point_value=1234500;r.queue[3]=v.color
 local actor={id=1,integers={},world={position={32,128,0}}}
 local u=U.new(r,v.chapter,{spawn=function(name,p)spawns[#spawns+1]={name,p};return actor end,
  animation=function()return{children={}}end,release=function()end,
  event=function(name,...)
   local args={...}
   if name=='drop'then local a={type=args[1]};drops[#drops+1]=a;return a
   elseif name=='retained_effect'then effects[#effects+1]=args[1]end
  end})
 if v.action=='start'then U.start(u,v.mode)
 else
  u.active=true;u.kind=v.mode;u.actor=actor;u.actor_id=1;u.first_count=v.first;u.second_count=v.second;u.factor=v.factor
  if v.action=='absorb'then for _=1,v.count do U.absorb(u,v.item)end else U.finish(u)end
 end
 local out={u.active and 1 or 0,u.kind,u.time.previous,u.time.current,u.time.fraction,u.deadline,u.first_count,u.second_count,u.factor,
  unpack(u.notification_position)}
 for _,n in ipairs({u.notification_factor,u.notification_time,u.notification_amount,#drops})do out[#out+1]=n end
 for _,a in ipairs(drops)do for _,n in ipairs({a.type,a.reward_kind or 0,a.power_count or 0,a.point_count or 0,a.reward_factor or 0})do out[#out+1]=n end end
 out[#out+1]=#effects;for _,n in ipairs(effects)do out[#out+1]=n end
 out[#out+1]=#spawns;for _,a in ipairs(spawns)do out[#out+1]=a[2].life end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
UPDATE_LUA=r'''
OriginalANM={signal=function()end}
local U=dofile('mod/GAME/original/12/ufo.lua')
local R=dofile('mod/GAME/original/12/resources.lua')
for _,v in ipairs(dofile(arg[1]))do
 local r=R.new({player={}},1,{event=function()end});r.queue[1],r.queue[2],r.queue[3],r.queue.count,r.queue.phase=1,1,1,3,0
 local actor={counter_flags=0,integers={[0]=17},world={position={32,128,0}}}
 local ring={id=207,children={{id=206,rotation={0,0,0},children={}}}}
 local u=U.new(r,1,{has_actor=function()return v.valid end,dialogue_active=function()return v.dialogue end,
  boss_present=function()return v.boss end,release=function()end,event=function()end})
 u.actor=actor;u.actor_id=v.id;u.active=true;u.kind=1;u.ring=ring;u.deadline=720;u.factor=.5;u.notification_time=5
 u.time={previous=v.time-1,current=v.time,fraction=v.time}
 U.update(u,v.scale)
 local q=r.queue;local out={u.active and 1 or 0,u.actor_id,u.time.previous,u.time.current,u.time.fraction,u.notification_time,
  q[1],q[2],q[3],q.count,q.phase,actor.integers[0],actor.counter_flags,ring.children[1].rotation[1]}
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def lua_results(code,cases):
    with tempfile.TemporaryDirectory(prefix='th12-ufo-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(code)
        return [list(map(float,line.split()))for line in subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    u=o.scratch;actor=u+0x1000;vm=actor+0x4000;file=vm+0x2000;host=file+0x1000;bundle=host+0x8000;files=0x20000000
    o.uc.mem_map(files,0x4e0000);o.pack(0x4b43c8,'I',files);o.pack(files+0x4debdc,'I',file);o.pack(0x4b43e4,'I',host)
    o.pack(0x4b4534,'I',u);o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    drops=[];effects=[];spawns=[];next_id=[1]
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=0;result=0
        if address==0x412990:
            count=2;packet=o.unpack(sp+8,'I')[0];life=o.unpack(packet+0x14,'i')[0];spawns.append(life);result=actor
            o.pack(actor+0x27b4,'I',1)
        elif address==0x4273f0:
            count=4;kind=o.unpack(sp+4,'i')[0];at=bundle+len(drops)*0x1000;o.write(at,bytes(0x9d8));drops.append((kind,at));result=at
        elif address==0x40fbe0:
            count=3;effects.append(o.unpack(sp+8,'i')[0]);destination=o.unpack(sp+4,'I')[0];o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination
        elif address==0x4615a0:
            count=4;destination=o.unpack(sp+8,'I')[0];o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination
        elif address==0x4621c0:result=vm
        elif address==0x454d10:count=2
        elif address==0x461250:
            destination=uc.reg_read(REGISTERS['eax']);o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination
        elif address==0x461920:count=1;result=vm
        elif address in(0x461970,0x461a70,0x453e20):count=1
        elif address==0x4214b0:count=2
        elif address==0x453d90:pass
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x412990,0x4273f0,0x40fbe0,0x4615a0,0x4621c0,0x454d10,0x461250,0x461920,0x461970,0x461a70,0x453e20,0x4214b0,0x453d90):
        o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[]
    def add(**kw):
        c=dict(action='absorb',mode=1,chapter=1,power=100,color=1,first=0,second=0,factor=0,count=1,item=1);c.update(kw);cases.append(c)
    for mode,power in itertools.product((-1,1,2,3),(0,99,100,200,300,400)):add(action='start',mode=mode,power=power)
    for mode,chapter,item,factor in itertools.product((-1,0,1,2,3),(1,4,7),range(1,19),(0,.5,.999,1)):
        add(mode=mode,chapter=chapter,item=item,factor=factor,count=4)
    for mode,power,first,second,factor,color in itertools.product((-1,0,1,2,3),(399,400),(0,3),(0,5),(.25,.5,.99,1),(1,2,3)):
        add(action='finish',mode=mode,power=power,first=first,second=second,factor=factor,color=color)
    expected=[]
    for ci,c in enumerate(cases):
        o.write(u,bytes(0x6c));o.write(vm,bytes(0x4b4));o.pack(actor+0x1074,'3f',32,128,0)
        o.pack(0x4b0c48,'i',c['power']);o.pack(0x4b0cd0,'2i',400,100);o.pack(0x4b0cb0,'i',c['chapter']);o.pack(0x4b0c54,'i',c['color']);o.pack(0x4b0c78,'i',1234500)
        o.pack(u+0x10,'iifII',-1,0,0,0x4b2ed0,1);drops.clear();effects.clear();spawns.clear();next_id[0]=1
        if c['action']=='start':calls=[(0x44a8a0,dict(esi=u,eax=c['mode']&0xffffffff))]
        else:
            o.pack(u+0x2c,'3I',1,c['mode']&0xffffffff,actor);o.pack(u+0x38,'I',1);o.pack(u+0x48,'2if',c['first'],c['second'],c['factor'])
            calls=[(0x44aca0,dict(eax=c['item']))]*c['count']if c['action']=='absorb'else[(0x44af00,{})]
        for address,regs in calls:
            try:o.call(address,**regs)
            except Exception as error:raise AssertionError((ci,c,hex(o.uc.reg_read(REGISTERS['eip']))))from error
        out=[*o.unpack(u+0x2c,'2i'),*o.unpack(u+0x10,'iif'),o.unpack(u+0x28,'i')[0],*o.unpack(u+0x48,'2if'),*o.unpack(u+0x54,'4f'),*o.unpack(u+0x64,'2i'),len(drops)]
        for kind,at in drops:out.extend([kind,*o.unpack(at+0x9c8,'3if')])
        out.extend([len(effects),*effects,len(spawns),*spawns]);expected.append(out)
    actual=lua_results(LUA,cases)
    assert len(expected)==len(actual);maximum=0
    for ci,(left,right)in enumerate(zip(expected,actual)):
        assert len(left)==len(right),(ci,cases[ci],left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-7),(ci,cases[ci],k,x,y,left,right)
    # 逐帧所有者：真实序号链查找、对话/已有Boss、倒计时边界、失效回收和原计时器。
    scene=bundle+0x10000;node=scene+0x1000;child=node+0x1000;buffer=child+0x1000;vtable=buffer+0x1000
    o.pack(0x4b43dc,'I',scene);o.pack(scene+0x68,'I',node);o.pack(node,'2I',actor,0)
    o.pack(actor+0x27b4,'I',1);o.pack(vm+0x10,'2I',child,0);o.pack(child+0x3ea,'H',206)
    o.pack(0x4d1380,'I',buffer);o.pack(buffer,'I',vtable);o.pack(vtable+0x40,'I',o.returned+0x100)
    state={}
    def update_service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=2 if address==o.returned+0x100 else 1 if address in(0x421690,0x461a70)else 0
        result=int(state['case']['boss'])if address==0x449f20 else 0
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x421690,0x453f10,0x449f20,o.returned+0x100):o.uc.hook_add(UC_HOOK_CODE,update_service,begin=address,end=address)
    update_cases=[dict(id=id,valid=valid,dialogue=dialogue,boss=boss,time=time,scale=scale)
        for id,valid,dialogue,boss,time,scale in itertools.product((0,1),(False,True),(False,True),(False,True),(0,1,9,419,420,421,720),(.5,1,1.5))]
    uexpected=[]
    for ci,c in enumerate(update_cases):
        state['case']=c;o.write(u,bytes(0x6c));o.pack(u+0x10,'iifII',c['time']-1,c['time'],c['time'],0x4b2ed0,1)
        o.pack(u+0x28,'4I',720,1,1,actor);o.pack(u+0x38,'I',c['id']);o.pack(u+0x3c,'I',1);o.pack(u+0x50,'f',.5);o.pack(u+0x64,'i',5)
        o.pack(node,'I',actor if c['valid']else 0);o.pack(scene+0x68,'I',node if c['valid']else 0)
        o.pack(actor+0x265c,'I',0);o.pack(actor+0x127c,'i',17);o.pack(child+0x24,'f',0)
        o.pack(0x4b0c4c,'5i',1,1,1,3,0);o.pack(host+0x6d30,'I',c['dialogue']);o.pack(0x4b2ed0,'f',c['scale'])
        try:o.call(0x44a2d0,eax=u)
        except Exception as error:raise AssertionError(('update',ci,c,hex(o.uc.reg_read(REGISTERS['eip']))))from error
        uexpected.append([o.unpack(u+0x2c,'i')[0],o.unpack(u+0x38,'I')[0],*o.unpack(u+0x10,'iif'),o.unpack(u+0x64,'i')[0],
            *o.unpack(0x4b0c4c,'5i'),o.unpack(actor+0x127c,'i')[0],o.unpack(actor+0x265c,'I')[0],o.unpack(child+0x24,'f')[0]])
    uactual=lua_results(UPDATE_LUA,update_cases);assert len(uexpected)==len(uactual)
    for ci,(left,right)in enumerate(zip(uexpected,uactual)):
        assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-7),('update',ci,update_cases[ci],k,x,y)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'update_cases':len(update_cases),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/ufo.lua').read_bytes()).hexdigest(),
        'scope':'44A8A0生成、44ACA0吸收、44AF00击破奖励和44A2D0更新完整原始代码；ECL敌机、ANM、特效、掉落分配、HUD与音频为捕获服务边界；不含绘制或原生游戏验收'}
    (ROOT/'tools/official-six/verification-th12-ufo.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 UFO生成/吸收/奖励',len(cases),'组、更新',len(update_cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
