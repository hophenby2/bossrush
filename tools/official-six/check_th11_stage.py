#!/usr/bin/env python3
"""七面原始STD直接驱动上游StageScript/StageTween，对照正式Lua镜头和雾状态。"""
import argparse,hashlib,importlib.util,json,math,struct,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run

def stripped(path):return '\n'.join(l for l in path.read_text().splitlines()if not l.startswith('#include'))
HEADER=r'''
#include <cmath>
#include <cstdint>
#include <cstring>
#include <iostream>
#include <iomanip>
#include <fstream>
#include <vector>
#include <map>
#define __stdcall
#define __fastcall
#define __cdecl
#define __forceinline inline
#define __declspec(x)
#define __assume(x)
float g_AnimationTimeScale=1;
struct CameraVector {float x=0,y=0,z=0;};
struct StageTimerView {
 int previous=0,current=0;float fraction=0;float*scale=&g_AnimationTimeScale;unsigned flags=1;
 void SetFrame(int v){current=0;fraction=0;previous=v;}
};
struct StageVectorTween {CameraVector initial,target,control1,control2;StageTimerView time;int duration=0,mode=0;};
struct StageFogView {float start=0,end=0,channels[4]{};uint32_t packed=0;void Pack();StageFogView operator+(const StageFogView&)const;StageFogView operator-(const StageFogView&)const;StageFogView operator*(float)const;};
struct StageFogTween {StageFogView initial,target,control1,control2;StageTimerView time;int duration=0,mode=0;};
struct StageScriptInstruction {int frame;short opcode,byteSize;union {int words[11];float values[11];}args;};
struct StageScriptStateView {unsigned char unknown000[0x20]{};unsigned char oscillator=0;unsigned char unknown021[3]{};StageTimerView oscillatorTime,scriptTime;StageScriptInstruction*instruction=nullptr;StageVectorTween targetTween,positionTween;StageFogTween fogTween;};
struct CameraView {CameraVector position,targetOffset,eyeOffset,up;float fieldOfView=0;};
struct StageCameraView {CameraView view;CameraVector updateOffset;float fogStart=0,fogEnd=0,channels[4]{};uint32_t fogColor=0;};
struct AnimationVmView {struct{unsigned value=1;}flags;unsigned char unknown[0x430]{};};
struct AnimationFileView {};
struct VmBindingBlockView {int rows,columns,flags;};
struct StageScriptMesh:VmBindingBlockView {StageScriptMesh(int r,int c,int f){rows=r;columns=c;flags=f;}};
void ReleaseVmBindingBlock(VmBindingBlockView*){}
std::map<void*,int> overlays;
void ResetAnimationVm(AnimationVmView*v){overlays[v]=-1;v->flags.value=1;}
void BindAnimationScript(AnimationFileView*,int script,AnimationVmView*v){overlays[v]=script;}
struct StageResourceView {StageScriptStateView state;unsigned char*section008=nullptr;void*animation=nullptr;AnimationVmView vms180[8];StageCameraView camera;VmBindingBlockView*bindings=nullptr;float minimumRadius=0,radius=0,phaseX=0,phaseY=0;unsigned unknown301c=0;int distortionMode=0;};
unsigned char g_MainRuntime[0x1000]{};
float NormalizeAngle(float a){const float pi=3.1415927410125732f;while(a>pi)a-=2*pi;while(a< -pi)a+=2*pi;return a;}
StageFogView StepStageFogTween(StageFogTween*);
'''
CPP=r'''
int main(int argc,char**argv){
 std::ifstream file(argv[1],std::ios::binary);std::vector<unsigned char>data((std::istreambuf_iterator<char>(file)),{});
 uint32_t start;memcpy(&start,data.data()+8,4);std::map<int,int>addresses;int i=1;
 for(int p=start;p+8<=int(data.size());){short size;memcpy(&size,data.data()+p+6,2);if(size==-1)break;addresses[p-start]=i++;p+=size;}
 for(float scale:{.5f,.995f,1.f,1.5f}){
  g_AnimationTimeScale=scale;StageResourceView s{};overlays.clear();s.section008=data.data()+start;s.state.instruction=reinterpret_cast<StageScriptInstruction*>(s.section008);
  s.camera.view.position={0,0,-600};s.camera.view.targetOffset={0,300,600};s.camera.view.up={0,1,0};s.camera.view.fieldOfView=.5235987901687622f;
  for(int frame=0;frame<12000;frame++){
   ExecuteStageScript(&s);
   if(frame%4)continue;
   auto&v=s.camera.view;auto&t=s.state;auto&fog=*reinterpret_cast<StageFogView*>(&s.camera.fogStart);
   std::cout<<std::setprecision(9)<<scale<<' '<<frame<<' '<<addresses[int(reinterpret_cast<unsigned char*>(t.instruction)-s.section008)]<<' '<<t.scriptTime.current<<' '<<t.scriptTime.fraction;
   for(auto p:{v.position,v.targetOffset,v.up,v.eyeOffset})std::cout<<' '<<p.x<<' '<<p.y<<' '<<p.z;
   std::cout<<' '<<v.fieldOfView<<' '<<fog.start<<' '<<fog.end;
   for(float c:fog.channels)std::cout<<' '<<c;
   std::cout<<' '<<int(t.oscillator)<<' '<<t.oscillatorTime.current<<' '<<t.oscillatorTime.fraction<<' '<<s.distortionMode<<' '<<s.radius;
   for(int slot=0;slot<8;slot++){auto*vm=&s.vms180[slot];std::cout<<' '<<(overlays.count(vm)&&(vm->flags.value&1)?overlays[vm]:-1);}
   std::cout<<'\n';
  }
  delete s.bindings;
 }
}
'''
LUA=r'''
local B=dofile('mod/GAME/original/11/stage.lua')
local data=dofile(arg[1])
for _,scale in ipairs({.5,.995,1,1.5})do
 local s=B.state(data,{})
 s.new_vm=function(id)return {id=id,visible=true}end
 for frame=0,11999 do
  B.script(s,scale)
  if frame%4==0 then
   local row={scale,frame,s.pc,s.time.current,s.time.fraction}
   for _,p in ipairs({s.position,s.direction,s.up,s.eyeOffset})do for _,n in ipairs(p)do row[#row+1]=n end end
   row[#row+1]=s.fov[1];row[#row+1]=s.raw_fog[5];row[#row+1]=s.raw_fog[6]
   for i=1,4 do row[#row+1]=s.raw_fog[i]end
   row[#row+1]=s.oscillator;row[#row+1]=s.oscillator_time.current;row[#row+1]=s.oscillator_time.fraction
   row[#row+1]=s.mesh and s.mesh.mode or 0;row[#row+1]=s.mesh and s.mesh.radius or 0
   for i=1,8 do row[#row+1]=s.overlays[i]and s.overlays[i].visible and s.overlays[i].id or -1 end
   local out={};for i,n in ipairs(row)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
  end
 end
end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args();src=a.source/'src'
 cpp=HEADER+stripped(src/'StageEasing.cpp')+stripped(src/'StageTween.cpp')+stripped(src/'StageScript.cpp')+CPP
 total=0;max_error=0
 with tempfile.TemporaryDirectory(prefix='th11-stage-reference-')as raw:
  temp=Path(raw);(temp/'ref.cpp').write_text(cpp);(temp/'check.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'ref.cpp','-o',temp/'ref'])
  for n in range(1,8):
   original=a.inputs/'th11'/f'stage{n:02}.std';data=ROOT/'mod/GAME/original/11/std'/f'stage{n:02}.lua'
   left=run([temp/'ref',original]).decode().splitlines();right=run(['luajit',temp/'check.lua',data],cwd=ROOT).decode().splitlines();assert len(left)==len(right)
   for line,(x,y)in enumerate(zip(left,right)):
    xx,yy=list(map(float,x.split())),list(map(float,y.split()));assert len(xx)==len(yy)
    for field,(l,r)in enumerate(zip(xx,yy)):
     max_error=max(max_error,abs(l-r))
     if not math.isclose(l,r,abs_tol=1e-5,rel_tol=2e-6):raise AssertionError(f'舞台{n}第{line}行字段{field}: C++={x},Lua={y}')
   total+=len(left);print('舞台',n,'对照',len(left),'个采样帧通过',flush=True)
 receipt=dict(scope='原始七面STD直接执行StageScript/StageTween；4倍率每4帧采样；不含StageUpdate网格与原生绘制',source_commit=run(['git','-C',a.source,'rev-parse','HEAD']).decode().strip(),sampled_frames=total,max_absolute_error=max_error,runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/11/stage.lua').read_bytes()).hexdigest(),source_files={name:hashlib.sha256((src/name).read_bytes()).hexdigest()for name in ('StageScript.cpp','StageTween.cpp','StageEasing.cpp')})
 (ROOT/'tools/official-six/verification-th11-stage.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
 print(total,'个镜头/雾/叠层采样帧通过，最大绝对差',max_error)
if __name__=='__main__':main()
