#!/usr/bin/env python3
"""直接核对TH16原始二维四角与父链坐标/旋转，不通过GPU近似。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local G=dofile('mod/GAME/original/16/anm_geometry.lua')
for _,c in ipairs(dofile(arg[1]))do
 local nodes=c.nodes;for n,v in ipairs(nodes)do if n<c.depth then v.root=nodes[n+1];v.parent=nodes[n+1]end end
 local points=G.corners(nodes[1],c.context,c.rotated);local out={}
 for _,p in ipairs(points)do for _,x in ipairs(p)do out[#out+1]=x end end
 for _,v in ipairs(nodes)do for _,x in ipairs(v.rotation)do out[#out+1]=x end end
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    state,out=o.scratch,o.scratch+0x10000;cases=[];expected=[]
    for rotated,(ax,ay),resolution,origin,depth,scale,flags in itertools.product((False,True),itertools.product(range(3),repeat=2),range(5),range(4),(1,2,3),(.5,1,1.5),(0,0x800000,0x10000,0x810000)):
        c=dict(rotated=rotated,depth=depth,context=dict(screen_scale=scale,game_origin=[320,16],hud_origin=[300,24]),nodes=[])
        o.pack(0x4d9d34,'f',scale);o.pack(0x4d9d48,'4i',300,24,320,16)
        for n in range(3):
            v=dict(flags_lo=(ax<<21)|(ay<<23),flags_hi=(resolution<<20)|(origin<<18)|flags,
                entity_pos=[.25,1.75,.5],pos=[12.125,-24.75,2],pos_2=[.125,-.25,.125],rotation=[.25,-.5,7.25*(n+1)],
                scale=[-.75,1.25],scale_2=[.5,1.5],sprite_size=[48,24],anchor_offset=[2.25,-1.75])
            c['nodes'].append(v);at=state+n*0x1000;o.write(at,bytes(0x5fc))
            o.pack(at+0x530,'2I',v['flags_lo'],v['flags_hi']);o.pack(at+0x5e0,'3f',*v['entity_pos']);o.pack(at+0x2c,'6f',*v['pos'],*v['rotation'])
            o.pack(at+0x4e0,'3f',*v['pos_2']);o.pack(at+0x50,'4f',*v['scale'],*v['scale_2']);o.pack(at+0x70,'2f',*v['sprite_size']);o.pack(at+0x80,'2f',*v['anchor_offset'])
            if n+1<depth:o.pack(at+0x5ac,'2I',at+0x1000,at+0x1000)
        cases.append(c);o.call(0x4660b0 if rotated else 0x465c40,args=(state,out,out+12,out+24,out+36))
        expected.append([*o.unpack(out,'12f'),*(x for n in range(3)for x in o.unpack(state+n*0x1000+0x38,'3f'))])
    with tempfile.TemporaryDirectory(prefix='th16-anm-geometry-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return {\n'+',\n'.join('(function()return '+lua(c)+' end)()'for c in cases)+'\n}');(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,field,x,y,cases[n])
    files=('mod/GAME/original/16/anm_geometry.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
        scope='原始465C40/4660B0及406A70/406C40/464DD0；旋转/不旋转、9锚点、5分辨率模式、4原点、3层父链、三尺度、独立与父旋转标志，含自身角度回写；不含3D、着色/像素/整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-anm-geometry.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 ANM二维几何原EXE对照通过',len(cases),'组，最大差值',maximum)
if __name__=='__main__':main()
