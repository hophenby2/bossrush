#!/usr/bin/env python3
"""将原始两种激光Update函数直接编译，核对几何、状态、计时；不替代动画/清除/碰撞验收。"""
import argparse,hashlib,json,math,tempfile
from pathlib import Path
from check_th11_emitters import run,ROOT
from check_th11_motion import function


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',required=True,type=Path)
    source=ap.parse_args().source;src=source/'src'
    infinite=(src/'LaserInfiniteUpdate.cpp').read_text();infinite=infinite[infinite.index('struct LaserInfinitePolarVector'):]
    line=(src/'LaserLineUpdate.cpp').read_text();line=line[line.index('int __stdcall OffsetSecondaryTimer'):]
    # 将未使用的宿主碰撞/动画接口绑到显式无碰撞及固定精灵；Update函数原文保持不变。
    header=r'''
#include <cmath>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
float g_AnimationTimeScale=1;
struct CameraVector {float x=0,y=0,z=0;};
struct StageTimerView {int previous=-1,current=0;float fraction=0;float* scale=&g_AnimationTimeScale;unsigned flags=1;};
struct AnimationSpriteView {float width=16,height=32;};AnimationSpriteView sprite;
struct AnimationVmView {CameraVector scale;struct {unsigned value=0;}flags;void* unknown3ac=&sprite;};
void ExecuteAnimationVm(AnimationVmView*){}
struct Actor {struct{struct{CameraVector position;}world;}state;};
struct Master {Actor* Slot(int){return nullptr;}}master;Master* g_SecondaryMaster=&master;
struct References {CameraVector position;}references;References* g_SecondaryActorReferences=&references;
struct File {void CreatePositionedVmId(const CameraVector*,int,int){}}file;
struct Files {File* file;}files{&file};Files* g_SecondaryActorFiles=&files;
int g_SecondaryActorCollisionValues[10]{},g_SecondaryActorDifficulty=0,g_SecondaryCollisionCount=0;
void AddSecondaryCollisionValue(int){}void QueueSecondaryActorSound(int,float){}void IncrementSecondaryCollisionCount(){}
int CheckLaserPlayerCollision(const CameraVector*,float,float,float){return 0;}
float AddAngles(float,float);
struct SecondaryViewportPoint428850:CameraVector{int IsOutside(float,float)const;};
struct InfiniteParams {CameraVector position,velocity;float angle=0,angularVelocity=0,lengthCap=0,initialLength=0,width=0,speed=8;int delayFrames=0,growFrames=0,activeFrames=0,fadeFrames=0;unsigned flags=0;};
struct LineParams {float unknown010=0,unknown018=0;};
struct LaserBase {int state=0;StageTimerView timer,timer028,timer424;CameraVector position,velocity;float angle=0,unknown058=0,unknown05c=0,speed=0,unknown064=0;unsigned patternFlags=0;unsigned char unknown438[4]{};struct{StageTimerView timer;}patterns[18];AnimationVmView vm,vm2;
 int Unknown18(const CameraVector*,const CameraVector*,int,int){return 0;}
 void Unknown00(){}void Unknown28(){}void Unknown2c(){}void Unknown30(){}void Unknown34(){}void Unknown38(){}void Unknown3c(){}void Unknown40(){}void Unknown44(){}void Unknown48(){}void Unknown4c(){}
};
struct LaserInfiniteInf:LaserBase{InfiniteParams params;int Update();};
struct LaserLineInf:LaserBase{LineParams params;int Update();};
'''
    angle=(src/'AngleMath.cpp').read_text();angle=angle[angle.index('namespace\n{'):]
    timers=function((src/'StageTimerSet.cpp').read_text(),'SetStageTimer(')
    timers+=function((src/'StageTimer.cpp').read_text(),'AdvanceStageTimer(')
    timers+=function((src/'SecondaryActorMotion.cpp').read_text(),'OffsetSecondaryTimer(')
    cpp=header+angle+timers+infinite+line
    cpp+='void LaserInfinitePolarVector::SetPolar(float a,float n){x=std::cos(double(a))*n;y=std::sin(double(a))*n;}\n'
    cpp+='void LaserUpdatePolarVector::SetPolar(float a,float n){x=std::cos(double(a))*n;y=std::sin(double(a))*n;}\n'
    cpp+=function((src/'SecondaryViewport428850.cpp').read_text(),'SecondaryViewportPoint428850::IsOutside(')
    cpp+=r'''
template<class T>void output(int id,int frame,T& l,int ended){
 std::cout<<std::setprecision(9)<<id<<' '<<frame<<' '<<ended<<' '<<l.state<<' '<<l.position.x<<' '<<l.position.y<<' '<<l.position.z<<' '<<l.angle<<' '<<l.unknown058<<' '<<l.unknown05c<<' '<<l.unknown064<<' '<<l.timer.current<<' '<<l.timer.previous<<' '<<l.timer.fraction<<' '<<l.vm.scale.x<<' '<<l.vm.scale.y<<'\n';
}
int main(){int id,kind,duration;float scale,initial,speed;
 while(std::cin>>id>>kind>>duration>>scale>>initial>>speed){g_AnimationTimeScale=scale;
 if(kind==1){LaserInfiniteInf l;l.state=3;l.position={20,100,0};l.angle=.25f;l.unknown058=initial;l.unknown05c=2;l.speed=speed;
 l.params.lengthCap=320;l.params.width=48;l.params.angularVelocity=.001f;l.params.velocity={.125f,.25f,0};l.params.delayFrames=duration;l.params.growFrames=duration;l.params.activeFrames=duration;l.params.fadeFrames=duration;
 for(int t=0;t<1000;t++){int ended=l.Update();if(!ended)AdvanceStageTimer(&l.timer);output(id,t,l,ended);if(ended)break;}}
 else{LaserLineInf l;l.state=2;l.position={20,100,0};l.angle=.25f;l.unknown058=initial;l.unknown05c=48;l.speed=speed;l.unknown064=initial>0?.01f:0;l.velocity={float(std::cos(.25)*speed),float(std::sin(.25)*speed),0};l.params.unknown010=320;l.params.unknown018=duration;l.timer424.current=30;l.timer424.fraction=30;l.timer424.previous=29;
 for(int t=0;t<1000;t++){int ended=l.Update();if(!ended)AdvanceStageTimer(&l.timer);output(id,t,l,ended);if(ended)break;}}
 }}
'''
    lua=r'''
OriginalANM={new=function()return{data={sprites={[0]={[4]=16,[5]=32}}},sprite=0,scale={1,1},rotation={0,0,0},vars={}}end,interrupt=function()end,step=function()end}
local ffi=require('ffi');local L=dofile('mod/GAME/original/11/lasers.lua')
for line in io.lines(arg[1])do
 local values={};for n in line:gmatch('%S+')do values[#values+1]=tonumber(n)end
 local id,kind,duration,scale,initial,speed=unpack(values)
 local pool=L.new({random={},event=function()return true end,collision=function()return 0 end})
 local q=ffi.new(kind==0 and L.Line or L.Infinite);q.position[0],q.position[1]=20,100;q.angle=.25;q.lengthCap=320;q.initialLength=initial;q.width=48;q.speed=speed;q.sound=-1
 if kind==1 then q.angularVelocity=.001;q.velocity[0],q.velocity[1]=.125,.25;q.delay,q.grow,q.active,q.fade=duration,duration,duration,duration else q.endDistance=duration end
 L.spawn(pool,q,kind);local l=pool.head
 for frame=0,999 do
  L.update(pool,scale);local ended=pool.count==0 and 1 or 0
  local out={id,frame,ended,l.state,l.x,l.y,l.z,l.angle,l.length,l.width,l.travel,l.timer.current,l.timer.previous,l.timer.fraction,l.vm.scale[1],l.vm.scale[2]}
  -- C++的动画存储在本例为0；Lua绑定精灵后为1，结束前都由Update覆盖。
  if ended==1 and frame==0 then out[15],out[16]=0,0 end
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '));if ended==1 then break end
 end
end
'''
    inputs=[]
    for kind in (0,1):
        for duration in (0,1,7,60,500):
            for scale in (.5,.995,1,1.5):
                for initial in (0,16,340):
                    for speed in (0,3.25,8):inputs.append((len(inputs),kind,duration,scale,initial,speed))
    payload=''.join(' '.join(map(str,x))+'\n'for x in inputs).encode()
    with tempfile.TemporaryDirectory(prefix='th11-laser-reference-')as raw:
        temp=Path(raw);(temp/'check.cpp').write_text(cpp);(temp/'check.lua').write_text(lua);(temp/'inputs').write_bytes(payload)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'check.cpp','-o',temp/'check'])
        native=run([temp/'check'],input=payload).decode().splitlines();actual=run(['luajit',temp/'check.lua',temp/'inputs'],cwd=ROOT).decode().splitlines()
        assert len(native)==len(actual),(len(native),len(actual))
        max_error=0
        for left,right in zip(native,actual):
            a,b=list(map(float,left.split())),list(map(float,right.split()))
            for field,(x,y)in enumerate(zip(a,b)):
                max_error=max(max_error,abs(x-y))
                if (field in(0,1,2,3,11,12)and x!=y)or not math.isclose(x,y,abs_tol=2e-4,rel_tol=2e-6):
                    raise AssertionError(f'输入{inputs[int(a[0])]} 帧{a[1]} 字段{field}: C++={x}, Lua={y}')
    receipt={'scope':'两类原始Update函数；无命令、无碰撞、固定精灵；几何/状态/计时/缩放，不含清除、动画或游戏验收','cases':len(inputs),'frames':len(actual),'max_absolute_error':max_error,
      'source_commit':run(['git','-C',source,'rev-parse','HEAD']).decode().strip(),
      'source_files':{n:hashlib.sha256((src/n).read_bytes()).hexdigest()for n in('LaserInfiniteUpdate.cpp','LaserLineUpdate.cpp','SecondaryViewport428850.cpp','AngleMath.cpp','StageTimer.cpp','StageTimerSet.cpp','SecondaryActorMotion.cpp')},
      'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/lasers.lua').read_bytes()).hexdigest()}
    (ROOT/'tools/official-six/verification-th11-lasers.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11两类激光{len(inputs)}组/{len(actual)}帧与C++原函数通过；最大绝对差{max_error:g}')

if __name__=='__main__':main()
