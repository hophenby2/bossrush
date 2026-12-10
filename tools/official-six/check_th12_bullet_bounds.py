#!/usr/bin/env python3
"""核对TH12出屏轨迹保护；仅替换原EXE所调用的D3DXVec2Normalize数学提供方。"""
import argparse,hashlib,itertools,json,math,random,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/12/bullet_motion.lua');local f=dofile('mod/GAME/original/modern_vm.lua').f32
for line in io.lines(arg[1])do
 local v={};for n in line:gmatch('[^ ]+')do v[#v+1]=tonumber(n)end
 local b=M.new({x=v[1],y=v[2],z=0,vx=0,vy=0,speed=1,angle=f(v[3]),sound=-1},{sprite_size=function()return 16,16 end})
 b.flags=1024;local p=b.patterns[12];p.timer.current,p.timer.fraction,p.duration=200,200,1;print(M.component(b,1024,1))
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);record=o.scratch
    f=lambda x:struct.unpack('<f',struct.pack('<f',x))[0]
    def normalize(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,out,src=o.unpack(sp,'3I');x,y=o.unpack(src,'2f');length=math.sqrt(f(f(x*x)+f(y*y)))
        o.pack(out,'2f',x/length,y/length);uc.reg_write(REGISTERS['eax'],out);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,normalize,begin=0x46c6ce,end=0x46c6ce)
    rows=list(itertools.product((-1000,-201,-192,-10,192,201,1000),(-100,-8,0,224,448,456,600),(-3.14,-2.5,-1.57,-.7,0,.7,1.57,2.5,3.14)))
    rng=random.Random(12345);rows.extend((rng.uniform(-2000,2000),rng.uniform(-1000,1500),rng.uniform(-math.pi,math.pi))for _ in range(5000))
    rows=[(f(x),f(y),f(angle))for x,y,angle in rows]
    with tempfile.TemporaryDirectory(prefix='th12-bullet-bounds-')as raw:
        t=Path(raw);(t/'input').write_text(''.join(' '.join(format(n,'.9g')for n in row)+'\n'for row in rows));(t/'r.lua').write_text(LUA)
        actual=list(map(int,subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input')],cwd=ROOT,text=True).split()))
    assert len(actual)==len(rows)
    for n,(x,y,angle)in enumerate(rows):
        o.write(record,bytes(0xa00));o.pack(0x4b2ed0,'f',1);o.pack(record+0x4bc,'3f',x,y,0);o.pack(record+0x4d8,'f',angle);o.pack(record+0x528,'I',1024)
        o.pack(record+0x970,'iifII',199,200,200,0x4b2ed0,1);o.pack(record+0x998,'i',1);o.pack(record+0x3fc,'I',record+0x10000);o.pack(record+0x10034,'2f',16,16)
        expected=o.call(0x40c480,edi=record);assert expected==actual[n],(rows[n],expected,actual[n])
    receipt=dict(exe_sha256=exe['sha256'],native_function='0x40c480',cases=len(rows),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/bullet_motion.lua').read_bytes()).hexdigest(),scope='400变换的16×16精灵出屏轨迹、场边和随机位置方向；D3DXVec2Normalize以f32长度/除法实现替代，不宣称D3DX DLL逐位一致；不含游戏验收')
    (ROOT/'tools/official-six/verification-th12-bullet-bounds.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12出屏轨迹',len(rows),'组通过')
if __name__=='__main__':main()
