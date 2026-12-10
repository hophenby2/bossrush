#!/usr/bin/env python3
"""以原EXE三类激光的整帧虚函数核对运动和生命周期；动画/碰撞是显式边界。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local L=dofile('mod/GAME/original/12/laser_motion.lua');local C=dofile('mod/GAME/original/12/laser_commands.lua');local P=dofile('mod/GAME/original/12/laser_packets.lua');local A=dofile('mod/GAME/original/12/laser_area.lua');local f=V.f32
for _,case in ipairs(dofile(arg[1]))do
 local q=ffi.new(case.kind==0 and P.Line or case.kind==1 and P.Infinite or P.Curve)
 q.position[0],q.position[1],q.position[2],q.angle,q.speed,q.width,q.followup_sound=case.x,128,0,f(.7),2,case.width,-1
 if case.kind~=2 then q.length,q.limit=case.length,48 end
 if case.kind==0 then q.end_distance=case.distance elseif case.kind==1 then q.delay,q.grow,q.active,q.fade,q.angular_velocity,q.velocity[0],q.velocity[1]=3,7,11,5,.03125,.125,.25 else q.nodes=12 end
 local l=L.new(q,case.kind,{aim=function(o)return f(math.atan2(f(400-o.y),f(-o.x)))end,sound=function()error('unexpected sound')end});l.vm={blend='mul+add'}
 local rows=C.rows(l);for i,c in ipairs(case.controls)do local r=rows[i-1];r.type,r.concurrent=c[1],c[2];r.values[0].real,r.values[1].real=c[3],c[4];r.values[2].integer,r.values[3].integer=c[5],c[6]end
 local contacts={};local grazes=0
 local p={host={collision=function(_,x,y,a,w,len)contacts[#contacts+1]={x,y,a,w,len};return case.contact end,graze=function()grazes=grazes+1 end,animate=function()end,event=function(name)assert(name=='clear_effect',name)end}}
 if case.contact==1 then
  l.type,l.color=0,0
  if l.nodes then for i,n in ipairs(l.nodes)do n.y=f(128+(i-1)*8)end end
  p.host.hit=function(o)return A.apply(p,o,{case.x,144,0},0,false,true,{32,32})end
 end
 for frame=1,80 do
  contacts={};grazes=0;local dead=L.step(p,l,case.scale);if dead==0 then L.tick(l.timer,case.scale)end
  local values={dead,l.x,l.y,l.z,l.vx,l.vy,l.vz,l.angle,l.length,l.width,l.speed,l.travel,l.flags,l.command_index,l.protection,l.state}
  for _,t in ipairs({l.timer,l.second_timer,l.third_timer,l.grace})do values[#values+1]=t.previous;values[#values+1]=t.current;values[#values+1]=t.fraction end
  values[#values+1]=l.clearing;values[#values+1]=l.nodes and #l.nodes or 0
  if l.nodes then for _,n in ipairs(l.nodes)do for _,v in ipairs({n.x,n.y,n.z,n.angle,n.speed})do values[#values+1]=v end end end
  values[#values+1]=grazes;values[#values+1]=#contacts;for _,row in ipairs(contacts)do for _,n in ipairs(row)do values[#values+1]=n end end
  local out={};for i,n in ipairs(values)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '));if dead~=0 then break end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);obj=o.scratch;ref=obj+0x10000;sprite=obj+0x20000;nodes=obj+0x30000;owner=obj+0x40000;file=obj+0x50000;vm=obj+0x60000
    def returning(value,argc):
        def hook(uc,address,size,user):
            sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],ret)
        return hook
    # 动画返回存活；判定边界捕获每段输入并提供无接触/擦弹结果，不证明判定内部或整游戏。
    contacts=[];grazes=[];contact_value=0
    def contact(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);origin=uc.reg_read(REGISTERS['eax']);x,y=o.unpack(origin,'2f');angle,width,length=o.unpack(sp+4,'3f');contacts.append([x,y,angle,width,length]);returning(contact_value,3)(uc,address,size,user)
    def graze(uc,address,size,user):grazes.append(1);returning(0,1)(uc,address,size,user)
    o.uc.hook_add(UC_HOOK_CODE,returning(0,1),begin=0x455630,end=0x455630);o.uc.hook_add(UC_HOOK_CODE,contact,begin=0x437a80,end=0x437a80);o.uc.hook_add(UC_HOOK_CODE,graze,begin=0x4391c0,end=0x4391c0)
    # 命中分支执行真实矩形消除虚函数；仅隔离其动态ANM分配/发布服务。
    def allocate(uc,address,size,user):o.write(vm,bytes(0x500));returning(vm,0)(uc,address,size,user)
    for address,hook in((0x4621c0,allocate),(0x454d10,returning(0,2)),(0x461250,returning(0,0))):o.uc.hook_add(UC_HOOK_CODE,hook,begin=address,end=address)
    o.pack(0x4b44f4,'I',owner);o.pack(owner+0x488,'I',file);o.pack(0x4cee78,'I',0)
    o.pack(0x4b4514,'I',ref);o.pack(ref+0x97c,'2f',0,400);o.pack(sprite+0x34,'2f',8,8)
    controls=[[],[[1,0,0,0,0,0]],[[4,0,.03125,.125,7,0],[8,0,0,-.0625,7,0]],
              [[0x10,0,.125,2,3,2],[4,0,.03125,.125,7,0]],[[4,0,.03125,.125,7,0],[8,1,.03125,.125,13,0]],
              [[0x400,0,0,0,20,0],[8,1,.03125,.125,7,0]],[[0x1000,0,0,0,4,0],[8,0,.03125,.125,7,0]],
              [[0x200,0,0,0,13,0],[4,0,.03125,.125,7,0]]]
    cases=[dict(kind=kind,controls=c,scale=scale,x=x,length=length,distance=distance,contact=contact,width=12 if contact==0 else 40)for kind in range(3)for c in controls for scale in(.5,1,1.5)for x in(12.5,190)for length,distance in((0,0),(32,160))for contact in(0,2)]
    cases.extend(dict(kind=2,controls=[],scale=scale,x=x,length=0,distance=0,contact=1,width=40)for scale in(.5,1,1.5)for x in(12.5,190))
    expected=[];frames=[];theta=struct.unpack('<f',struct.pack('<f',.7))[0]
    for case in cases:
        kind=case['kind'];contact_value=case['contact'];o.write(obj,bytes(0x2000));o.pack(0x4b2ed0,'f',case['scale']);o.pack(obj,'I',(0x4a0654,0x4a0704,0x4a06ac)[kind]);o.pack(obj+0xc,'2i',3 if kind==1 else 2,kind)
        o.pack(obj+0x50,'3f',case['x'],128,0);o.pack(obj+0x5c,'3f',0 if kind==1 else math.cos(theta)*2,0 if kind==1 else math.sin(theta)*2,0)
        o.pack(obj+0x68,'5f',theta,0 if kind==2 else case['length'],2 if kind==1 else case['width'],2,.01 if kind==0 and case['length']>0 else 0)
        for n in range(13):o.pack(obj+0x90+n*52,'I',0x4b2ed0)
        for offset,n in ((0x14,0),(0x28,0),(0x3c,0),(0x438,0 if kind==1 else 30)):o.pack(obj+offset,'iifII',n-1,n,n,0x4b2ed0,1)
        if kind==0:
            o.pack(obj+0x464,'3f',48,case['length'],case['distance']);o.pack(obj+0x638,'i',-1);o.pack(obj+0xa30,'I',sprite)
        elif kind==1:
            o.pack(obj+0x460,'3f',.125,.25,0);o.pack(obj+0x470,'f',.03125);o.pack(obj+0x474,'2f',48,case['length']);o.pack(obj+0x47c,'f',case['width'])
            o.pack(obj+0x484,'4i',3,7,11,5);o.pack(obj+0x498,'i',-1);o.pack(obj+0xa54,'I',sprite)
        else:
            o.pack(obj+0x470,'i',12);o.pack(obj+0x630,'i',-1);o.pack(obj+0xf9c,'I',nodes)
            for n in range(12):o.pack(nodes+n*20,'5f',case['x'],128+n*8 if case['contact']==1 else 128,0,theta,2)
        o.pack(ref+0x97c,'2f',case['x'] if case['contact']==1 else 0,144 if case['contact']==1 else 400)
        at=obj+(0x484,0x4ac,0x47c)[kind]
        for n,c in enumerate(case['controls']):op,concurrent,x,y,value2,value3=c;o.pack(at+n*24,'ffiiIi',x,y,value2,value3,op,concurrent)
        for frame in range(80):
            contacts.clear();grazes.clear();dead=o.call((0x429610,0x42ada0,0x42c770)[kind],ecx=obj)
            if not dead:o.call(0x464a80,esi=obj+0x14)
            values=[dead,*o.unpack(obj+0x50,'11f'),o.unpack(obj+0x430,'I')[0],o.unpack(obj+0x42c,'i')[0],o.unpack(obj+0x44c,'i')[0],o.unpack(obj+0xc,'i')[0]]
            for offset in(0x14,0x28,0x3c,0x438):values.extend(o.unpack(obj+offset,'iif'))
            count=o.unpack(obj+0x470,'i')[0]if kind==2 else 0
            values.extend((o.unpack(obj+0x7c,'B')[0],count))
            if kind==2:
                for n in range(count):values.extend(o.unpack(nodes+n*20,'5f'))
            values.extend((len(grazes),len(contacts)))
            for row in contacts:values.extend(row)
            expected.append(values);frames.append((case,frame+1))
            if dead:break
    with tempfile.TemporaryDirectory(prefix='th12-laser-motion-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(frames[n],len(left),len(right),left,right);assert left[0]==right[0],(frames[n],left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=4e-5),(frames[n],k,x,y)
    path=ROOT/'mod/GAME/original/12/laser_motion.lua'
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,native_functions=['0x429610','0x42ada0','0x42c770','0x464a80'],runtime_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),scope='三类激光逐帧运动、节点链、增长/消退、寿命、变换阻塞/重入、全部判定段输入和擦弹节流；动画执行存活、固定8×8精灵，437A80提供无接触/擦弹结果。不含派生边界、绘制、判定内部和整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-laser-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12三类激光运动',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
