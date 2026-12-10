#!/usr/bin/env python3
"""原始TH12笛卡尔、圆与椭圆运动逐帧对比，保留百分之一像素量化。"""
import argparse,hashlib,json,math,re,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run

HEADER=r'''
#include <cmath>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct SecondaryMotionPair{float x=0,y=0;void SetPolar(float,float);};
struct SecondaryMotionView{CameraVector position,velocity;float speed=0,angle=0,radius=0,radialVelocity=0,tilt=0,ellipseRatio=0;unsigned flags=0;};
float NormalizeAngle(float);
'''
CPP=r'''
int main(){int id=0;for(int flags:{0,1,3})for(float angle:{-100.f,-3.14159274f,-.5f,0.f,1.5f,80.f})for(float tilt:{-7.f,0.f,.7f,9.f})for(float ratio:{0.f,.5f,1.f,2.f})for(float speed:{-.07f,0.f,.13f}){
 SecondaryMotionView s;s.position={12.25f,-20.75f,.125f};s.velocity={17.f,120.f,.25f};s.flags=flags;s.speed=speed;s.angle=angle;s.radius=48.5;s.radialVelocity=-.125;s.tilt=tilt;s.ellipseRatio=ratio;
 for(int frame=0;frame<90;frame++){
  AdvanceSecondaryMotion(&s);ComposeSecondaryMotion(&s);
  std::cout<<std::setprecision(9)<<id<<' '<<frame<<' '<<s.flags<<' '<<s.position.x<<' '<<s.position.y<<' '<<s.position.z<<' '<<s.velocity.x<<' '<<s.velocity.y<<' '<<s.velocity.z<<' '<<s.angle<<' '<<s.radius<<'\n';
 }++id;
}}
'''
LUA=r'''
local M=dofile('mod/GAME/original/12/actor_motion.lua');local V=dofile('mod/GAME/original/modern_vm.lua');local f=V.f32;local id=0
for _,flags in ipairs({0,1,3})do for _,angle in ipairs({-100,f(-3.14159274),-.5,0,1.5,80})do for _,tilt in ipairs({-7,0,f(.7),9})do for _,ratio in ipairs({0,.5,1,2})do for _,speed in ipairs({f(-.07),0,f(.13)})do
 local s=M.new(12.25,-20.75,.125);s.velocity={17,120,.25};s.flags,s.speed,s.angle,s.radius,s.radial_velocity,s.tilt,s.ellipse_ratio=flags,speed,angle,48.5,-.125,tilt,ratio
 for frame=0,89 do M.advance(s);M.compose(s);print(string.format('%d %d %d %.9g %.9g %.9g %.9g %.9g %.9g %.9g %.9g',id,frame,s.flags,s.position[1],s.position[2],s.position[3],s.velocity[1],s.velocity[2],s.velocity[3],s.angle,s.radius))end
 id=id+1
end end end end end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',required=True,type=Path);a=p.parse_args();src=a.source/'src'
    names=['AngleMath.cpp','SecondaryMotionMath.cpp','SecondaryMotionAngle.cpp','SecondaryMotionPolar.cpp','SecondaryMotion.cpp']
    source='\n'.join(re.sub(r'^#include[^\n]*\n','',(src/name).read_text(),flags=re.M)for name in names if name!='SecondaryMotionPolar.cpp')
    # arm64不能执行内联x87 FSINCOS；仅此底层原语换为宿主double三角函数。
    source='void SecondaryMotionPair::SetPolar(float a,float r){x=std::cos(double(a))*r;y=std::sin(double(a))*r;}\n'+source
    with tempfile.TemporaryDirectory(prefix='th12-actor-motion-')as raw:
        t=Path(raw);(t/'r.cpp').write_text(HEADER+source+CPP);(t/'r.lua').write_text(LUA)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r']);left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right);maximum=0
        for n,(l,r)in enumerate(zip(left,right)):
            for k,(x,y)in enumerate(zip(map(float,l.split()),map(float,r.split()))):
                if k<3:assert x==y,(n,k,l,r)
                else:
                    maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,k,l,r)
    receipt=dict(frames=len(left),max_absolute_error=maximum,source_files={name:hashlib.sha256((src/name).read_bytes()).hexdigest()for name in names},runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/actor_motion.lua').read_bytes()).hexdigest(),scope='笛卡尔、圆与椭圆运动内核；x87 FSINCOS原语替换为宿主double三角函数，不宣称x87逐位一致；不含运动指令、插值、场景、碰撞和游戏验收')
    (ROOT/'tools/official-six/verification-th12-actor-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12敌机运动',len(left),'帧与原始C++对比通过，最大差',maximum)
if __name__=='__main__':main()
