#!/usr/bin/env python3
"""对原EXE三类激光18槽程序比较状态、计时器及对命令记录的回写。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local M=dofile('mod/GAME/original/12/bullet_motion.lua');local C=dofile('mod/GAME/original/12/laser_commands.lua');local P=dofile('mod/GAME/original/12/laser_packets.lua');local f=V.f32
for _,case in ipairs(dofile(arg[1]))do
 local l=M.new({x=12.5,y=128,z=f(.1),vx=2,vy=0,speed=2,angle=f(.7),sound=-1},{aim=function(o)return f(math.atan2(f(400-o.y),f(-o.x)))end,sound=function()error('unexpected sound')end})
 l.kind,l.id,l.state,l.protection,l.flags=case.kind,65536,2,0,case.flags;l.params=ffi.new(case.kind==0 and P.Line or case.kind==1 and P.Infinite or P.Curve);l.params.followup_sound=-1;l.vm={blend='mul+add'}
 local rows=C.rows(l);for i,c in ipairs(case.controls)do local r=rows[i-1];r.type,r.concurrent=c[1],c[2];r.values[0].real,r.values[1].real=c[3],c[4];r.values[2].integer,r.values[3].integer=c[5],c[6]end
 C.run({host={event=function(name)error('unexpected event '..name)end}},l)
 local values={l.flags,l.id,l.state,l.protection,l.command_index,l.vm.blend=='mul+add'and 1 or 0}
 for n=0,12 do local p=l.patterns[n];local t=p.timer;for _,v in ipairs({t.previous,t.current,t.fraction,t.flags,p.speed,p.angle,p.x,p.y,p.z,p.duration,p.limit,p.count})do values[#values+1]=v end end
 for i=0,17 do values[#values+1]=tonumber(rows[i].values[2].integer)end
 local out={};for i,n in ipairs(values)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);obj=o.scratch;ref=obj+0x10000;o.pack(0x4b4514,'I',ref);o.pack(ref+0x97c,'2f',0,400);o.pack(0x4b2ed0,'f',1)
    ops=(1,2,4,8,0x10,0x20,0x40,0x100,0x200,0x400,0x1000,0x2000,0x20000,0x40000,0x200000,0x800000,0x10000000,0x20000000,0x80000000)
    cases=[dict(kind=kind,flags=flags,controls=[[op,concurrent,.03125,angle,3,15]])for kind in range(3)for op in ops for concurrent in(0,1)for flags in(0,1)for angle in(-1000,.125,999)]
    expected=[]
    for case in cases:
        kind=case['kind'];o.write(obj,bytes(0x1000));o.pack(obj+0x50,'3f',12.5,128,.1);o.pack(obj+0x68,'f',.7);o.pack(obj+0x74,'f',2);o.pack(obj+0x80,'I',65536);o.pack(obj+0xc,'i',2);o.pack(obj+0x430,'I',case['flags'])
        for n in range(13):o.pack(obj+0x90+n*52,'I',0x4b2ed0)
        o.pack(obj+(0x638,0x498,0x630)[kind],'i',-1);o.pack(obj+(0xab8,0xadc,0xab0)[kind],'I',0x20)
        controls=obj+(0x484,0x4ac,0x47c)[kind]
        for n,c in enumerate(case['controls']):op,concurrent,x,y,v2,v3=c;o.pack(controls+n*24,'ffiiIi',x,y,v2,v3,op,concurrent)
        o.call((0x428b00,0x42c1a0,0x42d030)[kind],ecx=obj)
        values=[o.unpack(obj+0x430,'I')[0],o.unpack(obj+0x80,'I')[0],o.unpack(obj+0xc,'i')[0],o.unpack(obj+0x44c,'i')[0],o.unpack(obj+0x42c,'i')[0],int(o.unpack(obj+(0xab8,0xadc,0xab0)[kind],'I')[0]&0x20!=0)]
        for n in range(13):
            previous,current,fraction,_,flags,speed,angle,x,y,z,duration,limit,count=o.unpack(obj+0x84+n*52,'iifIIff3f3i');values.extend((previous,current,fraction,flags,speed,angle,x,y,z,duration,limit,count))
        values.extend(o.unpack(controls+n*24+8,'i')[0]for n in range(18));expected.append(values)
    with tempfile.TemporaryDirectory(prefix='th12-laser-commands-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=2e-5),(cases[n],k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),max_absolute_error=maximum,native_functions=['0x428b00','0x42c1a0','0x42d030'],runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/laser_commands.lua').read_bytes()).hexdigest(),scope='三类激光19种变换的初始化、阻塞、并发、角度哨兵和记录回写；不含换形、派生子弹、音效与激光整帧/绘制/游戏验收')
    (ROOT/'tools/official-six/verification-th12-laser-commands.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12三类激光变换',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
