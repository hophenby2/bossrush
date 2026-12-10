#!/usr/bin/env python3
"""编译原始SpawnSecondaryPlayerDrop，核对物理槽池、满池、类别转换和消弹延迟。"""
import argparse,hashlib,json,math,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
HEADER=r'''
#include <cmath>
#include <cstdint>
#include <iostream>
#include <iomanip>
#include <cstring>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct SecondaryDropPolarVector{float x,y,z;void SetPolar(float a,float s){x=float(cos(a)*s);y=float(sin(a)*s);}};
struct Timer{int current=0;void SetFrame(int n){current=n;}};
struct AnimationVmView{unsigned char raw[0x430]{};int spriteIndex=0,script=0;};
struct SecondaryDropRecord{int state=0,kind=0,visibleKind=0,group=0;CameraVector position,velocity;Timer timer;float extra44c=0;AnimationVmView animation;};
struct SecondaryControllerDropManager{SecondaryDropRecord records[2198];int historyHead=0,historyCount=0;};
int sounds=0,effects=0,g_SecondaryPatternPower=0,g_SecondaryPatternMaximumPower=80;
struct AnimationFileView{void CreatePositionedVmId(const CameraVector*,int,int){effects++;}}file;
struct Files{AnimationFileView*file;}files{&file};
Files*g_SecondaryActorFiles=&files;
void QueueMeshEffectSound(int){sounds++;}
void ResetAnimationVm(AnimationVmView*a){*a={};}
void BindAnimationScript(AnimationFileView*,int n,AnimationVmView*a){a->script=n;}
'''
MAIN=r'''
int main(){for(int power:{0,80})for(int kind=1;kind<=11;kind++)for(float x:{-240.f,0.f,240.f})for(int blocked:{0,149,150}){
 auto m=new SecondaryControllerDropManager;sounds=effects=0;g_SecondaryPatternPower=power;
 for(int j=0;j<blocked;j++)m->records[j].state=1;
 for(int frame=0;frame<40;frame++){
  CameraVector pos{x,123.25f,0};SpawnSecondaryPlayerDrop(m,&pos,kind,0xffffffffu,-1.5707963705062866f,2.2f);
  int index=-1;if(kind==8)index=150+(m->historyHead+2047)%2048;else for(int j=blocked;j<150;j++)if(m->records[j].state)index=j;
  std::cout<<std::setprecision(9)<<power<<' '<<kind<<' '<<x<<' '<<blocked<<' '<<frame<<' '<<index<<' '<<m->historyHead<<' '<<m->historyCount<<' '<<sounds<<' '<<effects;
  if(index>=0){auto&o=m->records[index];std::cout<<' '<<o.state<<' '<<o.kind<<' '<<o.visibleKind<<' '<<o.group<<' '<<o.position.x<<' '<<o.position.y<<' '<<o.velocity.x<<' '<<o.velocity.y<<' '<<o.timer.current<<' '<<o.animation.script;}
  std::cout<<'\n';
 }delete m;
}}
'''
LUA=r'''
OriginalANM={new=function(_,_,script)return{script=script}end}
local I=dofile('mod/GAME/original/11/items.lua')
for _,power in ipairs({0,80})do for kind=1,11 do for _,x in ipairs({-240,0,240})do for _,blocked in ipairs({0,149,150})do
 local sounds,effects=0,0;local c={player={power=power,maximum_power=80}};local i=I.new(c,{}, {event=function(name)if name=='sound'then sounds=sounds+1 elseif name=='effect'then effects=effects+1 end end},3)
 for j=1,blocked do i.slots[j]={state=1}end
 for frame=0,39 do
  I.spawn(i,x,123.25,kind,-1.5707963705062866,2.200000047683716)
  local index=-1;if kind==8 then index=150+(i.head+2047)%2048 else for j=blocked+1,150 do if i.slots[j]and i.slots[j].state~=0 then index=j-1 end end end
  local output={power,kind,x,blocked,frame,index,i.head,i.history_count,sounds,effects}
  if index>=0 then local o=i.slots[index+1];for _,value in ipairs({o.state,o.kind,o.visible,o.delay or 0,o.x,o.y,o.vx,o.vy,o.time,o.vm and o.vm.script or 0})do output[#output+1]=value end end
  for j,v in ipairs(output)do output[j]=string.format('%.9g',v)end;print(table.concat(output,' '))
 end
end end end end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();src=a.source/'src/SecondaryPlayerDrop.cpp';s=src.read_text();body=s[s.index('namespace\n{'):]
 with tempfile.TemporaryDirectory(prefix='th11-items-')as raw:
  t=Path(raw);(t/'r.cpp').write_text(HEADER+body+MAIN);(t/'r.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r']);left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right)
  for n,(l,r)in enumerate(zip(left,right)):
   ll,rr=list(map(float,l.split())),list(map(float,r.split()));assert len(ll)==len(rr),(n,l,r)
   for k,(x,y)in enumerate(zip(ll,rr)):
    assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-7),(n,k,l,r)
 receipt=dict(scope='完整SecondaryPlayerDrop原始槽池分配；11类别、火力转换、满池、位置截断、消弹延迟；不含移动与绘制',cases=len(left),source_sha256=hashlib.sha256(src.read_bytes()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/11/items.lua').read_bytes()).hexdigest())
 (ROOT/'tools/official-six/verification-th11-item-spawn.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH11道具分配',len(left),'组原始C++对比通过')
if __name__=='__main__':main()
