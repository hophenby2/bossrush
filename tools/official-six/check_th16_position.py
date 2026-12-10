#!/usr/bin/env python3
"""直接执行原始TH16 PosVel速度更新及位置更新，逐帧比较五种模式与取整。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local P=dofile('mod/GAME/original/16/position.lua')
local ffi=require('ffi')
for _,c in ipairs(dofile(arg[1]))do
 local p=P.new();local words=ffi.cast('float*',p)
 for i,value in ipairs(c.values)do words[i-1]=value end
 p.flags=0xabc0+c.mode
 for frame=1,60 do
  P.secondary(p,c.scale);P.step(p,c.scale,c.from_center)
  local out={};for i=0,15 do out[#out+1]=string.format('%.17g',tonumber(words[i]))end
  out[#out+1]=tostring(tonumber(p.flags));print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);state=o.scratch
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    cases=[];expected=[]
    for mode,scale,variant,center in itertools.product(range(5),(0,.5,.995,1,1.5,2),range(3),(False,True)):
        angle=(-7,.25,7)[variant]
        values=[(-.001,-16.125,12.5)[variant],-20.125,.25,31.25,126.5,.75,
                (0,.25,2.5)[variant],angle,32,(-.125,.25,.75)[variant],angle*.5,(-.75,.5,1.25)[variant],angle,.25,2,.75]
        cases.append(dict(mode=mode,scale=scale,from_center=center,values=values))
        o.pack(state,'16fI',*values,0xabc0+mode);o.pack(0x4a5788,'f',scale)
        for frame in range(60):
            o.call(0x402ff0,ecx=state);o.call(0x4033d0 if center else 0x403110,ecx=state)
            expected.append(o.unpack(state,'16fI'))
    with tempfile.TemporaryDirectory(prefix='th16-position-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==17
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y))
            assert (x==y if field==16 else math.isclose(x,y,rel_tol=2e-6,abs_tol=2e-6)),(cases[n//60],n%60,field,want,got)
    files=('mod/GAME/original/16/position.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='原始402FF0/403110/4033D0；五种PosVel、六倍率、负坐标、径向/椭圆/波形、中心重置及逐帧1/100像素向下取整；不含敌机插值/指令、场地边界或游戏绘制。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-position.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 五种位置运动通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
