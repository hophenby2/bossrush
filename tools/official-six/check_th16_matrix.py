#!/usr/bin/env python3
"""直接执行用户本机D3DX9_43的矩阵及投影，不把数学实现替换成参考桩。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from d3dx_oracle import D3DXLibrary
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/16/matrix.lua')
for _,c in ipairs(dofile(arg[1]))do
 local view=M.look_at(c.eye,c.at,c.up);local projection=M.perspective(c.fov,c.aspect,c.near,c.far)
 local world=M.multiply(M.rotation(c.axis,c.angle),M.translation(unpack(c.offset)))
 local out={};for _,v in ipairs({view,projection,world,M.project(c.point,c.viewport,projection,view,world)})do for _,x in ipairs(v)do out[#out+1]=x end end
 for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--d3dx',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);library=D3DXLibrary(o,a.d3dx);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    base=o.scratch;view=base;projection=base+0x100;world=base+0x200;rotation=base+0x300;translation=base+0x400;eye=base+0x500;at=eye+16;up=at+16;pos=up+16;viewport=pos+16;out=viewport+32;cases=[];expected=[]
    for n in range(384):
        c=dict(eye=[f((n%17-8)*12.125),f((n%11-5)*9.375),f(-600+(n%23-11)*17.5)],at=[f((n%7-3)*16.125),f(300+(n%13-6)*13.25),f((n%19-9)*22.125)],up=[f((n%5-2)*.125),1,0],fov=f((.25,.52359879,1,1.5)[n%4]),aspect=f((384/448,4/3,1)[(n//4)%3]),near=30,far=8000,axis=n%3+1,angle=f((n%29-14)*.275),offset=[f((n%11-5)*.25),f((n%13-6)*11.125),f((n%17-8)*8.5)],point=[f((n%7-3)*12.25),f((n%19-9)*7.125),f((n%23-11)*3.25)],viewport=[32,16,384,448,0,1]);cases.append(c)
        for address,values in((eye,c['eye']),(at,c['at']),(up,c['up']),(pos,c['point'])):o.pack(address,'3f',*values)
        o.pack(viewport,'4I2f',*c['viewport'])
        o.call(library.exports['D3DXMatrixLookAtLH'],args=(view,eye,at,up),budget=200000)
        o.call(library.exports['D3DXMatrixPerspectiveFovLH'],args=(projection,*map(bits,(c['fov'],c['aspect'],c['near'],c['far']))))
        o.call(library.exports['D3DXMatrixRotation'+'XYZ'[c['axis']-1]],args=(rotation,bits(c['angle'])))
        o.call(library.exports['D3DXMatrixTranslation'],args=(translation,*map(bits,c['offset'])))
        o.call(library.exports['D3DXMatrixMultiply'],args=(world,rotation,translation))
        o.call(library.exports['D3DXVec3Project'],args=(out,pos,viewport,projection,view,world))
        expected.append([*o.unpack(view,'16f'),*o.unpack(projection,'16f'),*o.unpack(world,'16f'),*o.unpack(out,'3f')])
    with tempfile.TemporaryDirectory(prefix='th16-matrix-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0;fields=[0]*51
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));fields[field]=max(fields[field],abs(x-y));assert math.isclose(x,y,abs_tol=3e-4,rel_tol=2e-6),(n,field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],d3dx_sha256=library.sha256,cases=len(cases),max_absolute_error=maximum,max_by_field=fields,windows_calls=library.calls,
        scope='真实d3dx9_43.dll的LookAtLH/PerspectiveFovLH/三轴旋转/平移/矩阵乘法/Vec3Project；SEH、Windows6.1/SSE2能力、缺失调试注册表及CRT分配/字节复制为明确环境边界，不替换数学，不含GPU或完整游戏。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/matrix.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-matrix.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16三维矩阵原始D3DX对照通过',len(cases),'组，最大差',maximum);print('字段最大差',fields)
if __name__=='__main__':main()
