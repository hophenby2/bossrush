#!/usr/bin/env python3
"""TH16原始有限线段/无限直线交点，含共线和未命中保留值。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/collision_geometry.lua')
for _,c in ipairs(dofile(arg[1]))do
 local p,result;if c.mode==0 then p,result=C.segment(unpack(c.args))else p,result=C.line(unpack(c.args))end
 print(string.format('%d %.17g %.17g',result,p.x,p.y))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);out=o.scratch;cases=[];expected=[]
    def run(mode,args):
        o.pack(out,'2f',12.25,-8.5)
        if mode==0:
            values=args[:-1];o.uc.reg_write(UC_X86_REG_XMM2,bits(values[0]));o.uc.reg_write(UC_X86_REG_XMM3,bits(values[1]));result=o.call(0x403ec0,args=tuple(bits(v)for v in values[2:]),ecx=out,edx=out+4)
        else:
            x,y,angle,pos,other=args;o.uc.reg_write(UC_X86_REG_XMM2,bits(x));o.uc.reg_write(UC_X86_REG_XMM3,bits(y));result=o.call(0x404220,args=(bits(angle),bits(pos['x']),bits(pos['y']),bits(other)),ecx=out,edx=out+4)
        cases.append(dict(mode=mode,args=args));expected.append((result,*o.unpack(out,'2f')))
    segments=((-192,0,192,0),(-192,448,192,448),(-192,-192,-192,640),(192,-192,192,640),(0,0,32,32),(32,32,0,0),(0,32,0,0),(0,0,.005,32))
    for s,t in itertools.product(segments,repeat=2):run(0,[*s,*t,dict(x=12.25,y=-8.5)])
    for angle,other,x,y in itertools.product((0,math.pi/2,math.pi,-.7,7.4),(0,math.pi/2,math.pi,.001,.7,-7.4),(-192,0,32),(0,128,448)):
        run(1,[x,y,f(angle),dict(x=12.25,y=-8.5),f(other)])
    with tempfile.TemporaryDirectory(prefix='th16-collision-geometry-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()))
        for field,(x,y)in enumerate(zip(got,want)):
            if math.isnan(y):assert math.isnan(x);continue
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,scope='完整403EC0/404220，无外部桩；垂直/倾斜/反向/相交/共线/平行及失败输出，激光反射/擦弹使用的2D交点，不含玩家接触判定。',code_sha256={'collision_geometry.lua':hashlib.sha256((ROOT/'mod/GAME/original/16/collision_geometry.lua').read_bytes()).hexdigest()})
    (ROOT/'tools/official-six/verification-th16-collision-geometry.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16交点原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
