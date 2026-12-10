#!/usr/bin/env python3
"""在x86解释器内执行原TH12子弹变换，与Lua逐帧比较；不加载原游戏存档。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
ROOT=Path(__file__).resolve().parents[2]
NATIVE={1:0x40b670,4:0x40b6f0,8:0x40b920,0x10:0x40b9c0,0x40:0x40baf0,0x20:0x40bc20,0x100:0x40bef0,0x800000:0x40c170,0x8000000:0x40c3b0,0x20000000:0x40b800}
LUA=r'''
local ffi,bit=require('ffi'),require('bit');local V=dofile('mod/GAME/original/modern_vm.lua');local M=dofile('mod/GAME/original/12/bullet_motion.lua');local G=dofile('mod/GAME/original/12/emitters.lua');local f=V.f32
local function dump(b,result)
 local values={result,b.x,b.y,b.z,b.vx,b.vy,b.vz,b.speed,b.angle,b.flags}
 for n=0,12 do local p=b.patterns[n];local t=p.timer
  for _,v in ipairs({t.previous,t.current,t.fraction,t.flags,p.speed,p.angle,p.x,p.y,p.z,p.duration,p.limit,p.count})do values[#values+1]=v end
 end
 local out={};for i,n in ipairs(values)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
end
for line in io.lines(arg[1])do
 local r={};for x in line:gmatch('[^ ]+')do r[#r+1]=tonumber(x)end
 local op,scale,x,y=r[1],f(r[2]),r[3],r[4];local theta=f(.7)
 local b=M.new({x=x,y=y,z=f(.1),vx=f(math.cos(theta)*2),vy=f(math.sin(theta)*2),speed=2,angle=theta,sound=-1},{aim=function(o)return f(math.atan2(f(400-o.y),f(-o.x)))end,sound=function()error('unexpected sound')end})
 local c=ffi.new(G.Record).controls[0];c.type,c.concurrent=op,1;c.values[0].real,c.values[1].real=.03125,.125;c.values[2].integer,c.values[3].integer=3,15
 assert(M.apply(b,c));dump(b,-1)
 for frame=1,32 do local result=bit.band(b.flags,op)~=0 and M.component(b,op,scale)or 0;dump(b,result)end
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);record=o.scratch;reference=record+0x10000
    o.pack(0x4b4514,'I',reference);o.pack(reference+0x97c,'ff',0,400)
    rows=[(op,scale,x,y)for op in NATIVE for scale in(.5,1,1.5)for x,y in((12.5,128),(-193,-1),(193,449))]
    expected=[]
    def snapshot(result):
        out=[result,*o.unpack(record+0x4bc,'8f'),o.unpack(record+0x528,'I')[0]]
        for n in range(13):
            t=record+0x700+n*52;previous,current,fraction,_,flags,speed,angle,x,y,z,duration,limit,count=o.unpack(t,'iifIIff3f3i')
            out.extend((previous,current,fraction,flags,speed,angle,x,y,z,duration,limit,count))
        expected.append(out)
    theta=struct.unpack('<f',struct.pack('<f',.7))[0]
    for op,scale,x,y in rows:
        o.write(record,bytes(0xa00));o.pack(0x4b2ed0,'f',scale)
        o.pack(record+0x4bc,'8f',x,y,.1,math.cos(theta)*2,math.sin(theta)*2,0,2,theta);o.pack(record+0x544,'i',-1)
        for n in range(13):o.pack(record+0x70c+n*52,'I',0x4b2ed0)
        o.pack(record+0x550,'ffiiIi',.03125,.125,3,15,op,1);o.call(0x40aa60,ecx=record);snapshot(-1)
        for frame in range(32):snapshot(o.call(NATIVE[op],**{'edx'if op==1 else'eax':record})if o.unpack(record+0x528,'I')[0]&op else 0)
    with tempfile.TemporaryDirectory(prefix='th12-native-motion-')as raw:
        t=Path(raw);(t/'input').write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual);maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y))
            assert math.isclose(x,y,rel_tol=2e-6,abs_tol=2e-5),(rows[n//33],n%33,k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],oracle='unicorn==2.1.4, x86原始代码，无外部函数桩',cases=len(rows),frames=len(expected),max_absolute_error=maximum,native_functions={hex(k):hex(v)for k,v in NATIVE.items()},runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/bullet_motion.lua').read_bytes()).hexdigest(),scope='10种变换的原始初始化与独立运动分支，三种倍率、场内外、每项32帧；不含400出屏控制、位置插值、穿墙、ANM、碰撞及游戏整体验收')
    (ROOT/'tools/official-six/verification-th12-bullet-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12原EXE差分：',len(rows),'组、',len(expected),'帧，最大差',maximum)
if __name__=='__main__':main()
