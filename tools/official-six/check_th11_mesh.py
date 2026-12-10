#!/usr/bin/env python3
"""编译原始StageMesh重置和StageUpdate网格分支，核对坐标/颜色/相位/随机消费。"""
import argparse,hashlib,json,math,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function
HEADER=r'''
#include <cmath>
#include <cstdint>
#include <iostream>
#include <iomanip>
#include <vector>
#include <cstring>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct RenderVertex{float x=0,y=0,z=0,rhw=1;uint32_t color=0;float u=0,v=0;};
struct StageMeshView{int rows=0,columns=0;RenderVertex*vertices=nullptr;CameraVector*positions=nullptr;};
struct StageResourceView{StageMeshView*bindings=nullptr;int distortionMode=0;float minimumRadius=112,radius=192,phaseX=.37f,phaseY=-1.2f;};
StageMeshView*StageMesh(StageResourceView*s){return s->bindings;}
void PublishStageMesh(StageMeshView*){}
float NormalizeAngle(float x){const float pi=3.1415927410125732f,tau=6.2831854820251465f;while(x>pi)x-=tau;while(x< -pi)x+=tau;return x;}
void D3DXVec3Normalize(CameraVector*out,const CameraVector*in){auto p=*in;float n=std::sqrt(p.x*p.x+p.y*p.y+p.z*p.z);if(n==0)*out={};else*out={p.x/n,p.y/n,p.z/n};}
uint32_t g_TextRandomState=0;
uint32_t RandomNext32(uint32_t*p){return (++*p)*2654435761u;}
'''
CPP=r'''
int main(){for(int mode:{1,2})for(int rows:{4,13,17})for(int columns:{4,17,25}){
 StageResourceView s;s.distortionMode=mode;StageMeshView m;m.rows=rows;m.columns=columns;
 std::vector<RenderVertex>vertices(rows*columns);std::vector<CameraVector>positions(rows*columns);m.vertices=vertices.data();m.positions=positions.data();s.bindings=&m;g_TextRandomState=0;
 for(int frame=0;frame<120;frame++){
  update(&s);
  for(int i=0;i<rows*columns;i+=13){auto&v=vertices[i];auto&p=positions[i];std::cout<<std::setprecision(9)<<mode<<' '<<rows<<' '<<columns<<' '<<frame<<' '<<i<<' '<<v.x<<' '<<v.y<<' '<<v.color<<' '<<v.u<<' '<<v.v<<' '<<p.x<<' '<<p.y<<' '<<s.phaseX<<' '<<s.phaseY<<' '<<s.radius<<' '<<g_TextRandomState<<'\n';}
 }
}}
'''
LUA=r'''
local V=dofile('mod/GAME/original/modern_vm.lua')
local M=dofile('mod/GAME/original/11/mesh.lua')
for mode=1,2 do for _,rows in ipairs({4,13,17})do for _,columns in ipairs({4,17,25})do
 local m={mode=mode,rows=rows,columns=columns,minimum=112,radius=192,phase_x=V.f32(.37),phase_y=V.f32(-1.2)};local calls=0
 for frame=0,119 do
  M.stage(m,function()calls=calls+1;return calls*2654435761%4294967296 end)
  for i=1,rows*columns,13 do
   local v,p=m.vertices[i],m.positions[i]
   print(string.format('%d %d %d %d %d %.9g %.9g %.0f %.9g %.9g %.9g %.9g %.9g %.9g %.9g %d',mode,rows,columns,frame,i-1,v[1],v[2],v[6],v[4],v[5],p[1],p[2],m.phase_x,m.phase_y,m.radius,calls))
  end
 end
end end end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();src=a.source/'src'
 source=(src/'StageUpdate.cpp').read_text();helpers=source[source.index('namespace\n{'):source.index('static __forceinline StageMeshView')]
 helpers+=function(source,'StageSine(')
 mesh=(src/'StageMesh.cpp').read_text();reset=function(mesh,'MeshRowLimit(')+function(mesh,'ResetStageMesh(')
 body=source[source.index('    if (self->bindings)'):source.index('    self->reset300c =')]
 cpp=HEADER+helpers+reset+'void update(StageResourceView*self){CameraVector cameraOffset{};\n'+body+'}\n'+CPP
 with tempfile.TemporaryDirectory(prefix='th11-mesh-reference-')as raw:
  temp=Path(raw);(temp/'ref.cpp').write_text(cpp);(temp/'check.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'ref.cpp','-o',temp/'ref'])
  left=run([temp/'ref']).decode().splitlines();right=run(['luajit',temp/'check.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right)
  maximum=0
  for i,(l,r)in enumerate(zip(left,right)):
   ll,rr=list(map(float,l.split())),list(map(float,r.split()))
   for field,(x,y)in enumerate(zip(ll,rr)):
    if field in (0,1,2,3,4,7,15):assert x==y,(i,field,l,r)
    else:
     maximum=max(maximum,abs(x-y))
     if not math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6):raise AssertionError(f'第{i}行字段{field}: C++={l},Lua={r}')
 receipt=dict(scope='原作StageMesh重置与StageUpdate的两类网格；18尺寸组合、各120帧，每13个顶点采样；不含GPU绘制',sampled_vertices=len(left),max_absolute_error=maximum,source_commit=run(['git','-C',a.source,'rev-parse','HEAD']).decode().strip(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/11/mesh.lua').read_bytes()).hexdigest(),source_files={p:hashlib.sha256((src/p).read_bytes()).hexdigest()for p in ('StageUpdate.cpp','StageMesh.cpp')})
 (ROOT/'tools/official-six/verification-th11-mesh.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH11舞台网格',len(left),'个顶点采样通过；最大绝对差',maximum)
if __name__=='__main__':main()
