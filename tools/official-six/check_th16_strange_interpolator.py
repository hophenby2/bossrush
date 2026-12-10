#!/usr/bin/env python3
"""直接执行TH16分轴插值器，验证混合模式和以三维模式决定的结束返回。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
FIELDS=('current','initial','goal','bezier_1','bezier_2')
LUA=r'''
local I=dofile('mod/GAME/original/16/interpolation.lua')
for _,c in ipairs(dofile(arg[1]))do
 local i=I.new_strange();I.start(i,c.duration,c.mode,c.initial,c.goal)
 i.axis_flags=c.flags;i.methods_1d=c.axes
 for n=1,3 do i.bezier_1[n]=c.bezier_1[n];i.bezier_2[n]=c.bezier_2[n]end
 i.time.fraction=.25;i.time.speed_index=7
 for frame=1,20 do
  local result=I.step_strange(i,c.scale);local out={}
  for _,name in ipairs({'current','initial','goal','bezier_1','bezier_2'})do for _,x in ipairs(i[name])do out[#out+1]=x end end
  for _,name in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=i.time[name]end
  out[#out+1]=i.duration;for _,m in ipairs(i.methods_1d)do out[#out+1]=m end
  out[#out+1]=i.mode;out[#out+1]=i.axis_flags;for _,x in ipairs(result)do out[#out+1]=x end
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
    for mode,axes,flag,duration,scale in itertools.product((0,7,8,17,22,31),((0,1,2),(7,8,17),(17,7,8),(8,17,7),(18,19,20),(21,25,31)),(0,1),(-5,0,1,9),(0,.5,.99,.995,1,1.01,1.5)):
        c=dict(mode=mode,axes=axes,flags=0xabc0+flag,duration=duration,scale=scale,initial=[.25,-3.5,123.125],goal=[12.5,.75,-78],bezier_1=[-2.25,4.5,-16],bezier_2=[.5,-1.25,3.75])
        cases.append(c);values=[x for field in FIELDS for x in c.get(field,[0,0,0])]
        o.pack(state,'15f',*values);o.pack(state+60,'iifIIi3iiI',-1,0,.25,7,1,duration,*axes,mode,c['flags'])
        o.pack(0x4a5788,'f',scale)
        for frame in range(20):
            o.call(0x4258b0,[out],ecx=state)
            expected.append([*o.unpack(state,'15f'),*o.unpack(state+60,'iifIIi3iiI'),*o.unpack(out,'3f')])
    with tempfile.TemporaryDirectory(prefix='th16-strange-interpolation-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y));integer=15<=field<26 and field!=17
            assert(x==y if integer else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(cases[n//20],n%20,field,want,got)
    files=('mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='原始4258B0分轴/三维切换、混合7/8/17与正弦/回退曲线，七倍率和零/负/正时长；完整状态及返回值，不含敌机指令。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-strange-interpolator.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 分轴插值器通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
