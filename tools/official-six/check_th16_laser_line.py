#!/usr/bin/env python3
"""TH16完整432F40/431FE0：直线激光逐帧增长、EX、移动及出屏。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local L=dofile('mod/GAME/original/16/laser_line.lua')
local P=dofile('mod/GAME/original/16/laser_packets.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local calls=0;local l=L.new({contact=function()return 0 end,visuals={tick=function()calls=calls+1 end}})
 l.inner=ffi.new(P.types[0]);local p=l.inner;p.laser_new_arg_1,p.laser_new_arg_2,p.laser_new_arg_3=c.initial,c.target,c.limit;p.shot_transform_sfx=-1
 for i,e in ipairs(c.ex)do for k,v in pairs(e)do p.ex[i-1][k]=v end end
 l.state,l.kind,l.position,l.tip_offset,l.angle,l.hit_length,l.width,l.length,l.start_offset,l.id=2,0,{x=c.x,y=c.y,z=.25},
  {x=c.vx,y=c.vy,z=0},c.angle,c.initial,12,c.speed,c.initial>c.target and .01 or 0,123
 T.reset(l.graze_timer);T.reset(l.segment_timer);T.set(l.offscreen_grace,30);T.set(l.timer_5b4,3)
 for n=1,64 do
  local result=L.tick(l,c.scale);local out={result,l.state,l.kind,l.position.x,l.position.y,l.position.z,l.tip_offset.x,l.tip_offset.y,l.tip_offset.z,
   l.angle,l.hit_length,l.width,l.length,l.start_offset,l.id,l.ex_index,l.ex_flags%4294967296,l.invuln,calls}
  for _,t in ipairs({l.graze_timer,l.segment_timer,l.offscreen_grace,l.timer_5b4})do
   for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end
  end
  for i=0,6 do local s=l.states[i]
   for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=s.timer[k]end
   for _,v in ipairs(s.floats)do out[#out+1]=v end;for _,k in ipairs({'x','y','z'})do out[#out+1]=s.vector[k]end
   for _,v in ipairs(s.ints)do out[#out+1]=v end
  end
  for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '));if result~=0 then break end
 end
end
'''
def f(v):return struct.unpack('<f',struct.pack('<f',v))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    at=o.scratch;manager=o.scratch+0x10000;loaded=manager+0x1000;sprites=loaded+0x1000
    o.pack(0x4c0f48,'I',manager-0x184f4f0);o.pack(manager,'I',loaded);o.pack(loaded+0x11c,'I',sprites);o.pack(sprites+0x34,'2f',32,16)
    state={}
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x45f980:state['runs']+=1;count=0
        elif address==0x433510:count=1
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for p in (0x45f980,0x433510):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=p,end=p)
    transforms=[[],[dict(type=4,r=.125,s=-999,a=13)],[dict(type=8,r=.25,s=.1,a=10)],
      [dict(type=16,r=.5,s=2.5,a=8,b=3,c=0)],[dict(type=16,r=-.25,s=-999,a=4,b=2,c=1)],
      [dict(type=1),dict(type=128,a=15,slot=1)],[dict(type=4096,a=8)],
      [dict(type=128,a=8),dict(type=256,a=18),dict(type=32768,a=987),dict(type=0x80000000,a=9),dict(type=4,r=-.125,s=1.5,a=8)],
      [dict(type=0x80000000,a=0),dict(type=0x80000000,a=-1),dict(type=1024)],
      [dict(type=0x8000000,a=0),dict(type=0x20000000,r=8),dict(type=5,a=-999),dict(type=0x7fffffff),dict(type=128,a=7)]]
    cases=[];expected=[];owners=[]
    for mode,scale,shape in itertools.product(range(len(transforms)),(0,.5,.995,1,1.5),range(3)):
        angle=f((shape-1)*1.25);speed=f(3.125);initial,target,limit=((0,72,210),(96,48,0),(24,24,120))[shape]
        c=dict(ex=transforms[mode],scale=scale,initial=initial,target=target,limit=limit,x=f(18.5),y=f(64.25),angle=angle,speed=speed,vx=f(math.cos(angle)*speed),vy=f(math.sin(angle)*speed));cases.append(c)
        o.write(at,bytes(0x1b20));o.pack(at,'I',0x492424);o.pack(at+0x10,'2i',2,0);o.pack(at+0x54,'3f',c['x'],c['y'],.25);o.pack(at+0x60,'3f',c['vx'],c['vy'],0)
        o.pack(at+0x6c,'5f',angle,initial,12,speed,f(.01)if initial>target else 0);o.pack(at+0x80,'i',123)
        o.pack(at+0x5d4+0x10,'3f',target,initial,limit);o.pack(at+0x5d4+0x354,'i',-1)
        for i,e in enumerate(c['ex']):
            p=at+0x5d4+0x38+i*0x2c;o.pack(p,'4f4iIiI',*(e.get(k,0)for k in ('r','s','m','n','a','b','c','d','type','slot','string_id')))
        for off,value in ((0x2c,0),(0x40,0),(0x5a0,30),(0x5b4,3)):o.pack(at+off,'iifII',value-1,value,value,0,1)
        o.pack(0x4a5788,'f',scale);state={'runs':0}
        for frame in range(1,65):
            before=state['runs'];result=o.call(0x432f40,ecx=at,budget=1000000)
            # 动画回调计数以一次三VM更新为单位；原点VM只在start_offset为零时运行。
            runs=state['runs']-before
            if result==0:assert runs==(3 if o.unpack(at+0x7c,'f')[0]==0 else 2),runs
            out=[result,*o.unpack(at+0x10,'2i'),*o.unpack(at+0x54,'11f'),o.unpack(at+0x80,'i')[0],*o.unpack(at+0x594,'2I'),o.unpack(at+0x5c8,'i')[0],sum(1 for _ in ())]
            # Lua宿主只记录完整一次视觉推进，早返回不推进。
            state['visual_ticks']=state.get('visual_ticks',0)+(result==0);out[-1]=state['visual_ticks']
            for off in (0x2c,0x40,0x5a0,0x5b4):out.extend(o.unpack(at+off,'iifII'))
            for i in range(7):out.extend(o.unpack(at+0x84+i*0x48,'iifII8f5i'))
            expected.append(out);owners.append((len(cases)-1,frame))
            if result:break
    with tempfile.TemporaryDirectory(prefix='th16-line-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for index,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(owners[index],field,x,y)
    files=('laser_line.lua','laser_packets.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
      scope='完整432F40/431FE0及原虚函数；十类EX序列（含原default的无参数推进）、五倍率、三种增长/收缩/出屏形状，七组EX全部字段和时钟。ANM.run与玩家接触为显式边界；不含创建动画、弹派生、反射、消除切分和像素。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-laser-line.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16直线激光原EXE逐帧通过',len(cases),'组',len(actual),'帧，最大差',maximum)
if __name__=='__main__':main()
