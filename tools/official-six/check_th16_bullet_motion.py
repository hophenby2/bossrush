#!/usr/bin/env python3
"""原始TH16 run_ex初始化及独立运动函数的逐帧差分，不替换游戏函数。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EIP,UC_X86_REG_ESP,UC_X86_REG_EAX
ROOT=Path(__file__).resolve().parents[2]
NATIVE={1:0x414ec0,4:0x414fb0,8:0x4153e0,16:0x415570,64:0x415bb0,
        256:0x4162d0,4096:0x415d80,0x20000:0x415f90,0x80000:0x4161f0,0x200000:0x4151e0}
OPS=(*NATIVE,128,0x40000,0x400000,0x800000,0x4000000,0x80000000)
LUA=r'''
local M=dofile('mod/GAME/original/16/bullet_motion.lua');local G=dofile('mod/GAME/original/16/emitters.lua')
local R=dofile('mod/GAME/original/16/random.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
local ffi,bit=require('ffi'),require('bit');local f=V.f32
local function u(x)return x<0 and x+4294967296 or x end
local function dump(b,r,result)
 local out={result,b.x,b.y,b.z,b.vx,b.vy,b.vz,b.speed,b.angle,u(b.ex_flags),u(b.flags),b.invuln}
 for j=0,13 do local p=b.patterns[j];local t=p.timer
  for _,v in ipairs({t.previous,t.current,t.fraction,t.speed_index,t.control})do out[#out+1]=v end
  for n=0,4 do out[#out+1]=tonumber(p.floats[n])end
  for _,axis in ipairs({'x','y','z'})do out[#out+1]=tonumber(p.vector[axis])end
  for n=0,4 do out[#out+1]=tonumber(p.ints[n])end
 end
 for _,i in ipairs({b.ex_move_i,b.scale_i})do
  for _,field in ipairs({'initial','goal','bezier_1','bezier_2','current'})do for _,x in ipairs(i[field])do out[#out+1]=x end end
  local t=i.time;for _,x in ipairs({t.previous,t.current,t.fraction,t.speed_index,t.control,i.duration,i.mode})do out[#out+1]=x end
 end
 out[#out+1]=r.seed;out[#out+1]=r.calls
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
for _,c in ipairs(dofile(arg[1]))do
 local r=R.new(c.seed,0xfffffff0);local angle=f(.7)
 local b=M.new({x=c.x,y=c.y,z=f(.1),vx=f(math.cos(angle)*2),vy=f(math.sin(angle)*2),vz=0,speed=2,angle=angle,sound=-1},
  {random=r,aim=function(p)return f(math.atan2(f(400-p.y),f(-p.x)))end,bounce_size=function()return c.bounce end,sprite_size=function()return 16,24 end})
 b.patterns[12].floats[1],b.patterns[12].floats[2],b.patterns[12].floats[3],b.patterns[12].floats[4]=-.25,12,200,.1
 local command=ffi.new(G.Record).ex[0];for k,v in pairs(c.command)do command[k]=v end
 assert(M.apply(b,command));dump(b,r,-1)
 for frame=1,24 do
  local result=0;if c.native and bit.band(b.ex_flags,c.command.type)~=0 then result=M.component(b,c.command.type,c.scale)end
  dump(b,r,result)
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    b=o.scratch;o.pack(0x4a6ef8,'I',b+0x10000);o.pack(b+0x10610,'3f',0,400,0)
    o.pack(0x4a6dac,'I',b+0x20000);o.pack(0x4c0f48,'I',0x5000000);o.uc.mem_map(0x684f000,4096)
    o.pack(0x684f4f0,'I',b+0x30000);o.pack(b+0x3011c,'I',b+0x40000);o.pack(b+0x40034,'2f',24,16);o.pack(0x4c10b6,'B',0)
    # 未装载Windows DLL；只接D3DXVec2Normalize外部API，不替换游戏代码。
    # 本检查覆盖该API返回后的原始方向判定，不验证微软DLL内部舍入。
    normalize=o.returned+0x100;o.write(normalize,b'\xc2\x08\x00');o.pack(0x48b29c,'I',normalize)
    def normalize_vector(uc,address,size,user):
        dst,src=o.unpack(uc.reg_read(UC_X86_REG_ESP)+4,'2I');x,y=o.unpack(src,'2f');length=math.hypot(x,y)
        o.pack(dst,'2f',x/length if length else 0,y/length if length else 0);uc.reg_write(UC_X86_REG_EAX,dst)
    o.uc.hook_add(UC_HOOK_CODE,normalize_vector,begin=normalize,end=normalize)
    cases=[];expected=[];kinds=[]
    def snapshot(result):
        row=[result,*o.unpack(b+0xc20,'8f'),*o.unpack(b+0xc68,'I'),o.unpack(b+0x20,'I')[0],o.unpack(b+0x24,'i')[0]]
        k=['i']+list('f'*8+'IIi')
        for n in range(14):row.extend(o.unpack(b+0xfa0+n*0x48,'iifII8f5i'));k.extend('iifII'+'f'*8+'i'*5)
        for offset,dim in((0x1394,3),(0x13ec,1)):
            row.extend(o.unpack(b+offset,'f'*(dim*5)+'iifIIii'));k.extend('f'*(dim*5)+'iifIIii')
        row.extend([o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0]]);k.extend('II');expected.append(row);return k
    for op,scale,n in itertools.product(OPS,(.5,1,1.5),range(8)):
        x,y=((12.5,128),(-193,-1),(193,449),(0,500))[n%4]
        command=dict(type=op,slot=1,r=(.03125,-1000000,1000000,-.125)[n%4],s=(.125,-1000000,1000000,1.25)[n%4],m=.25,n=.5,a=3,b=15,c=n,d=0)
        if op==64:command.update(r=1.25,s=256,m=320,b=(15,31,47,63)[n%4])
        if op==4096:command.update(a=2,b=15)
        if op==0x20000:command.update(r=24,s=160,a=9,b=(0,1,7,8,17,25,0x101,0x108)[n])
        if op==0x400000:command.update(r=.5,s=2,a=9,b=n)
        c=dict(x=x,y=y,scale=scale,command=command,seed=(0,1,65535,0x9630)[n%4],bounce=([0,0],[320,400],[320,0],[0,400])[n%4],native=op in NATIVE)
        cases.append(c);o.write(b,bytes(0x1500));theta=struct.unpack('<f',struct.pack('<f',.7))[0]
        o.pack(b+0xc20,'8f',x,y,.1,math.cos(theta)*2,math.sin(theta)*2,0,2,theta);o.pack(b+0xc80,'i',-1)
        o.pack(b+0x1318,'4f',-.25,12,200,.1);o.pack(b+0x20048,'2f',*c['bounce'])
        o.pack(0x4a6d88,'HHI',c['seed'],0,0xfffffff0);o.pack(0x4a5788,'f',scale)
        o.pack(b+0xc88,'4f4iIiI',command['r'],command['s'],command['m'],command['n'],command['a'],command['b'],command['c'],command['d'],op,1,0)
        o.call(0x413860,ecx=b);kinds=snapshot(-1)
        for frame in range(24):
            try:snapshot(o.call(NATIVE[op],ecx=b)if op in NATIVE and o.unpack(b+0xc68,'I')[0]&op else 0)
            except Exception as error:raise RuntimeError((hex(op),scale,n,frame,hex(o.uc.reg_read(UC_X86_REG_EIP))))from error
    with tempfile.TemporaryDirectory(prefix='th16-bullet-motion-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y,kind)in enumerate(zip(want,got,kinds)):
            maximum=max(maximum,abs(x-y));assert(x==y if kind!='f'else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(n//25,cases[n//25],n%25,field,x,y)
    files=('mod/GAME/original/16/bullet_motion.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/random.lua','mod/GAME/original/11/random.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=len(actual),max_absolute_error=maximum,
        scope='原始413860初始化、10个独立step_ex函数、16种变换和14槽状态；三倍率、哨兵、8种转向、反弹覆盖矩形、出屏朝向和插值。仅D3DXVec2Normalize外部DLL API由便携数学夹具提供，不验证微软DLL内部舍入；非整池/ANM/碰撞/游戏验收。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-bullet-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 子弹运动原EXE对照通过',len(cases),'组、',len(actual),'份状态，最大差值',maximum)
if __name__=='__main__':main()
