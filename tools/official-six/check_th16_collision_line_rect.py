#!/usr/bin/env python3
"""TH16原始404600：直线与旋转矩形的近远交点，含原作角度门。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/collision_geometry.lua')
for _,c in ipairs(dofile(arg[1]))do local a,b,ok=C.line_rect(c.pos,c.line,c.x,c.y,c.w,c.h,c.angle)
 local out={ok,a and a.x or 12.25,a and a.y or -8.5,b and b.x or 3.75,b and b.y or -7.25};for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);near=o.scratch;far=near+16;pos=far+16;cases=[];expected=[]
    for n in range(2048):
        c=dict(pos=dict(x=f((n%17-8)*3.125),y=f(128+(n%19-9)*2.5),z=.25),line=(0,f(math.pi/2),f(-math.pi/2),f(.7),f(-1.7))[n%5],x=f((n%13-6)*4.25),y=f(128+(n%11-5)*4.5),w=(0,8,32,192)[n%4],h=(0,4,16,64)[n//4%4],angle=f((n%23-11)*.137));cases.append(c)
        o.pack(near,'2f',12.25,-8.5);o.pack(far,'2f',3.75,-7.25);o.pack(pos,'3f',*c['pos'].values());o.uc.reg_write(UC_X86_REG_XMM3,bits(c['line']));result=o.call(0x404600,args=(pos,*[bits(c[k])for k in('x','y','w','h','angle')]),ecx=near,edx=far);expected.append([result,*o.unpack(near,'2f'),*o.unpack(far,'2f')])
    with tempfile.TemporaryDirectory(prefix='th16-line-rect-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()))
        for field,(x,y)in enumerate(zip(got,want)):
            if math.isnan(y):assert math.isnan(x),(n,field,x,y);continue
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(n,cases[n],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,scope='完整404600/403EC0，无外部桩；零/垂直/倾斜直线、零尺寸/旋转矩形、失败输出及近远点顺序；保留用直线角门控矩形旋转的原作行为。不含激光命中回调或原生画面。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/collision_geometry.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-collision-line-rect.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16直线/矩形交点通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
