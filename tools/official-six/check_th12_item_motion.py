#!/usr/bin/env python3
"""425C20 掉落物八种活动状态的逐帧原始 x86 对照；服务边界不代表游戏内验收。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={step=function()end,signal=function(vm,id)vm.pending=id end}
local I=dofile('mod/GAME/original/12/items.lua')
for _,v in ipairs(dofile(arg[1]))do
 local rank,pickups,absorbs=0,0,0
 v.tokens[1],v.tokens[2]=v.tokens['1'],v.tokens['2']
 local function vm()return{color={255,255,255},alpha={255}}end
 local info={state=v.player_state,x=v.player[1],y=v.player[2],collect_speed=6,dialogue=v.dialogue,focused=v.focus,
  pickup_bounds=v.pickup,focus_bounds=v.attract,normal_bounds=v.attract}
 local pool=I.new({animation=function()return vm()end,release_animation=function(vm)vm.native_deleted=true end,
  player=function()return info end,ufo=function()return v.ufo end,tokens=function()return v.tokens end,
  pickup=function()pickups=pickups+1 end,event=function(name,n)
   if name=='rank'then rank=math.max(-1024,math.min(1024,rank+n))elseif name=='ufo_absorb'then absorbs=absorbs+1 end
  end})
 local a=pool.slots[0];a.state=v.state;a.type=v.kind;a.position=v.position;a.velocity=v.velocity
 a.scalar=v.speed;a.selection=v.speed;a.variant=v.delay;a.phase=v.phase;a.vm=vm();a.secondary_vm=vm()
 a.first_time={previous=v.time-1,current=v.time,fraction=v.time};a.second_time={previous=v.second-1,current=v.second,fraction=v.second}
 for frame=1,v.frames do
  I.update(pool,v.scale)
  local out={a.state,a.type,unpack(a.position)};for _,n in ipairs(a.velocity)do out[#out+1]=n end
  for _,n in ipairs({a.scalar,a.selection,a.variant,a.phase,a.first_time.previous,a.first_time.current,a.first_time.fraction,
   a.second_time.previous,a.second_time.current,a.second_time.fraction,pool.active_count,rank,pickups,absorbs,a.vm.pending or 0})do out[#out+1]=n end
  for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    pool=0x10000000;o.uc.mem_map(pool,0x670000);record=pool+0x14
    player=o.scratch;settings=player+0x10000;dialogue=settings+0x1000;ufo=dialogue+0x8000;actor=ufo+0x1000;files=0x20000000
    o.uc.mem_map(files,0x4e0000);o.pack(0x4b44f0,'I',pool);o.pack(0x4b43c8,'I',files);o.pack(0x4b4514,'I',player)
    o.pack(0x4b43e4,'I',dialogue);o.pack(0x4b4534,'I',ufo);o.pack(player+0xa2c,'I',settings);o.pack(settings+8,'f',6)
    o.pack(ufo+0x34,'I',actor);o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    scene=actor+0x4000;node=scene+0x1000;o.pack(0x4b43dc,'I',scene);o.pack(scene+0x68,'I',node)
    o.pack(node,'2I',actor,0);o.pack(actor+0x27b4,'I',1)
    pickups=[0];absorbs=[0]
    def service(uc,address,size,user):
        if address==0x425c47:
            # 本夹具只启用第一个记录；跳过后面已清零且没有副作用的2663次空槽检查。
            if uc.reg_read(REGISTERS['edi'])!=record:uc.reg_write(REGISTERS['eip'],0x426f6d)
            return
        if address==0x42616a:
            # 收取奖励独立验证；保留原函数之后的状态清理和ANM通知。
            pickups[0]+=1
            # 本位置还有四个x87临时数，沿原栈清理到跳转表再截获分派目标。
            return
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=0;result=0
        if address==0x402520:pass
        elif address==0x454d10:count=2
        elif address==0x4061e0:count=2;o.pack(record+0x3c4,'H',0)
        elif address==0x453e20:count=1
        elif address==0x461a70:count=1
        elif address==0x4615a0:count=4;result=1
        elif address==0x461970:
            count=1
        elif address==0x461920:count=1
        elif address==0x44aca0:absorbs[0]+=1
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x425c47,0x42616a,0x402520,0x454d10,0x4061e0,0x453e20,0x461a70,0x4615a0,0x461970,0x461920,0x44aca0):
        o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    def skip_reward(uc,address,size,user):uc.reg_write(REGISTERS['eip'],0x426da4)
    for address in sorted(set(o.unpack(0x426f7c,'18I'))):o.uc.hook_add(UC_HOOK_CODE,skip_reward,begin=address,end=address)
    cases=[]
    def add(**kw):
        v=dict(state=1,kind=1,position=[50,200,0],velocity=[-1,-1,.5],speed=0,time=0,second=0,delay=2,phase=0,
            scale=1,player_state=1,player=[0,400],dialogue=False,focus=False,pickup=[-3,397,3,403],attract=[-24,376,24,424],
            ufo=dict(active=False,age=0,kind=0,position=[0,224,0],target_valid=True),tokens=[0,0],frames=120)
        # lua_data 的数组不能附带字段，色队列在Lua夹具构造。
        v['tokens']={'1':0,'2':0,'count':0};v.update(kw);cases.append(v)
    for state,scale in itertools.product(range(1,9),(.5,1,1.5)):
        add(state=state,kind=13 if state==6 else 1,scale=scale)
    for state,ps,y,dialog_flag in itertools.product((1,2,3,4,8),(1,2,4),(96,128,400),(False,True)):
        add(state=state,player_state=ps,player=[0,y],dialogue=dialog_flag,frames=4)
    for state,age,kind in itertools.product((1,3,4,7),(59,60,600),(-1,0,1,2,3)):
        add(state=state,ufo=dict(active=True,age=age,kind=kind,position=[0,224,0],target_valid=True),frames=90)
    add(state=7,ufo=dict(active=True,age=60,kind=1,position=[0,224,0],target_valid=False))
    for pos,vel in itertools.product(([-176,160,0],[176,370,0],[-209,224,0],[209,224,0],[0,-17,0],[0,465,0]),([-1,-1,0],[1,1,0])):
        for time in(0,1199,1200):add(state=6,kind=10,position=pos,velocity=vel,time=time,frames=4)
    for second,phase,playerpos in itertools.product((89,90,91,149,150),(0,1),([50,200],[50,260],[50,261],[0,400])):
        add(state=6,kind=13,second=second,phase=phase,player=playerpos,frames=8)
    for pos in([-3,400,0],[3,400,0],[0,397,0],[0,403,0],[0,400,0],[-24,400,0],[24,400,0],[0,376,0],[0,424,0]):
        add(position=pos,velocity=[0,0,0],frames=1)
    for speed,time in itertools.product((0,11.9,12),(59,60)):add(state=8,speed=speed,time=time,frames=8)
    expected=[]
    for ci,c in enumerate(cases):
        o.write(record,bytes(0x9d8));pickups[0]=absorbs[0]=0;o.pack(0x4b0ccc,'i',0)
        o.pack(record+0x9b0,'2i',c['state'],c['kind']);o.pack(record+0x96c,'6f',*c['position'],*c['velocity'])
        o.pack(record+0x984,'f',c['speed']);o.pack(record+0x9bc,'f',c['speed']);o.pack(record+0x9c0,'2i',c['delay'],c['phase'])
        o.pack(record+0x988,'iif',c['time']-1,c['time'],c['time']);o.pack(record+0x99c,'iif',c['second']-1,c['second'],c['second'])
        for offset in(0x988,0x99c):o.pack(record+offset+0xc,'2I',0x4b2ed0,1)
        o.pack(0x4b2ed0,'f',c['scale']);o.pack(player+0xa28,'i',c['player_state']);o.pack(player+0x97c,'2f',*c['player'])
        o.pack(dialogue+0x6d30,'I',c['dialogue']);o.pack(0x4d49d0,'I',8 if c['focus']else 0)
        for offset,key in((0xc444,'pickup'),(0xc45c,'attract'),(0xc474,'attract')):
            l,t,r,b=c[key];o.pack(player+offset,'6f',l,t,0,r,b,0)
        o.pack(ufo+0x2c,'2i',c['ufo']['active'],c['ufo']['kind']);o.pack(ufo+0x14,'i',c['ufo']['age']);o.pack(actor+0x1074,'3f',*c['ufo']['position'])
        o.pack(ufo+0x38,'I',1 if c['ufo']['target_valid']else 2)
        o.pack(0x4b0c4c,'4i',0,0,0,0)
        for frame in range(c['frames']):
            try:o.call(0x425c20,args=(pool,))
            except Exception as error:raise AssertionError((ci,c,frame,hex(o.uc.reg_read(REGISTERS['eip']))))from error
            expected.append((ci,frame,[*o.unpack(record+0x9b0,'2i'),*o.unpack(record+0x96c,'6f'),o.unpack(record+0x984,'f')[0],
                o.unpack(record+0x9bc,'f')[0],*o.unpack(record+0x9c0,'2i'),*o.unpack(record+0x988,'iif'),*o.unpack(record+0x99c,'iif'),
                o.unpack(pool+0x666fd4,'I')[0],o.unpack(0x4b0ccc,'i')[0],pickups[0],absorbs[0],o.unpack(record+0x3c4,'h')[0]]))
    with tempfile.TemporaryDirectory(prefix='th12-item-motion-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for (ci,frame,left),line in zip(expected,actual):
        right=list(map(float,line.split()));assert len(left)==len(right),(ci,frame,left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=8e-4,rel_tol=3e-6),(ci,cases[ci],frame,k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/items.lua').read_bytes()).hexdigest(),
        'scope':'425C20逐帧移动/吸收/反弹/延迟/收取清理，4271C0 UFO接纳及原计时器；ANM执行/分配/回收、奖励和音频为服务边界；不含UFO生成生命周期或原生游戏验收'}
    (ROOT/'tools/official-six/verification-th12-item-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 掉落物更新差分',len(cases),'组',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
