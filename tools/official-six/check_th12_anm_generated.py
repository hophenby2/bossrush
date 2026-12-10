#!/usr/bin/env python3
"""TH12原始GeneratedAnimation生成/更新：随机消费、半径漂移、33顶点与UV。"""
import argparse,hashlib,json,math,re,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function
HEADER=r'''
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct RandomStateView{unsigned short seed=0,unknown02=0;unsigned calls=0;}g_TextRandomState;
struct Runtime{unsigned flags=0;int criticalSections[11]{},criticalDepth[11]{};}g_MainRuntime;
void EnterCriticalSection(int*){}void LeaveCriticalSection(int*){}
struct GeneratedAnimationPolarPair{float x,y;void SetPolar(float a,float r){x=cos(double(a))*r;y=sin(double(a))*r;}};
struct GeneratedAnimationVertex{GeneratedAnimationPolarPair position;float z,rhw;unsigned color;float u,v;};
struct GeneratedAnimationStorage{GeneratedAnimationVertex vertices[33];unsigned char unknown39c[4];float radii[33],radiusChanges[32],textureDrift,secondaryTextureDrift;unsigned char unknown4ac[4];};
struct GeneratedAnimationVmView{unsigned color=0xff000000;CameraVector position,offset;GeneratedAnimationStorage*generated=nullptr;int(GeneratedAnimationVmView::*updateCallback)();int(GeneratedAnimationVmView::*drawCallback)();int UpdateGeneratedVertices();int DrawGeneratedVertices();};
struct SceneAnimationVmView{};struct RenderVertex{};void*g_RenderBatch=nullptr;
int DrawSceneAnimationVertexFan(void*,SceneAnimationVmView*,const RenderVertex*,unsigned){return 0;}
'''
CPP=r'''
int main(){for(unsigned seed:{0u,1u,12345u,65535u}){
 g_TextRandomState.seed=seed;g_TextRandomState.calls=0;GeneratedAnimationVmView vm;vm.position={12.5f,112.25f,0};CreateGeneratedAnimation(&vm);
 for(int frame=0;frame<90;frame++){
  vm.UpdateGeneratedVertices();auto*g=vm.generated;
  std::cout<<std::setprecision(9)<<seed<<' '<<frame<<' '<<g_TextRandomState.seed<<' '<<g_TextRandomState.calls<<' '<<g->textureDrift<<' '<<g->secondaryTextureDrift;
  for(int n=0;n<33;n++){auto&p=g->vertices[n];std::cout<<' '<<p.position.x<<' '<<p.position.y<<' '<<p.u<<' '<<p.v;}
  for(int n=0;n<31;n++)std::cout<<' '<<g->radii[n]<<' '<<g->radiusChanges[n];std::cout<<'\n';
 }free(vm.generated);
}}
'''
LUA=r'''
local G=dofile('mod/GAME/original/12/anm_generated.lua');local R=dofile('mod/GAME/original/12/random.lua')
for _,seed in ipairs({0,1,12345,65535})do
 local state=R.new(seed);local v={position={12.5,112.25,0},random=R.adapter(state)};v.generated_blob=G.new(v)
 for frame=0,89 do
  G.update(v);local g=v.generated_blob;local out={seed,frame,state.seed,state.calls,g.drift,g.secondary_drift}
  for n=1,33 do local p=g.vertices[n];for k=1,4 do out[#out+1]=p[k]end end
  for n=1,31 do out[#out+1]=g.radii[n];out[#out+1]=g.changes[n]end
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
 end
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();src=a.source/'src';source=src/'GeneratedAnimation.cpp'
    original=source.read_text();body=re.sub(r'^#include[^\n]*\n','',original,flags=re.M)
    # VC接受的多词函数式转换改成等价标准C++写法，适配本机Clang。
    random=function((src/'Random.cpp').read_text(),'RandomNext32(').replace('unsigned int(high)','static_cast<unsigned int>(high)')
    with tempfile.TemporaryDirectory(prefix='th12-generated-')as raw:
        t=Path(raw);(t/'r.cpp').write_text(HEADER+random+body+CPP);(t/'r.lua').write_text(LUA);run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r']);left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right);maximum=0
        for n,(l,r)in enumerate(zip(left,right)):
            for k,(x,y)in enumerate(zip(map(float,l.split()),map(float,r.split()))):
                if k<4:assert x==y,(n,k,l,r)
                else:
                    maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,k,x,y)
    receipt=dict(frames=len(left),vertices=len(left)*33,max_absolute_error=maximum,source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/anm_generated.lua').read_bytes()).hexdigest(),scope='原始生成/更新循环、随机状态/计数、半径、UV；极坐标使用宿主double三角函数，不宣称x87逐位一致，也不代表原生画面验收')
    (ROOT/'tools/official-six/verification-th12-anm-generated.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12生成动画',len(left),'帧、',len(left)*33,'顶点与原始C++对比通过，最大差',maximum)
if __name__=='__main__':main()
