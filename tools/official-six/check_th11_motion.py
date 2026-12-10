#!/usr/bin/env python3
"""TH11已实现的运动状态与原始C++逐帧对比；未实现状态不能纳入通过范围。"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import tempfile
from check_th11_emitters import run,ROOT

OPS=(1,4,8,0x10,0x20,0x40,0x1000,0x800000)


def function(text,name):
    start=text.index(name);start=text.rfind('\n',0,start)+1
    brace=text.index('{',start);depth=1;end=brace+1
    while depth:
        depth+=(text[end]=='{')-(text[end]=='}');end+=1
    return text[start:end]+'\n'


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',required=True,type=Path)
    args=ap.parse_args();src=args.source/'src'
    motion=(src/'BulletMotionPatterns.cpp').read_text()
    motion=motion[motion.index('struct BulletPolarVector'):motion.index('// 0x40AC60')]
    angle=(src/'AngleMath.cpp').read_text();angle=angle[angle.index('namespace\n{'):]
    difference=(src/'SecondaryAngleDifference40B830.cpp').read_text().split('\n',1)[1]
    timers=function((src/'StageTimerSet.cpp').read_text(),'SetStageTimer(')
    timers+=function((src/'StageTimer.cpp').read_text(),'AdvanceStageTimer(')
    timers+=function((src/'SecondaryActorMotion.cpp').read_text(),'OffsetSecondaryTimer(')
    cases=(src/'BulletCommands.cpp').read_text()
    selected=[]
    for op in OPS:
        first='0x10' if op in (0x10,0x20,0x40) else str(op) if op<10 else hex(op)
        if op in (0x20,0x40):continue
        selected.append(re.search(rf'^        case {first}:.*?(?=^        case |^        \}})',cases,re.M|re.S)[0])
    header=r'''
#include <cmath>
#include <cstdint>
#include <cstring>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
#define __declspec(x)
float g_AnimationTimeScale=1.f;
struct CameraVector {float x=0,y=0,z=0;};
// 只替换32位指针存储表示；所有本次计时器都指向同一原作时间倍率。
struct ScalePointer {uint32_t reserved=0;ScalePointer& operator=(float*) {return *this;}float& operator*(){return g_AnimationTimeScale;}};
struct StageTimerView {
    int previous=0,current=0;float fraction=0;ScalePointer scale;uint32_t flags=0;
    void SetFrame(int value) {current=0;fraction=0;previous=value;}
};
struct BulletPatternRecord {StageTimerView timer;float speed=0,angle=0;CameraVector vector;int duration=0,limit=0,count=0;};
struct BulletUpdateRecordView {
    CameraVector position,velocity;float speed=0,angle=0;unsigned patternFlags=0;
    BulletPatternRecord patterns[11];unsigned char unknown4bc[16]{};
};
unsigned sounds=0;
void QueueMeshEffectSound(int) {sounds++;}
float AngleToSecondaryPlayer(const CameraVector*) {return .875f;}
void BulletPolarVector_placeholder();
'''
    # SetPolar声明来自原始motion文件，实例化放在其结构定义之后。
    polar='void BulletPolarVector::SetPolar(float a,float r) {x=std::cos(double(a))*r;y=std::sin(double(a))*r;}\n'
    index='int Index(BulletUpdateRecordView* s) {return *reinterpret_cast<int*>(s->unknown4bc+12);}\n'
    helpers=index+'int Sound(BulletUpdateRecordView* s) {return *reinterpret_cast<int*>(s->unknown4bc+8);}\n'
    helpers+='auto& Pattern(BulletUpdateRecordView* s,int i) {return Motion(s,i);}\n'
    helpers+=function(cases,'CommandAngle(')
    setup='void setup(BulletUpdateRecordView* self,int op,int duration,float encoded) {\n'
    setup+='struct {int value2,value3,value4,value5;float real0,real1;} value{duration,3,op,1,.125f,encoded};\n'
    setup+='auto* command=&value;unsigned opcode=op;switch(op) {\n'+''.join(selected)+'}}\n'
    cpp=header+angle+difference+timers+motion+polar+helpers+setup+r'''
int main() {
    int id,op,duration;float scale,encoded;
    while(std::cin>>id>>op>>duration>>scale>>encoded) {
        BulletUpdateRecordView b;b.position={12.5f,-20.f,.1f};b.velocity={2.f,.5f,0};b.speed=2.f;b.angle=.25f;
        int sound=24,index=1;std::memcpy(b.unknown4bc+8,&sound,4);std::memcpy(b.unknown4bc+12,&index,4);
        sounds=0;g_AnimationTimeScale=scale;
        if(op==0) {setup(&b,1,duration,encoded);setup(&b,4,duration,encoded);setup(&b,8,duration,encoded);}
        else setup(&b,op,duration,encoded);
        for(int frame=0;frame<60;frame++) {
            if(b.patternFlags&1)UpdateBulletInitialSpeed(&b);
            if(b.patternFlags&4)UpdateBulletAcceleration(&b);
            if(b.patternFlags&8)UpdateBulletAngularAcceleration(&b);
            if(b.patternFlags&0x10)UpdateBulletRepeatedRelativeTurn(&b);
            if(b.patternFlags&0x40)UpdateBulletRepeatedAbsoluteTurn(&b);
            if(b.patternFlags&0x20)UpdateBulletRepeatedAimTurn(&b);
            if(b.patternFlags&0x800000)UpdateBulletHomingTurn(&b);
            if(b.patternFlags&0x1000) {if(b.patterns[5].timer.current<=0)b.patternFlags^=0x1000;else OffsetSecondaryTimer(&b.patterns[5].timer,-1.f);}
            std::cout<<std::setprecision(9)<<id<<' '<<frame<<' '<<b.patternFlags<<' '<<sounds<<' '<<b.speed<<' '<<b.angle<<' '<<b.velocity.x<<' '<<b.velocity.y<<' '<<b.velocity.z;
            for(int i=0;i<11;i++)std::cout<<' '<<b.patterns[i].timer.current<<' '<<b.patterns[i].timer.previous<<' '<<b.patterns[i].timer.fraction<<' '<<b.patterns[i].count;
            std::cout<<'\n';
        }
    }
}
'''
    lua=r'''
local M=dofile('mod/GAME/original/11/motion.lua')
for line in io.lines(arg[1]) do
    local a={};for n in line:gmatch('[^ ]+') do a[#a+1]=tonumber(n) end
    local id,op,duration,scale,encoded=unpack(a)
    local sounds=0
    local b=M.new({x=12.5,y=-20,z=.1,vx=2,vy=.5,speed=2,angle=.25,sound=24},
        {sound=function()sounds=sounds+1 end,aim=function()return .875 end})
    b.command_index=1
    local function setup(op)assert(M.apply(b,{value2=duration,value3=3,value4=op,value5=1,real0=.125,real1=encoded}))end
    if op==0 then setup(1);setup(4);setup(8)else setup(op)end
    for frame=0,59 do
        M.update(b,scale)
        local out={id,frame,b.flags,sounds,b.speed,b.angle,b.vx,b.vy,b.vz}
        for i=0,10 do local p=b.patterns[i];out[#out+1]=p.timer.current;out[#out+1]=p.timer.previous;out[#out+1]=p.timer.fraction;out[#out+1]=p.count end
        for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end
        print(table.concat(out,' '))
    end
end
'''
    inputs=[]
    for op in (*OPS,0):
        for duration in (0,1,7,20):
            for scale in (.5,.995,1,1.5):
                for encoded in (-999999,.03125,999999):inputs.append((len(inputs),op,duration,scale,encoded))
    payload=''.join(' '.join(map(str,a))+'\n' for a in inputs).encode()
    with tempfile.TemporaryDirectory(prefix='th11-motion-reference-') as raw:
        temp=Path(raw);(temp/'reference.cpp').write_text(cpp);(temp/'check.lua').write_text(lua);(temp/'inputs').write_bytes(payload)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'reference.cpp','-o',temp/'reference'])
        native=run([temp/'reference'],input=payload).decode().splitlines()
        actual=run(['luajit',temp/'check.lua',temp/'inputs'],cwd=ROOT).decode().splitlines()
        assert len(native)==len(actual)==len(inputs)*60
        max_error,max_relative=0,0
        for n,(left,right) in enumerate(zip(native,actual)):
            a,b=list(map(float,left.split())),list(map(float,right.split()))
            for field,(x,y) in enumerate(zip(a,b)):
                floating=4<=field<=8 or field>=9 and (field-9)%4==2
                max_error=max(max_error,abs(x-y))
                max_relative=max(max_relative,abs(x-y)/max(abs(x),abs(y),1))
                if (not floating and x!=y) or not math.isclose(x,y,abs_tol=1e-5,rel_tol=2e-6):
                    raise AssertionError(f'输入{inputs[n//60]} 帧{n%60} 字段{field}: C++={x}, Lua={y}')
    receipt={'scope':'TH11减速、矢量/角加速、相对/绝对/瞄准转向、追踪和等待；不含反弹、插值、动画、位置积分及碰撞',
             'source_commit':run(['git','-C',args.source,'rev-parse','HEAD']).decode().strip(),
             'cases':len(inputs),'frames':len(actual),'max_absolute_error':max_error,'max_normalized_error':max_relative,
             'absolute_tolerance':1e-5,'relative_tolerance':2e-6,
             'source_files':{p:hashlib.sha256((src/p).read_bytes()).hexdigest() for p in ('BulletMotionPatterns.cpp','BulletCommands.cpp','StageResource.hpp','StageTimer.cpp','StageTimerSet.cpp','SecondaryActorMotion.cpp','AngleMath.cpp','SecondaryAngleDifference40B830.cpp')},
             'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/motion.lua').read_bytes()).hexdigest()}
    (ROOT/'tools/official-six/verification-th11-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11 {len(inputs)}组运动状态，{len(actual)}帧与C++参考通过；最大绝对差{max_error:.9g}')

if __name__=='__main__':main()
