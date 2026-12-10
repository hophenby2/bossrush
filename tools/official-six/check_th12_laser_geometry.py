#!/usr/bin/env python3
"""捕获原EXE 42CCA0送往渲染器的曲线激光顶点；不运行D3D。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local G=dofile('mod/GAME/original/12/laser_geometry.lua');local P=dofile('mod/GAME/original/12/laser_packets.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
for _,case in ipairs(dofile(arg[1]))do
 local l={params=ffi.new(P.Curve),nodes={}};l.params.width=case.width
 for i,n in ipairs(case.nodes)do l.nodes[i]={x=V.f32(n[1]),y=V.f32(n[2]),z=0,angle=V.f32(n[3]),speed=2}end
 for _,row in ipairs(G.vertices(l,.125,.25))do local out={};for i,n in ipairs(row)do out[i]=string.format(i==5 and'%.0f'or'%.9g',n)end;print(table.concat(out,' '))end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);obj=o.scratch;nodes=obj+0x10000;vertices=obj+0x20000;captured=[]
    def capture(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,ptr,count=o.unpack(sp,'3I');captured.extend(o.unpack(ptr+i*28,'4fI2f')for i in range(count));uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,capture,begin=0x45c3a0,end=0x45c3a0)
    cases=[dict(width=width,nodes=[[math.sin(i*.3)*20,128+i*2,angle+i*step]for i in range(count)])for width in(3,12,40)for count in(2,3,16,256)for angle in(-math.pi-.1,-1,.7,math.pi-.1)for step in(-.2,.25)]
    for case in cases:
        o.write(obj,bytes(0x1000));o.pack(obj+0x18,'i',1000);o.pack(obj+0x464,'f',case['width']);o.pack(obj+0x470,'i',len(case['nodes']));o.pack(obj+0xf9c,'2I',nodes,vertices)
        o.pack(obj+0x6b4,'f',.125);o.pack(obj+0x6c4,'f',.25)
        for i,(x,y,a0)in enumerate(case['nodes']):o.pack(nodes+i*20,'5f',x,y,0,a0,2)
        o.call(0x42cca0,ecx=obj,budget=1000000)
    with tempfile.TemporaryDirectory(prefix='th12-laser-geometry-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(captured),(len(actual),len(captured));maximum=0
    for n,(row,line)in enumerate(zip(captured,actual)):
        other=list(map(float,line.split()));assert len(row)==len(other)
        for k,(x,y)in enumerate(zip(row,other)):
            # 白色DWORD用十进制整数输出，不能当作float32读取。
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=4e-5),(n,k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),vertices=len(captured),max_absolute_error=maximum,runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/laser_geometry.lua').read_bytes()).hexdigest(),scope='原EXE 42CCA0的曲线节点→三角带顶点，含跨±π转角、原始包宽度、UV与逐次float32累加；渲染器45C3A0仅捕获顶点，不证明Metal像素/整游戏。')
    (ROOT/'tools/official-six/verification-th12-laser-geometry.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12曲线激光几何',len(cases),'组、',len(captured),'顶点通过，最大差',maximum)
if __name__=='__main__':main()
