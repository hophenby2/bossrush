#!/usr/bin/env python3
"""直接编译上游TH11发射器指令，与Lua记录/偏移逐字节比较；出生几何单独比较。"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[2]
OPS=(*range(400,410),411,*range(435,440))
HEADER=r'''
#include <cstdint>
#include <cstring>
#include <cmath>
#include <iostream>
#include <iomanip>
using DWORD=uint32_t;
#define __forceinline inline
struct CameraVector {float x,y,z;};
'''
SUPPORT=r'''
struct SecondaryActorStateView {
    SecondaryHostRecord records[8]{};
    CameraVector local[8]{},offset[8]{};
    struct {CameraVector position;} world{{12.5f,-20.f,.25f}};
};
struct SecondaryVector2 {float x,y;};
double args[32];int g_SecondaryActorDifficulty=3;float scale=0;
SecondaryHostRecord captured{};
int Integer(SecondaryActorStateView*,int i) {return int(args[i]);}
int ReadSecondaryHostInteger(SecondaryActorStateView* s,int i) {return Integer(s,i);}
float Real(SecondaryActorStateView*,int i) {return float(args[i]);}
CameraVector& RecordLocal(SecondaryActorStateView* s,int i) {return s->local[i];}
CameraVector& RecordOffset(SecondaryActorStateView* s,int i) {return s->offset[i];}
SecondaryHostRecord* Record(SecondaryActorStateView* s,int i) {return &s->records[i];}
int DifficultyArgument(int i) {return i+(g_SecondaryActorDifficulty<3?g_SecondaryActorDifficulty:3);}
float& ProjectileScale() {return scale;}
void EmitSecondaryHostRecord(SecondaryHostRecord* r) {captured=*r;}
void SecondaryHostPolarVector(SecondaryVector2* p,float a,float r) {p->x=std::cos(double(a))*r;p->y=std::sin(double(a))*r;}
'''
LUA=r'''
local ffi=require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/11/emitters.lua')
local captured=ffi.new(G.Record)
local g=G.new({difficulty_index=3,position=function()return{x=12.5,y=-20,z=.25}end,
    emit=function(r)ffi.copy(captured,r,ffi.sizeof(captured))end})
local v=V.new({game=11,programs={Main={}}},'Main',{})
local f=assert(io.open(arg[2],'wb'))
for line in io.lines(arg[1]) do
    local nums={};for n in line:gmatch('[^ ]+') do nums[#nums+1]=assert(tonumber(n)) end
    local args={};for i=3,#nums do args[#args+1]={value=nums[i],type='f'} end
    assert(G.command(g,v,{op=nums[1],args=args}))
    f:write(ffi.string(g.records,8*ffi.sizeof(G.Record)),ffi.string(g.local_pos,96),ffi.string(g.offset,96),ffi.string(captured,ffi.sizeof(captured)))
end
f:close()
'''


def run(argv,**kwargs):
    p=subprocess.run(list(map(str,argv)),stdout=subprocess.PIPE,stderr=subprocess.PIPE,**kwargs)
    if p.returncode:raise RuntimeError(p.stderr.decode(errors='replace'))
    return p.stdout


def geometry(src,temp,declarations):
    original=(src/'BulletSpawn.cpp').read_text()
    random=original[original.index('namespace\n{'):original.index('int __stdcall SpawnBulletFromRecord')]
    calculations=original[original.index('    float speed;'):original.index('    const float &cutoff')]
    normalize=(src/'AngleMath.cpp').read_text()
    normalize=normalize[normalize.index('namespace\n{'):]
    normalize=normalize.replace('__stdcall','')
    cpp=HEADER+declarations+normalize+r'''
uint32_t g_TextRandomState=0;
uint32_t RandomNext32(uint32_t* state) {return (++*state)*2654435761u;}
struct BulletPolarVector {float x,y;void SetPolar(float a,float r) {x=std::cos(double(a))*r;y=std::sin(double(a))*r;}};
struct BulletValue {float speed,angle;CameraVector position;};
'''+random+r'''
void geometry(SecondaryHostRecord *record,int column,int row,float aim) {
    BulletValue value{};auto *bullet=&value;
'''+calculations+r'''
    std::cout<<std::setprecision(9)<<value.angle<<' '<<value.speed<<' '<<value.position.x<<' '<<value.position.y<<' '<<value.position.z<<' ';
    BulletPolarVector velocity;velocity.SetPolar(angle,speed);
    std::cout<<velocity.x<<' '<<velocity.y<<' '<<g_TextRandomState<<'\n';
}
int main() {
    int kind,count0,count1,column,row;float angle,angle2,speed,speed2,aim,radius,x,y;
    while(std::cin>>kind>>count0>>count1>>column>>row>>angle>>angle2>>speed>>speed2>>aim>>radius>>x>>y) {
        SecondaryHostRecord r{};r.kind=kind;r.count0=count0;r.count1=count1;r.angle=angle;r.angle2=angle2;
        r.speed=speed;r.speed2=speed2;r.value20=radius;r.position={x,y,0};g_TextRandomState=0;
        geometry(&r,column,row,aim);
    }
}
'''
    lua=r'''
local G=dofile('mod/GAME/original/11/emitters.lua');local ffi=require('ffi');local bit=require('bit')
for line in io.lines(arg[1]) do
    local a={};for n in line:gmatch('[^ ]+') do a[#a+1]=tonumber(n) end
    local r=ffi.new(G.Record);r.kind,r.count0,r.count1=a[1],a[2],a[3]
    r.angle,r.angle2,r.speed,r.speed2,r.value20=a[6],a[7],a[8],a[9],a[11];r.position.x,r.position.y=a[12],a[13]
    local draws=0;local function random()draws=draws+1;return (draws*2654435761)%4294967296 end
    local p=G.geometry(r,a[4],a[5],tonumber(ffi.new('float',a[10])),random)
    print(string.format('%.9g %.9g %.9g %.9g %.9g %.9g %.9g %d',p.angle,p.speed,p.x,p.y,p.z,p.vx,p.vy,draws))
end
'''
    inputs=[]
    for kind in range(9):
        for count0 in (1,2,7,8):
            for count1 in (1,2,5):
                for column in range(count0):
                    for row in range(count1):
                        for angle in (-.75,17.125):
                            inputs.append((kind,count0,count1,column,row,angle,.0625,2.125,.5,.33,24.5,12.5,-20))
    payload=''.join(' '.join(map(str,a))+'\n' for a in inputs).encode()
    (temp/'geometry.cpp').write_text(cpp);(temp/'geometry.lua').write_text(lua);(temp/'geometry-inputs').write_bytes(payload)
    run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'geometry.cpp','-o',temp/'geometry'])
    native=run([temp/'geometry'],input=payload).decode().splitlines()
    actual=run(['luajit',temp/'geometry.lua',temp/'geometry-inputs'],cwd=ROOT).decode().splitlines()
    assert len(native)==len(actual)==len(inputs)
    max_error=0
    for n,(left,right) in enumerate(zip(native,actual)):
        a,b=list(map(float,left.split())),list(map(float,right.split()))
        if a[-1]!=b[-1]:raise AssertionError(f'随机源消费次数不同：{inputs[n]}')
        for field,(x,y) in enumerate(zip(a[:-1],b[:-1])):
            max_error=max(max_error,abs(x-y))
            if not math.isclose(x,y,abs_tol=1e-5,rel_tol=2e-6):
                raise AssertionError(f'出生几何不同：{inputs[n]} 字段{field}: C++={x}, Lua={y}')
    return {'cases':len(inputs),'max_absolute_error':max_error,'absolute_tolerance':1e-5,'relative_tolerance':2e-6,
            'scope':'9种原始发射几何及随机消费次数；浮点与arm64编译参考比较；不是x87逐位一致验证'}


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',required=True,type=Path)
    args=ap.parse_args();src=args.source/'src'
    records=(src/'SecondaryActorInstructionRecords.hpp').read_text()
    declarations=records[records.index('struct SecondaryHostPattern\n'):records.index('struct SecondaryHostBasicPacket\n')]
    store=records[records.index('__forceinline void StoreRecordPosition'):records.index('__forceinline float &ProjectileScale')]
    switch=(src/'SecondaryActorInstructionCases.inc').read_text()
    cases=[]
    for op in OPS:
        block=re.search(rf'^case 0x{op:x}:\n.*?(?=^case 0x|\Z)',switch,re.M|re.S)
        if block is None:raise ValueError(f'找不到上游opcode {op}')
        cases.append(block[0])
    # native字段unknown1590只把零值传入全局近距离过滤；此检查不执行子弹宿主。
    support=SUPPORT.replace('SecondaryHostRecord records[8]{};', 'uint32_t unknown1590=0;SecondaryHostRecord records[8]{};')
    cpp=HEADER+declarations+support+store+'void command(SecondaryActorStateView* self,int op) {switch(op) {\n'+''.join(cases)+'}}\n'+r'''
int main(int argc,char**argv) {
    SecondaryActorStateView s;int op,n;
    while(std::cin>>op>>n) {
        for(int i=0;i<n;i++)std::cin>>args[i];
        command(&s,op);
        std::cout.write(reinterpret_cast<char*>(s.records),sizeof(s.records));
        std::cout.write(reinterpret_cast<char*>(s.local),sizeof(s.local));
        std::cout.write(reinterpret_cast<char*>(s.offset),sizeof(s.offset));
        std::cout.write(reinterpret_cast<char*>(&captured),sizeof(captured));
    }
}
'''
    # 所有指令、short回绕、18个变换槽、偏移的-990哨兵、复制后独立偏移。
    commands=[]
    def add(op,*values):commands.append((op,values))
    for i in range(8):
        add(400,i);add(402,i,32768+i,-32769-i);add(403,i,1.25*i,-2.5*i)
        add(404,i,.25*i,-.125*i);add(405,i,2.25,1.125);add(406,i,65536+i,-32769)
        add(407,i,i);add(408,i,7+i,-1)
        for slot in range(18):add(409,i,slot,slot%2,1<<slot,slot*3,-999999,slot*.125,-999999)
        add(438,i,24.5);add(401,i)
        add(439,i,-990,123.5);add(401,i);add(439,i,-990.25,-200);add(401,i)
        add(437,i,.5,32);add(435,i,1,2,3,4,5,6,7,8);add(436,i,1,2,3,4,5,6,7,8)
        add(411,(i+1)%8,i);add(401,(i+1)%8);add(400,i);add(401,i)
    payload=''.join(f'{op} {len(a)} '+ ' '.join(map(str,a))+'\n' for op,a in commands).encode()
    with tempfile.TemporaryDirectory(prefix='th11-emitters-reference-') as raw:
        temp=Path(raw);(temp/'reference.cpp').write_text(cpp);(temp/'check.lua').write_text(LUA)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'reference.cpp','-o',temp/'reference'])
        (temp/'commands').write_bytes(payload)
        native=run([temp/'reference'],input=payload)
        run(['luajit',temp/'check.lua',temp/'commands',temp/'actual'],cwd=ROOT)
        actual=(temp/'actual').read_bytes()
        stride=8*532+96*2+532
        if native!=actual:
            for at,(n,a) in enumerate(zip(native,actual)):
                if n!=a:
                    instruction,offset=divmod(at,stride)
                    raise AssertionError(f'第{instruction+1}条 {commands[instruction]} 字节{offset}: C++={n}, Lua={a}')
            raise AssertionError(f'输出长度不同 {len(native)}/{len(actual)}')
        geometry_result=geometry(src,temp,declarations)
    receipt={'scope':'TH11发射器16种原始指令、8个发射器、18个变换槽；不含子弹更新、碰撞和绘制',
             'source_commit':run(['git','-C',args.source,'rev-parse','HEAD']).decode().strip(),
             'instructions':len(commands),'compared_bytes':len(actual),'sha256':hashlib.sha256(actual).hexdigest(),
             'geometry':geometry_result,
             'source_files':{p:hashlib.sha256((src/p).read_bytes()).hexdigest() for p in ('SecondaryActorInstructionCases.inc','SecondaryActorInstructionRecords.hpp','BulletSpawn.cpp','AngleMath.cpp')},
             'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/emitters.lua').read_bytes()).hexdigest()}
    (ROOT/'tools/official-six/verification-th11-emitters.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11 {len(commands)}条原作发射器指令，{len(actual):,}字节记录及偏移与C++完全一致')
    print(f'TH11 {geometry_result["cases"]}组出生几何与随机消费次数通过；最大绝对差 {geometry_result["max_absolute_error"]:.9g}')

if __name__=='__main__':main()
