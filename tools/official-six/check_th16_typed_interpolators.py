#!/usr/bin/env python3
"""原始TH16整数/整数三维/角度插值器的完整状态及返回值对照。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
FIELDS=('initial','goal','bezier_1','bezier_2','current')
LUA=r'''
local S=dofile('mod/GAME/original/16/interpolation_typed.lua')
for _,c in ipairs(dofile(arg[1]))do
 local i=S.new(c.kind,c.dimension);S.start(i,c.duration,c.mode,c.initial,c.goal)
 i.bezier_1,i.bezier_2=c.bezier_1,c.bezier_2;i.time.fraction=.25;i.time.speed_index=7
 for frame=1,20 do
  local value=S.step(i,c.scale);local out={}
  for _,name in ipairs({'initial','goal','bezier_1','bezier_2','current'})do for _,x in ipairs(i[name])do out[#out+1]=x end end
  for _,name in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=i.time[name]end
  out[#out+1]=i.duration;out[#out+1]=i.mode;for _,x in ipairs(value)do out[#out+1]=x end
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);state,out=o.scratch,o.scratch+0x1000
    cases=[];expected=[]
    for (kind,dim,address),mode,duration,scale in itertools.product((('integer',1,0x4643b0),('integer',3,0x464590),('angle',1,0x464080)),range(32),(-7,0,1,9),(0,.5,.99,.995,1,1.01,1.5)):
        c=dict(kind=kind,dimension=dim,mode=mode,duration=duration,scale=scale,
            initial=[3.0999999046325684]if kind=='angle'else[2147483632,-3,123][:dim],
            goal=[-3.0999999046325684]if kind=='angle'else[78,7,-78][:dim],
            bezier_1=[-.25]if kind=='angle'else[-2,4,-16][:dim],bezier_2=[.5]if kind=='angle'else[5,-1,3][:dim])
        cases.append(c);fmt='f'if kind=='angle'else'i';values=[x for field in FIELDS for x in c.get(field,[0]*dim)]
        o.pack(state,fmt*len(values),*values);timer=state+dim*20;o.pack(timer,'iifIIii',-1,0,.25,7,1,duration,mode);o.pack(0x4a5788,'f',scale)
        for frame in range(20):
            returned=o.call(address,[]if kind=='integer'and dim==1 else[out],ecx=state)
            if kind=='integer'and dim==1:value=(returned if returned<0x80000000 else returned-0x100000000,)
            else:value=o.unpack(out,fmt*dim)
            expected.append([*o.unpack(state,fmt*(dim*5)),*o.unpack(timer,'iifIIii'),*value])
    with tempfile.TemporaryDirectory(prefix='th16-typed-interpolators-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        c=cases[n//20];dim=c['dimension'];got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(want,got)):
            integer=(dim*5<=field<dim*5+7 and field!=dim*5+2)or(c['kind']=='integer'and(field<dim*5 or field>=dim*5+7))
            maximum=max(maximum,abs(x-y));assert(x==y if integer else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(c,n%20,field,x,y)
    files=('mod/GAME/original/16/interpolation_typed.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='原始4643B0/464590/464080；整数、整数三维与角度，32模式、七倍率、零/负/正时长、int溢出与逐项取整、短弧及角度Hermite；非整ANM/游戏验收。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-typed-interpolators.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 整数/角度插值原EXE对照通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
