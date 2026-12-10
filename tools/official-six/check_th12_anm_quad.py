#!/usr/bin/env python3
"""原 EXE 45CDF0 的四种二维模式、锚点及父 VM 变换差分。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local Q=dofile('mod/GAME/original/12/anm_quad.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v={drawmode=c.mode,scale=c.scale,rotation={0,0,c.angle},position=c.position,other_position=c.extra,anchor_x=c.ax,anchor_y=c.ay}
 if c.parent then v.parent={scale=c.parent.scale,rotation={0,0,c.parent.angle},position=c.parent.position,other_position=c.parent.extra}end
 local points=Q.build(v,c.width,c.height,c.offset,c.parent and c.parent.offset)
 local out={};for _,p in ipairs(points)do for _,v in ipairs(p)do out[#out+1]=string.format('%.9g',v)end end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    # 原 CRT 完成 SSE2 启动后的环境；不进入尚未装载的 Win32 错误处理导入。
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    vm=o.scratch;parent=vm+0x1000;out=vm+0x2000;cases=[];expected=[]
    def single(n):return struct.unpack('<f',struct.pack('<f',n))[0]
    for mode,ax,ay,scale,angle,has_parent in itertools.product(range(4),range(3),range(3),((1,1),(-.75,1.5)),(0,.7,-2.25),(False,True)):
        c=dict(mode=mode,ax=ax,ay=ay,scale=scale,angle=single(angle),width=36,height=15,position=[7.25,-12.5,.125],offset=[201.75,166.5,.25],extra=[-.5,3.25,.5])
        if has_parent:c['parent']=dict(scale=[1.25,-.75],angle=.25,position=[1.5,3.25,2],offset=[4,5,6],extra=[7,8,9])
        def write(at,q):
            o.write(at,bytes(0x4b4));o.pack(at+0x40,'2f',*q['scale']);o.pack(at+0x2c,'f',q['angle'])
            for field,offset in [('position',0x424),('offset',0x430),('extra',0x43c)]:o.pack(at+offset,'3f',*q[field])
        write(vm,c);o.pack(vm+0x58,'2f',c['width'],c['height']);o.pack(vm+0x47c,'I',(mode<<23)|(ax<<19)|(ay<<21))
        if has_parent:write(parent,c['parent']);o.pack(vm+0x3c,'I',parent)
        o.write(out,bytes(48))
        try:o.call(0x45cdf0,eax=vm,ecx=out)
        except Exception as e:raise AssertionError((c,hex(o.uc.reg_read(REGISTERS['eip']))))from e
        expected.append(o.unpack(out,'12f'));cases.append(c)
    with tempfile.TemporaryDirectory(prefix='th12-anm-quad-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual);maximum=0
    for i,(values,line)in enumerate(zip(expected,actual)):
        for k,(x,y)in enumerate(zip(values,map(float,line.split()))):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=3e-7),(i,k,x,y,cases[i])
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'vertices':len(cases)*4,'max_absolute_error':maximum,
        'native_functions':['0x45cdf0','0x45af10'], 'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/anm_quad.lua').read_bytes()).hexdigest(),
        'scope':'原始四角分发器及其真实几何函数，无外部桩；二维模式0..3、九种锚点、负缩放、旋转与父VM；不含D3D像素或整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-anm-quad.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 ANM 四角',len(cases),'组、',len(cases)*4,'顶点通过，最大差',maximum)
if __name__=='__main__':main()
