#!/usr/bin/env python3
"""执行TH16原始标量、二维/径向及三维插值器，比较返回值和完整状态。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM0
ROOT=Path(__file__).resolve().parents[2]
FIELDS=('initial','goal','bezier_1','bezier_2','current')
LUA=r'''
local I=dofile('mod/GAME/original/16/interpolation.lua')
for _,c in ipairs(dofile(arg[1]))do
 local i=I.new(c.dimension);I.start(i,c.duration,c.mode,c.initial,c.goal)
 for n=1,c.dimension do i.bezier_1[n]=c.bezier_1[n];i.bezier_2[n]=c.bezier_2[n]end
 i.time.fraction=.25;i.time.speed_index=7
 for frame=1,20 do
  local value=I.step(i,c.scale);local out={}
  for _,name in ipairs({'initial','goal','bezier_1','bezier_2','current'})do
   for _,x in ipairs(i[name])do out[#out+1]=x end
  end
  for _,name in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=i.time[name]end
  out[#out+1]=i.duration;out[#out+1]=i.mode
  for _,x in ipairs(value)do out[#out+1]=x end
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);state,out=o.scratch,o.scratch+0x1000
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    cases=[];expected=[]
    functions=((1,0x4171c0),(2,0x463d40),(2,0x425570),(3,0x406e10))
    for (dim,address),mode,duration,scale in itertools.product(functions,range(32),(-7,0,1,9),(0,.5,.99,.995,1,1.01,1.5)):
        c=dict(dimension=dim,address=address,mode=mode,duration=duration,scale=scale,
            initial=[.25,-3.5,123.125][:dim],goal=[12.5,.75,-78][:dim],
            bezier_1=[-2.25,4.5,-16][:dim],bezier_2=[.5,-1.25,3.75][:dim])
        cases.append(c)
        values=[n for field in FIELDS for n in(c[field]if field in c else[0]*dim)]
        o.pack(state,'f'*len(values),*values);timer=state+dim*20
        o.pack(timer,'iifIIii',-1,0,.25,7,1,duration,mode);o.pack(0x4a5788,'f',scale)
        for frame in range(20):
            o.call(address,[]if dim==1 else[out],ecx=state)
            value=struct.unpack('<f',struct.pack('<I',o.uc.reg_read(UC_X86_REG_XMM0)&0xffffffff))if dim==1 else o.unpack(out,'f'*dim)
            expected.append([*o.unpack(state,'f'*(dim*5)),*o.unpack(timer,'iifIIii'),*value])
    with tempfile.TemporaryDirectory(prefix='th16-interpolators-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        c=cases[n//20];dim=c['dimension'];got=list(map(float,line.split()));assert len(got)==len(want),(n,len(got),len(want))
        for field,(x,y)in enumerate(zip(want,got)):
            integer=dim*5<=field<dim*5+7 and field!=dim*5+2
            maximum=max(maximum,abs(x-y))
            assert(x==y if integer else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(c,n%20,field,want,got)
    files=('mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='原始4171C0/463D40/425570/406E10，标量/二维/径向/三维、32模式、七倍率、零/负/正时长、返回值与完整状态；含7/17无限运动及8 Hermite。不是角度/整数/分轴插值器或完整敌机。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-interpolators.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 有状态插值器通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
