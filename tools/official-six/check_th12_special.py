#!/usr/bin/env python3
"""TH12 Bomb 的原始更新、清除区域及六路伤害对照；ANM/绘制服务隔离。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua')
local B=dofile('mod/GAME/original/12/special.lua');local R=dofile('mod/GAME/original/12/random.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua');local Areas=dofile('mod/GAME/original/12/player_areas.lua')
local function output(v)for i,n in ipairs(v)do v[i]=string.format('%.17g',n)end;print(table.concat(v,' '))end
for _,v in ipairs(dofile(arg[1]))do
 if v.damage then
  local b={gate=v.gate,controller={player={selection=v.selection}},time={previous=v.previous,current=v.current,fraction=v.fraction},position={32,390,0}}
  output({B.damage(b,v.x,v.y,v.w,v.h)})
 else
  local randomState=R.new(0);local primary=R.adapter(R.new(0));local random=R.adapter(randomState);local events={}
  local function event(name,...)
   local a={...}
   if name=='record_rectangle'or name=='laser_rectangle'then events[#events+1]={name=='record_rectangle'and 1 or 2,unpack(a[1])};local row=events[#events];for _,n in ipairs(a[2])do row[#row+1]=n end;row[#row+1]=a[3]
   elseif name=='record_circle'or name=='laser_circle'then events[#events+1]={name=='record_circle'and 3 or 4,unpack(a[1])};local row=events[#events];row[#row+1]=a[2];row[#row+1]=a[3];row[#row+1]=a[4]end
  end
  local p={selection=v.selection,x=32,y=390,multiplier=1,archive=string.format('pl%02d',math.floor(v.selection/2)),areas=Areas.new(),
   host={animation_random=primary,animation_context=function()return{dynamic=true,primary_random=primary,text_random=random}end}}
  local c={player=p,grace={}};Shots.reset_timer(c.grace,0)
  local b=B.new(c,{random32=function()return random:U32()end,event=event,scene=function()return nil end,distortion=function()return{flags=v.distortion and 1 or 0}end})
  b.gate=1;b.main=OriginalANM.new(12,'bullet',0);b.auxiliary=OriginalANM.new(12,'bullet',0)
  b.main.scale={64,96};b.position={32,390,0};Shots.reset_timer(b.time,v.current)
  if v.selection==0 then b.mesh={rows=4,columns=17,vms={},host={}}end
  b.orbs={}
  for frame=1,v.frames do
   events={};p.x,p.y=32+frame*.25,390-frame*.125
   if v.missing and frame==3 then b.main=nil end
   if v.selection==1 and v.missing and frame==110 and b.orbs[1]and b.orbs[1].area then b.orbs[1].area.accumulated=300 end
   B.update(b,v.scale)
   local n,region=0;for _,area in ipairs(p.areas.slots)do if area.flags%2==1 then n=n+1;region=area end end
   local out={b.gate,b.time.previous,b.time.current,b.time.fraction,
    c.grace.previous,c.grace.current,c.grace.fraction,p.multiplier,b.position[1],b.position[2],b.extent,n,
    region and region.radius or 0,region and region.scalar or 0,region and region.time.current or 0,region and region.damage or 0,
    randomState.seed,randomState.calls,#events}
   for _,row in ipairs(events)do for _,value in ipairs(row)do out[#out+1]=value end end
   if v.selection==1 then for i=1,8 do
    local orb=b.orbs and b.orbs[i];local m=orb and orb.motion
    local row={orb and orb.active and 1 or 0,m and m.position[1]or 0,m and m.position[2]or 0,m and m.speed or 0,m and m.angle or 0,m and m.radius or 0}
    for _,value in ipairs(row)do out[#out+1]=value end
   end end
   if v.selection==0 then
    out[#out+1]=b.mesh and 1 or 0
    if b.mesh then for _,point in ipairs(b.mesh.vertices)do for _,value in ipairs(point)do out[#out+1]=value end end end
   end
   output(out)
  end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;special=owner+0x10000;distortion=owner+0x11000;vm=owner+0x12000;aux=owner+0x13000;effect=owner+0x14000;point=owner+0x15000;extent=point+0x100
    o.pack(0x4b4514,'I',owner);o.pack(0x4b43c4,'I',special);o.pack(0x4b43cc,'I',distortion)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    events=[];ids={1:vm,2:aux,3:effect};next_id=[4]
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;count=0
        if address==0x461920:
            result=ids.get(o.unpack(sp+4,'I')[0],0);count=1
        elif address==0x4621c0:
            result=owner+0x30000+next_id[0]*0x500;o.write(result,bytes(0x4b4))
        elif address==0x454d10:count=2
        elif address==0x461250:
            destination=uc.reg_read(REGISTERS['eax']);ids[next_id[0]]=uc.reg_read(REGISTERS['ebx']);o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination
        elif address==0x46c941:pass
        elif address in(0x4101f0,0x402870,0x46ca4f):pass
        elif address==0x461970:count=1
        elif address==0x461e30:
            destination=o.unpack(uc.reg_read(REGISTERS['eax']),'I')[0];p=uc.reg_read(REGISTERS['esi'])
            if destination==1:o.write(vm+0x430,o.read(p,12))
        elif address==0x40cd00:
            p=uc.reg_read(REGISTERS['eax']);sz,items=o.unpack(sp+4,'2I');events.append([1,*o.unpack(p,'3f'),*o.unpack(sz,'3f'),items]);count=2
        elif address==0x4285f0:
            p=uc.reg_read(REGISTERS['edi']);sz=uc.reg_read(REGISTERS['esi']);items=o.unpack(sp+4,'I')[0];events.append([2,*o.unpack(p,'3f'),*o.unpack(sz,'3f'),items]);count=1
        elif address in(0x40caa0,0x4286f0):
            p=uc.reg_read(REGISTERS['ebx'if address==0x40caa0 else'esi']);radius,flags,protect=o.unpack(sp+4,'fII')
            events.append([3 if address==0x40caa0 else 4,*o.unpack(p,'3f'),radius,flags,protect]);count=3
        elif address==0x40fbe0:
            destination,kind,p=o.unpack(sp+4,'3I');assert kind==5
            # 隔离的 GreenTrail 初始器只额外消费一次文本随机数；更新/绘制不在本对照范围。
            # hook 中不重入模拟器；这里是原始特效初始化器的明确 RNG 服务边界。
            for _ in range(2):
                seed0=o.unpack(0x4ce568,'H')[0];calls0=o.unpack(0x4ce56c,'I')[0]
                seed0=((seed0^0x9630)-0x6553)&0xffff;seed0=((seed0<<2)|(seed0>>14))&0xffff
                o.pack(0x4ce568,'H',seed0);o.pack(0x4ce56c,'I',(calls0+1)&0xffffffff)
            o.pack(destination,'I',3);result=destination;count=3
        elif address==0x453e20:count=1
        elif address==0x453d90:pass
        elif address==0x46c9ea:pass # 明确隔离画面震动对象的分配失败分支。
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x461920,0x461970,0x461e30,0x40cd00,0x4285f0,0x40caa0,0x4286f0,0x40fbe0,0x453e20,0x453d90,0x46c9ea,0x4621c0,0x454d10,0x461250,0x46c941,0x4101f0,0x402870,0x46ca4f):
        o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[];expected=[];where=[]
    for selection,scale,distorted,current,missing in itertools.product(range(6),(.5,.995,1,1.5),(False,True),(0,159,179,239,249,299,399),(False,True)):
        frames=410 if selection==1 and current==0 else 40
        c=dict(selection=selection,scale=scale,distortion=distorted,current=current,missing=missing,frames=frames);cases.append(c)
        o.write(owner,bytes(0xc59c));o.write(special,bytes(0x600));o.write(vm,bytes(0x4b4));o.pack(vm+0x40,'2f',64,96)
        o.pack(owner+0x10,'I',owner+0x60000)
        o.pack(special+0x3c,'I',1);o.pack(special+0x40,'3I',1,0,2);o.pack(special+0x508,'3f',32,390,0);o.pack(special+0x514,'f',32)
        o.write(owner+0x20000,bytes(0x5a0));o.pack(special+0x500,'I',owner+0x20000);o.pack(0x4b43dc,'I',0);next_id[0]=4
        if selection==0:
            o.pack(special+0x504,'I',owner+0x20000);o.pack(owner+0x20000,'6I',4,17,0,0,owner+0x22000,owner+0x24000)
        o.pack(special+0x14,'iifII',current-1,current,float(current),0x4b2ed0,1);o.pack(owner+0xc400,'iifII',-1,0,0,0x4b2ed0,1)
        o.pack(owner+0x825c,'f',1);o.pack(0x4b0c90,'2i',selection//2,selection%2);o.pack(distortion+0x7c,'I',int(distorted))
        o.pack(0x4b2ed0,'f',scale);o.pack(0x4ce568,'HHI',0,0,0)
        for frame in range(1,frames+1):
            events.clear();o.pack(owner+0x97c,'3f',32+frame*.25,390-frame*.125,0)
            if missing and frame==3:o.pack(special+0x40,'I',0)
            if selection==1 and missing and frame==110:
                area=o.unpack(owner+0x20000+0xb0,'I')[0]
                if area:o.pack(area+0x64,'i',300)
            try:o.call(0x406ce0,eax=special)
            except Exception as error:raise AssertionError((c,frame,hex(o.uc.reg_read(REGISTERS['eip']))))from error
            regions=[owner+0x8988+i*0x74 for i in range(128)if o.unpack(owner+0x8988+i*0x74+0x70,'I')[0]&1];region=regions[-1]if regions else None
            seed=o.unpack(0x4ce568,'H')[0];calls=o.unpack(0x4ce56c,'I')[0]
            out=[o.unpack(special+0x3c,'I')[0],*o.unpack(special+0x14,'iif'),*o.unpack(owner+0xc400,'iif'),o.unpack(owner+0x825c,'f')[0],
                *o.unpack(special+0x508,'2f'),o.unpack(special+0x514,'f')[0],len(regions),
                o.unpack(region,'f')[0]if region else 0,o.unpack(region+4,'f')[0]if region else 0,o.unpack(region+0x50,'i')[0]if region else 0,o.unpack(region+0x60,'i')[0]if region else 0,seed,calls,len(events)]
            for event in events:out.extend(event)
            if selection==1:
                data=o.unpack(special+0x500,'I')[0]
                for i in range(8):
                    at=data+i*0xb4
                    out.extend([o.unpack(at+0x84,'I')[0],*o.unpack(at+4,'2f'),*o.unpack(at+0x1c,'3f')]if data else[0]*6)
            if selection==0:
                exists=bool(o.unpack(special+0x504,'I')[0]);out.append(int(exists))
                if exists:
                    for i in range(68):
                        at=owner+0x22000+i*28;x,y,z,rhw,color,u,v=o.unpack(at,'4fI2f');out.extend([x,y,z,u,v,color])
            expected.append(out);where.append((len(cases)-1,frame))
    for selection,gate,current,previous,x,y in itertools.product(range(6),(0,1),(0,29,30,60,89,90,160,240,300,400),(-1,0),(0,32,160),(-1,0,128,390,448)):
        c=dict(damage=True,selection=selection,gate=gate,current=current,previous=previous,fraction=current+.25,x=x,y=y,w=64,h=48);cases.append(c)
        o.pack(0x4b0c90,'2i',selection//2,selection%2);o.pack(special+0x3c,'i',gate);o.pack(special+0x14,'iif',previous,current,current+.25)
        o.pack(special+0x508,'3f',32,390,0);o.pack(point,'3f',x,y,0);o.pack(extent,'3f',64,48,0)
        expected.append([o.call(0x406de0,args=(extent,),edi=point)]);where.append((len(cases)-1,0))
    with tempfile.TemporaryDirectory(prefix='th12-special-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(where[i],left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=3e-6),(where[i],cases[where[i][0]],k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'samples':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in(ROOT/'mod/GAME/original/12/special.lua',ROOT/'mod/GAME/original/12/effects.lua')},
        'scope':'406CE0六机体完整更新、机体0全部网格顶点、八颗追踪弹407B80原始运动（无敌机）、消弹矩形/圆形、伤害区分配、六机体406DE0伤害；ANM查找/特效分配/音频/震动/网格发布为服务边界，不含像素或原生整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-special.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 Bomb 更新/伤害差分',len(cases),'组、',len(expected),'采样通过，最大差',maximum)
if __name__=='__main__':main()
