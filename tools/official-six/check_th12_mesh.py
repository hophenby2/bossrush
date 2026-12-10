#!/usr/bin/env python3
"""原EXE 403020场景更新的两种网格，保留Reset/Publish的原始代码。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
LUA=r'''
local M=dofile('mod/GAME/original/12/mesh.lua');local R=dofile('mod/GAME/original/12/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local state=R.new(c.seed);local m={mode=c.mode,rows=17,columns=c.columns,radius=192,minimum=112,phase_x=0,phase_y=0}
 M.reset(m,-192,0,384,128)
 for frame=1,120 do
  M.stage(m,function()return R.next32(state)end,c.distorted and frame%2==0)
  if frame%6==0 then
   print(string.format('%.9g %.9g %.9g %d %d',m.phase_x,m.phase_y,m.radius,state.seed,state.calls))
   for _,v in ipairs(m.vertices)do print(string.format('%.9g %.9g %.9g %.9g %.9g %.0f',v[1],v[2],v[3],v[4],v[5],v[6]%4294967296))end
  end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);obj=o.scratch;mesh=obj+0x10000;vertices=obj+0x20000;positions=obj+0x30000;rows=obj+0x40000;rowvms=obj+0x50000;rowverts=obj+0x70000;gate=obj+0x90000
    def normalize(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,out,source=o.unpack(sp,'3I');v=o.unpack(source,'3f');length=f(math.sqrt(f(sum(n*n for n in v))));o.pack(out,'3f',*(f(n/length)if length else 0 for n in v));uc.reg_write(REGISTERS['eax'],out);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,normalize,begin=0x46c6bc,end=0x46c6bc);o.pack(0x4b43cc,'I',gate);o.pack(0x4b2ed0,'f',1);o.pack(0x4cee78,'I',0)
    cases=[dict(mode=mode,columns=columns,seed=seed,distorted=distorted)for mode,columns in((1,7),(1,17),(2,17))for seed in(0,12345)for distorted in(False,True)]
    expected=[];owners=[]
    for c in cases:
        o.write(obj,bytes(0x4000));o.write(mesh,bytes(0x100));o.write(vertices,bytes(0x10000));o.write(positions,bytes(0x10000));o.pack(obj+0x35bc,'I',4);o.pack(obj+0x35c4,'i',31);o.pack(obj+0x35dc,'I',mesh)
        o.pack(obj+0x35e0,'2f',112,192);o.pack(obj+0x35f4,'i',c['mode']);o.pack(mesh,'6I',17,c['columns'],0,rows,vertices,positions)
        for i in range(16):o.pack(rows+4*i,'I',rowvms+0x500*i);o.pack(rowvms+0x500*i+0x478,'I',rowverts+0x1000*i)
        o.pack(0x4ce568,'HHI',c['seed'],0,0)
        # 与Lua同样设置初始网格；410020接受EAX=self，四个栈float。
        words=[struct.unpack('<I',struct.pack('<f',n))[0]for n in(-192,0,384,128)];o.call(0x410020,args=words,eax=mesh)
        for frame in range(1,121):
            o.pack(gate+0x7c,'B',int(c['distorted']and frame%2==0));o.call(0x403020,ebx=obj,budget=1000000)
            if frame%6:continue
            seed,_,calls=o.unpack(0x4ce568,'HHI');expected.append([*o.unpack(obj+0x35ec,'2f'),o.unpack(obj+0x35e4,'f')[0],seed,calls]);owners.append((c,frame,'state'))
            for i in range(17*c['columns']):
                x,y,z,rhw,color,u,v=o.unpack(vertices+i*28,'4fI2f');expected.append([x,y,z,u,v,color]);owners.append((c,frame,i))
    with tempfile.TemporaryDirectory(prefix='th12-mesh-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(owners[i],left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=3e-6,abs_tol=5e-5),(owners[i],k,x,y)
    paths=['mod/GAME/original/12/mesh.lua','mod/GAME/original/11/mesh.lua']
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),frames=len(cases)*120,vertices=len(expected)-len(cases)*20,max_absolute_error=maximum,runtime_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths},scope='原EXE 403020/410020/4101F0网格更新、相位、RNG、UV、颜色，含17×7/17×17和隔帧扭曲门；D3DXVec3Normalize用明确float32数学提供，动画/脚本由原始过渡状态跳过。不是原DLL逐位、绘制或游戏内验收。')
    (ROOT/'tools/official-six/verification-th12-mesh.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12场景网格',len(cases),'组、',receipt['vertices'],'顶点通过，最大差',maximum)
if __name__=='__main__':main()
