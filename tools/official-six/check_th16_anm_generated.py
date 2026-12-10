#!/usr/bin/env python3
"""TH16真实4632F0：环、两弧、三维圆柱/环带的全部生成顶点。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local G=dofile('mod/GAME/original/16/anm_generated.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v=c.v;v.vars={[10000]=c.count,[10001]=3,[10004]=2.5,[10005]=12.25,[10006]=32.5,[10007]=.75}
 v.parent=c.parent and c.p or nil;v.root=v.parent;G.allocate(v,c.count,c.mode>=24 and 3 or 2);G.update(v,c.context)
 for _,p in ipairs(v.extra_vertices)do local out={};for i,x in ipairs(p)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    vm=o.scratch;parent=vm+0x1000;vertices=vm+0x20000;cases=[];expected=[];owners=[]
    def write(at,v):
        o.write(at,bytes(0x5fc));o.pack(at+0x530,'2I',v['flags_lo'],v['flags_hi']);o.pack(at+0x5e0,'3f',*v['entity_pos']);o.pack(at+0x2c,'6f',*v['pos'],*v['rotation'])
        o.pack(at+0x4e0,'3f',*v['pos_2']);o.pack(at+0x50,'4f',*v['scale'],1,1)
    for mode,count,resolution,has_parent,secondary,independent in itertools.product((9,13,14,24,25),(3,17),range(4),(False,True),(False,True),(False,True)):
        lo=(mode<<25)|(1<<17 if secondary else 0);hi=(resolution<<20)|(1<<18)|0x800000|(65536 if independent else 0)
        common=dict(entity_pos=[.25,1.75,.5],pos=[12.125,-24.75,2],pos_2=[.125,-.25,.125],rotation=[2.25,-.5,7.25],scale=[12.5,32.25])
        v=dict(common,flags_lo=lo,flags_hi=hi,uv_scroll_pos=[.125,.25],uv_quad=[[.125,.25],[.75,.25],[.125,.75],[.75,.75]],color_1=[64,128,255,193],color_2=[255,16,64,128])
        p=dict(common,flags_lo=0,flags_hi=0,scale=[.75,1.25]);c=dict(mode=mode,count=count,parent=has_parent,v=v,p=p,context=dict(screen_scale=1.5,game_origin=[320,16],hud_origin=[300,24]));cases.append(c)
        write(vm,v);write(parent,p);o.write(vertices,bytes(0x10000));o.pack(vm+0x5b8,'I',vertices)
        if has_parent:o.pack(vm+0x5ac,'2I',parent,parent)
        o.pack(vm+0x4a0,'2i',count,3);o.pack(vm+0x4b0,'4f',2.5,12.25,32.5,.75);o.pack(vm+0x78,'2f',.125,.25)
        o.pack(vm+0x3a8,'8f',.125,.25,.75,.25,.125,.75,.75,.75);o.pack(vm+0x520,'8B',255,128,64,193,64,16,255,128)
        o.pack(0x4d9d34,'f',1.5);o.pack(0x4d9d48,'4i',300,24,320,16);o.call(0x4632f0,ecx=vm)
        for i in range(count*2):
            at=vertices+i*(24 if mode>=24 else 28)
            if mode>=24:x,y,z,color,u,w=o.unpack(at,'3fI2f')
            else:x,y,z,rhw,color,u,w=o.unpack(at,'4fI2f');assert rhw==1
            expected.append([x,y,z,u,w,color]);owners.append((len(cases)-1,i))
    with tempfile.TemporaryDirectory(prefix='th16-anm-generated-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=3e-6),(owners[n],cases[owners[n][0]]['mode'],field,x,y)
    files=('anm_generated.lua','anm_geometry.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),vertices=len(actual),max_absolute_error=maximum,
        scope='完整4632F0，无游戏函数桩：五模式、不同段数、分辨率、父链/独立位、双颜色、闭环和UV；不含分配器内存残值、三维世界变换、GPU采样/混合及整游戏。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-anm-generated.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 ANM特殊网格原EXE对照通过',len(cases),'组、',len(actual),'顶点，最大差',maximum)
if __name__=='__main__':main()
