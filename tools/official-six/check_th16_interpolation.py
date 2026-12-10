#!/usr/bin/env python3
"""执行原始TH16 4033F0，比较公共插值曲线和端点外输入。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local I=dofile('mod/GAME/original/16/interpolation.lua')
for _,c in ipairs(dofile(arg[1]))do print(string.format('%.17g',I.ease(c.mode,c.time,c.duration)))end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);wrapper=o.scratch;data=o.scratch+0x100;result=data+8
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    # 该LTCG函数接收ECX=mode、XMM1=time、XMM2=duration，返回XMM0。
    code=b'\xf3\x0f\x10\x0d'+struct.pack('<I',data)+b'\xf3\x0f\x10\x15'+struct.pack('<I',data+4)
    code+=b'\xe8'+struct.pack('<i',0x4033f0-(wrapper+len(code)+5))
    code+=b'\xf3\x0f\x11\x05'+struct.pack('<I',result)+b'\xc3';o.write(wrapper,code)
    cases=[];expected=[]
    for mode,duration,progress in itertools.product(range(-1,34),(-2,0,.5,1,3,17),(-4,-1,-.25,0,.001,.125,.25,.375,.499,.5,.501,.625,.75,.875,.999,1,1.25,2,4)):
        time=progress*duration if duration else progress
        cases.append(dict(mode=mode,time=time,duration=duration));o.pack(data,'2f',time,duration)
        o.call(wrapper,ecx=mode&0xffffffff);expected.append(o.unpack(result,'f')[0])
    with tempfile.TemporaryDirectory(prefix='th16-interpolation-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for c,want,line in zip(cases,expected,actual):
        got=float(line);maximum=max(maximum,abs(want-got));assert math.isclose(want,got,abs_tol=2e-6,rel_tol=2e-6),(c,want,got)
    files=('mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
        scope='原始4033F0公共曲线，0..31、未知编号、零/负时长、端点外进度；7/8/17在本函数为线性分发，不代表其有状态速度/加速度/Hermite插值器已实现。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-interpolation.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 公共插值曲线通过',len(cases),'组，最大差值',maximum)
if __name__=='__main__':main()
