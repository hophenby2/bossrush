#!/usr/bin/env python3
"""直接编译SecondaryDamage.cpp，对比射击/伤害区域/灵击叠加、限幅和采样时钟。"""
import argparse,hashlib,json,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function
HEADER=r'''
#include <cmath>
#include <cstdint>
#include <iostream>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct StageTimerView{int current=1,previous=0;int Elapsed(int n)const{return current!=previous&&current%n==0;}};
struct AnimationVmView{struct{unsigned value=0;}flags;float angle=0;CameraVector position;};
using SecondaryActorAnimationView=AnimationVmView;
struct Parameters{float width=8,height=8;int kind=0,script=0;int(*onHit)(void*,void*,const CameraVector*)=nullptr;};
struct Projectile{int state=0,damage=0;Parameters*parameters=nullptr;struct{CameraVector position;float speed=12;}motion;StageTimerView time;unsigned animationId=1;int hitSignalled=0,hitThisFrame=0;};
struct Region{int flags=0;StageTimerView time;int period=4;struct{CameraVector position;}motion;float angle=0,width=0,height=0,radius=80;int damage=20,accumulated=0,limit=999999;};
using SecondaryProjectileView=Projectile;using SecondaryProjectileParameters=Parameters;using SecondaryDamageRegionView=Region;
struct SecondaryDamageReferencesView{StageTimerView damageTime;Projectile projectiles[256];Region regions[32];};
struct SecondaryVector2{float x,y;};
void*g_SecondaryActorReferences=nullptr;int g_SecondaryActorScore=0,specialDamage=0,active=0;
struct Enemy{int active=0;}enemy;
Enemy*SecondaryActorEnemy(){enemy.active=active;return &enemy;}
AnimationVmView animation;
void SignalSecondaryProjectileHit(unsigned*){}
void ReleaseSecondaryAnimation(unsigned){}
AnimationVmView*ClearMissingAnimationId(unsigned*){return &animation;}
struct Id{unsigned value=1;};
Id CreateAnimationVmId(void*,int,int){return {};}
void PositionSecondaryDamageAnimation(CameraVector*,const CameraVector*){}
void QueueSecondaryActorSound(int,float){}
void AllocateSecondaryDamageRegion(SecondaryDamageReferencesView*,const CameraVector*,float,float,int,int){}
int SampleSecondarySpecialDamage(const CameraVector*,const float*){return specialDamage;}
'''
CPP=r'''
int main(){for(int kind=0;kind<=2;kind++)for(int damage:{-15,0,1,15,29,30,31,69,70,80,120,300})for(int tick:{0,1,4,5})for(int changed:{0,1})for(int region:{0,1})for(int special:{0,17,50}){
 SecondaryDamageReferencesView s{};g_SecondaryActorReferences=&s;g_SecondaryActorScore=0;specialDamage=special;active=special!=0;
 s.damageTime.current=tick;s.damageTime.previous=changed?tick-1:tick;
 Parameters p;p.kind=kind;auto&b=s.projectiles[0];b.state=1;b.parameters=&p;b.damage=damage;b.motion.position={0,100,0};
 auto&r=s.regions[0];r.flags=region?3:0;r.time.current=tick;r.time.previous=tick-1;r.motion.position={0,100,0};
 CameraVector pos{0,100,0};float extent[2]={16,16};int result=SampleSecondaryActorDamage(&pos,extent);
 std::cout<<kind<<' '<<damage<<' '<<tick<<' '<<changed<<' '<<region<<' '<<special<<' '<<result<<' '<<b.state<<' '<<b.damage<<' '<<g_SecondaryActorScore<<' '<<r.accumulated<<'\n';
}}
'''
LUA=r'''
OriginalANM={interrupt=function()return true end,new=function()return{rotation={0,0,0},children={}}end}
local C=dofile('mod/GAME/original/11/controller.lua')
for kind=0,2 do for _,damage in ipairs({-15,0,1,15,29,30,31,69,70,80,120,300})do for _,tick in ipairs({0,1,4,5})do for changed=0,1 do for region=0,1 do for _,special in ipairs({0,17,50})do
 local score=0;local b={state=1,damage=damage,x=0,y=100,z=0,speed=12,vm={rotation={0,0,0}},row={kind=kind,hitbox={8,8},hit_script=0}}
 local p={archive='fixture',shots={b},host={animation_random={},special_active=function()return special~=0 end,event=function()return true end}}
 local r={time={current=tick,previous=tick-1},period=4,x=0,y=100,radius=80,damage=20,accumulated=0,limit=999999}
 local c={time={current=tick,previous=changed==1 and tick-1 or tick},mode=1,player=p,regions=region==1 and {r}or {},special_active=special~=0,
 host={scene=function()return{spell_active=false}end,special_damage=function()return special end,event=function(name,_,n)if name=='damage_score'then score=score+n end;return true end}}
 local a={world={position={0,100,0}},extent={16,16}};local result=C.sample_damage(c,a)
 print(kind,damage,tick,changed,region,special,result,b.state,b.damage,score,r.accumulated)
end end end end end end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();source=a.source/'src/SecondaryDamage.cpp'
 raw=source.read_text();body=raw[raw.index('namespace\n{'):raw.index('int __stdcall CheckSecondaryActorCollision')]
 # 与本项无关的file句柄只作为创建新ANM的参数传过宿主边界。
 header=HEADER.replace('StageTimerView damageTime;Projectile','void*file=nullptr;StageTimerView damageTime;Projectile')
 with tempfile.TemporaryDirectory(prefix='th11-damage-reference-')as raw:
  temp=Path(raw);(temp/'ref.cpp').write_text(header+body+CPP);(temp/'check.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'ref.cpp','-o',temp/'ref'])
  left=run([temp/'ref']).decode().splitlines();right=run(['luajit',temp/'check.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right)
  for i,(l,r)in enumerate(zip(left,right)):
   if list(map(int,l.split()))!=list(map(int,r.split())):raise AssertionError(f'第{i}组：C++={l},Lua={r}')
 result=dict(scope='原作SecondaryDamage普通矩形采样；三种实际SHT弹种、伤害限幅、伤害区域、灵击加成与时钟门；不含圆弧/绘制',cases=len(left),source_commit=run(['git','-C',a.source,'rev-parse','HEAD']).decode().strip(),source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),runtime={n:hashlib.sha256((ROOT/'mod/GAME/original/11'/n).read_bytes()).hexdigest()for n in ('controller.lua','player.lua')})
 (ROOT/'tools/official-six/verification-th11-damage.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print('TH11伤害采样',len(left),'组原始C++与Lua完全一致')
if __name__=='__main__':main()
