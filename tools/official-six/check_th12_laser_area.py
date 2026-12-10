#!/usr/bin/env python3
"""原EXE三类激光圆形/矩形消除、分段和消除事件的差分参照。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local A=dofile('mod/GAME/original/12/laser_area.lua');local M=dofile('mod/GAME/original/12/laser_motion.lua');local P=dofile('mod/GAME/original/12/laser_packets.lua');local f=dofile('mod/GAME/original/modern_vm.lua').f32
for _,c in ipairs(dofile(arg[1]))do
 local q=ffi.new(c.kind==0 and P.Line or c.kind==1 and P.Infinite or P.Curve);q.position[0],q.position[1],q.angle,q.speed,q.width,q.variant,q.sound,q.followup_sound=c.x,128,f(c.angle),2,12,3,-1,-1
 if c.kind==2 then q.nodes=12 else q.limit,q.length=160,160 end
 local l=M.new(q,c.kind,{});l.type,l.color,l.protection,l.width=0,3,c.protection,12
 if l.nodes then for i,n in ipairs(l.nodes)do n.x,n.y=f(c.x+(i-1)*8),f(128+math.sin(i-1)*4)end end
 local events,packets={},{}
 local p={host={event=function(name,a,b,script)
  local at=name=='drop'and a or b;events[#events+1]=name=='drop'and 1 or 2;for _,n in ipairs(at)do events[#events+1]=n end;events[#events+1]=name=='drop'and b or script
 end,spawn=function(p)for i=0,8 do packets[#packets+1]=tonumber(ffi.cast('float*',p)[i])end;packets[#packets+1]=tonumber(p.descriptor);packets[#packets+1]=tonumber(p.variant)end}}
 local count=c.transition and A.transition(p,l,c.items,c.respect)or A.apply(p,l,{c.center,128,0},c.radius,c.items,c.respect,c.rectangle and{c.radius*2,32}or nil)
 local values={count,l.x,l.y,l.z,l.length,l.travel,l.clearing,l.kind==2 and #l.nodes or tonumber(q.limit),#events/5,#packets/11,l.state}
 if l.nodes then for _,n in ipairs(l.nodes)do for _,v in ipairs({n.x,n.y,n.z,n.angle,n.speed})do values[#values+1]=v end end end
 for _,n in ipairs(events)do values[#values+1]=n end;for _,n in ipairs(packets)do values[#values+1]=n end
 local out={};for i,n in ipairs(values)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);obj=o.scratch;nodes=obj+0x10000;center=obj+0x20000;sizeptr=center+0x100;owner=obj+0x30000;file=obj+0x40000;vm=obj+0x50000
    events=[];packets=[];allocated=0
    def ret(value,argc=0):
        sp=o.uc.reg_read(REGISTERS['esp']);address=o.unpack(sp,'I')[0];o.uc.reg_write(REGISTERS['eax'],value);o.uc.reg_write(REGISTERS['esp'],sp+4+argc*4);o.uc.reg_write(REGISTERS['eip'],address)
    def allocate(uc,address,length,user):o.write(vm,bytes(0x500));ret(vm)
    def bind(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);p,script=o.unpack(sp+4,'2I');x,y,z=o.unpack(p+0x430,'3f');events.extend((2,x-224,y-16,z,script));ret(0,2)
    def item(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);kind,at=o.unpack(sp+4,'2I');events.extend((1,*o.unpack(at,'3f'),kind));ret(0,4)
    def new(uc,address,length,user):
        nonlocal allocated
        at=obj+0x60000+allocated*0x2000;allocated+=1;o.write(at,bytes(0x1000));ret(at)
    def init(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);p=o.unpack(sp+4,'I')[0];packets.extend(o.unpack(p,'9f2h'));ret(0,1)
    for address,hook in((0x4621c0,allocate),(0x454d10,bind),(0x461250,lambda *args:ret(0)),(0x4273f0,item),(0x46c9ea,new),(0x4287c0,init)):o.uc.hook_add(UC_HOOK_CODE,hook,begin=address,end=address)
    o.pack(0x4b44f4,'I',owner);o.pack(owner+0x488,'I',file);o.pack(0x4cee78,'I',0)
    cases=[dict(kind=kind,x=x,angle=angle,center=c,radius=radius,items=items,respect=respect,protection=protection,rectangle=rectangle,transition=False)
           for kind in range(3)for x in(-180,0)for angle in(0,.7)for c,radius in((0,0),(8,8),(24,24),(80,32),(0,300))for items in(False,True,2,3)for respect,protection in((False,0),(True,1))for rectangle in(False,True)]
    cases.extend(dict(kind=kind,x=x,angle=angle,center=0,radius=0,items=items,respect=respect,protection=protection,rectangle=False,transition=True)for kind in range(3)for x in(-180,0)for angle in(0,.7)for items in(False,True)for respect,protection in((False,0),(True,1)))
    expected=[]
    for c in cases:
        events.clear();packets.clear();allocated=0;kind=c['kind'];o.write(obj,bytes(0x2000));o.write(owner,bytes(0x500));o.pack(owner+0x464,'I',owner);o.pack(owner+0x488,'I',file)
        o.pack(obj+0xc,'i',3 if kind==1 else 2);o.pack(obj+0x50,'3f',c['x'],128,0);o.pack(obj+0x68,'5f',c['angle'],0 if kind==2 else 160,12,2,.01 if kind==0 else 0);o.pack(obj+0x44c,'i',c['protection']);o.pack(obj+0x450,'2h',0,3)
        o.pack(obj+0x454,'3f',c['x'],128,0)
        if kind==0:o.pack(obj+0x460,'7f',c['angle'],160,160,0,12,2,struct.unpack('<f',struct.pack('<hh',0,3))[0]);o.pack(obj+0x634,'2i',-1,-1)
        elif kind==1:o.pack(obj+0x474,'f',160);o.pack(obj+0x4a4,'2h',0,3)
        else:
            o.pack(obj+0x46c,'2h',0,3);o.pack(obj+0x470,'i',12);o.pack(obj+0xf9c,'I',nodes)
            for i in range(12):o.pack(nodes+i*20,'5f',c['x']+i*8,128+math.sin(i)*4,0,c['angle'],2)
        o.pack(center,'3f',c['center'],128,0);o.pack(sizeptr,'3f',c['radius']*2,32,0)
        arg=sizeptr if c['rectangle']else struct.unpack('<I',struct.pack('<f',c['radius']))[0]
        addresses=(0x429bc0,0x42b1d0,0x42d9c0)if c['rectangle']else(0x42a1f0,0x42b750,0x42df00)
        if c['transition']:count=o.call((0x42a800,0x42bd90,0x42e3e0)[kind],args=(int(c['items']),int(c['respect'])),ecx=obj,budget=1000000)
        else:count=o.call(addresses[kind],args=(center,arg,int(c['items']),int(c['respect'])),ecx=obj,budget=1000000)
        nodecount=o.unpack(obj+0x470,'i')[0]if kind==2 else 0
        values=[count,*o.unpack(obj+0x50,'3f'),o.unpack(obj+0x6c,'f')[0],o.unpack(obj+0x78,'f')[0],o.unpack(obj+0x7c,'B')[0],nodecount if kind==2 else o.unpack(obj+(0x464 if kind==0 else 0x474),'f')[0],len(events)//5,len(packets)//11,o.unpack(obj+0xc,'i')[0]]
        if kind==2:
            for i in range(nodecount):values.extend(o.unpack(nodes+i*20,'5f'))
        values.extend(events);values.extend(packets);expected.append(values)
    with tempfile.TemporaryDirectory(prefix='th12-laser-area-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(cases[i],left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=5e-5),(cases[i],k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),max_absolute_error=maximum,runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/laser_area.lua').read_bytes()).hexdigest(),scope='三family圆形/矩形消除及Transition、保护门、分割、保留节点及道具/特效/派生包；分配器/ANM绑定和发布/道具工厂为捕获边界。不含动画、整场景或游戏内验收。')
    (ROOT/'tools/official-six/verification-th12-laser-area.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12激光区域消除',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
