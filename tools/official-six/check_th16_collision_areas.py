#!/usr/bin/env python3
"""TH16圆形/旋转矩形及两个旋转矩形的完整原始碰撞函数。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM0,UC_X86_REG_XMM1,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/collision_geometry.lua')
for _,c in ipairs(dofile(arg[1]))do print((c.kind==0 and C.circle_rect or C.rect_rect)(unpack(c.args)))end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);cases=[];expected=[]
    for kind in(0,1):
        for n in range(8192):
            values=[f((n%17-8)*1.25),f(128+(n%13)*.25),(0,2,16,64,384)[n%5],(0,2,16,32,128)[n//5%5],f((n%23-11)*.197),f((n%31-15)*3.125),f(128+(n%41-20)*1.75)]
            values +=[(0,1,4,16,64,128)[n%6]]if kind==0 else[(0,1,8,32,128)[n%5],(0,2,12,64,256)[n//7%5],f((n%19-9)*.139)]
            for reg,value in zip((UC_X86_REG_XMM0,UC_X86_REG_XMM1,UC_X86_REG_XMM2,UC_X86_REG_XMM3),values):o.uc.reg_write(reg,bits(value))
            result=o.call(0x403d30 if kind==0 else 0x4049c0,args=tuple(bits(n)for n in values[4:]));cases.append(dict(kind=kind,args=values));expected.append(result)
    with tempfile.TemporaryDirectory(prefix='th16-area-geometry-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):assert int(line)==want,(n,cases[n],line,want)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=0,scope='完整403D30/4049C0，无外部桩；旋转、圆边/圆角、含零尺寸的矩形、包围圆与角点/边相交。LTCG前四float为XMM0..3，其余在栈；不含玩家/敌机状态或原生画面。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/collision_geometry.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-collision-areas.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16两种面积碰撞通过',len(cases),'组，差0')
if __name__=='__main__':main()
