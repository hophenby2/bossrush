#!/usr/bin/env python3
"""将原作矩形/圆形/激光命中与探测函数直接编译，对照本作自机判定。"""
import argparse,hashlib,json,random,tempfile
from pathlib import Path
from check_th11_emitters import run,ROOT
from check_th11_motion import function


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',required=True,type=Path)
    source=ap.parse_args().source;src=source/'src'
    header=r'''
#include <cmath>
#include <iostream>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct Shape{float radius=0;}shape;
struct SecondaryPlayerControllerView{CameraVector position,minimum,maximum,halfSize;int mode=0;unsigned flags=0;struct{int current=0;}statusTime;Shape* shape;int status=0;}player;
using SecondaryCollisionReferencesView=SecondaryPlayerControllerView;
struct Hud{union{int blocked;int dialogue;};}hud;
using SecondaryControllerHudView=Hud;using SecondaryCollisionHudView=Hud;using SecondaryGameplayHudView=Hud;
SecondaryPlayerControllerView* g_SecondaryActorReferences=&player;Hud* g_SecondaryActorHud=&hud;
int collisions=0;void BeginSecondaryCollision(SecondaryCollisionReferencesView* p){collisions++;p->mode=4;}
'''
    rectangle=function((src/'SecondaryPlayerRectangle.cpp').read_text(),'CheckSecondaryPlayerRectangle(')
    circle=function((src/'SecondaryDamage.cpp').read_text(),'CheckSecondaryActorCollision(')
    beam=(src/'LaserPlayerCollision.cpp').read_text();beam=beam[beam.index('namespace\n{'):]
    probe=function((src/'LaserPlayerOverlap.cpp').read_text(),'ProbeLaserPlayerOverlap(')
    cpp=header+rectangle+circle+beam+probe+r'''
int main(){int id,kind,mode,flags,status,blocked,character;float x,y,width,height,angle,length;
 while(std::cin>>id>>kind>>mode>>flags>>status>>blocked>>character>>x>>y>>width>>height>>angle>>length){
 float half=character?1.75f:1.f;shape.radius=half*2;player.shape=&shape;player.position={50,200,0};player.halfSize={half,half,5};player.minimum={50-half,200-half,-5};player.maximum={50+half,200+half,5};player.mode=mode;player.flags=flags;player.status=player.statusTime.current=status;hud.blocked=blocked;collisions=0;CameraVector point{x,y,0};float extent[2]={width,height};int result;
 if(kind==0)result=CheckSecondaryPlayerRectangle(extent,&point);
 else if(kind==1)result=CheckSecondaryActorCollision(&point,width);
 else if(kind==2)result=CheckLaserPlayerCollision(&point,angle,width,length);
 else result=ProbeLaserPlayerOverlap(&point,angle,width,length);
 std::cout<<id<<' '<<result<<' '<<player.mode<<' '<<collisions<<'\n';
 }}
'''
    lua=r'''
OriginalANM={new=function()return{vars={},children={}}end}
local C=dofile('mod/GAME/original/11/controller.lua');local R=dofile('mod/GAME/original/11/random.lua')
for line in io.lines(arg[1])do
 local v={};for n in line:gmatch('%S+')do v[#v+1]=tonumber(n)end
 local id,kind,mode,flags,status,blocked,character,x,y,width,height,angle,length=unpack(v)
 local hits=0;local c=C.new(character*3,{random=R.adapter(R.new(0)),scene=function()return{head=nil}end,blocked=function()return blocked~=0 end,event=function(name)if name=='collision_effect'then hits=hits+1 end;return true end},{power=0,lives=8})
 c.mode,c.flags,c.status.current,c.blocked=mode,flags,status,blocked~=0;c.player.x,c.player.y=50,200
 local result
 if kind==0 then result=C.rectangle(c,x,y,width,height)
 elseif kind==1 then result=C.circle(c,x,y,width)
 else result=C.laser(c,{angle=angle},x,y,width,length,kind==3)end
 print(id,result,c.mode,hits)
end
'''
    inputs=[]
    rng=random.Random(20261209)
    for kind in range(4):
        for character in range(2):
            for mode in range(5):
                for flags in (0,2):
                    for status in (0,1,120):
                        for blocked in (0,1):
                            for offset in(-60,-24,-8,-1,0,1,8,24,60):
                                inputs.append((len(inputs),kind,mode,flags,status,blocked,character,50+offset,200+offset*.25,8,8,.25,90))
    for _ in range(3000):
        inputs.append((len(inputs),rng.randrange(4),rng.randrange(5),rng.choice((0,2)),rng.choice((0,1,120)),rng.randrange(2),rng.randrange(2),rng.uniform(-100,200),rng.uniform(0,400),rng.uniform(0,64),rng.uniform(0,64),rng.uniform(-3.14,3.14),rng.uniform(0,400)))
    payload=''.join(' '.join(map(str,a))+'\n'for a in inputs).encode()
    with tempfile.TemporaryDirectory(prefix='th11-collision-reference-')as raw:
        temp=Path(raw);(temp/'check.cpp').write_text(cpp);(temp/'check.lua').write_text(lua);(temp/'inputs').write_bytes(payload)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'check.cpp','-o',temp/'check'])
        native=run([temp/'check'],input=payload).decode().splitlines();actual=run(['luajit',temp/'check.lua',temp/'inputs'],cwd=ROOT).decode().splitlines()
        assert len(native)==len(actual)==len(inputs)
        for i,(a,b)in enumerate(zip(native,actual)):
            if list(map(int,a.split()))!=list(map(int,b.split())):raise AssertionError(f'{inputs[i]} C++={a} Lua={b}')
    receipt={'scope':'四个原作判定函数，返回值、状态转移与命中触发；不含自机移动/资源/动画','cases':len(inputs),
        'source_commit':run(['git','-C',source,'rev-parse','HEAD']).decode().strip(),
        'source_files':{n:hashlib.sha256((src/n).read_bytes()).hexdigest()for n in('SecondaryPlayerRectangle.cpp','SecondaryDamage.cpp','LaserPlayerCollision.cpp','LaserPlayerOverlap.cpp')},
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/controller.lua').read_bytes()).hexdigest()}
    (ROOT/'tools/official-six/verification-th11-collision.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11四类判定{len(inputs)}组与原始C++返回值及触发状态完全一致')

if __name__=='__main__':main()
