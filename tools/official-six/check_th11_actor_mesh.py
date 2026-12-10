#!/usr/bin/env python3
"""编译SecondaryActorUpdate圆场网格原始分支，与Lua逐顶点核对。"""
import argparse,hashlib,json,math,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function
from check_th11_mesh import HEADER
CPP=r'''
struct Actor{StageMeshView*mesh;float meshProgress=16,meshLimit=128,meshPhaseX=.37f,meshPhaseY=-1.2f;uint32_t meshColor;struct{CameraVector position;}world;};
struct Spell{int phase;}spell;
Spell*SecondaryActorSpell(){return &spell;}
'''
MAIN=r'''
int main(){for(int phase:{1,0xad})for(uint32_t color:{0xff40a080u,0x6060ff40u})for(float x:{-150.f,0.f,170.f}){
 Actor a;StageMeshView m;m.rows=m.columns=17;a.mesh=&m;a.meshColor=color;a.world.position={x,166,0};spell.phase=phase;
 std::vector<RenderVertex>vertices(289);std::vector<CameraVector>positions(289);m.vertices=vertices.data();m.positions=positions.data();
 for(int frame=0;frame<120;frame++){
  update(&a);
  for(int n=0;n<289;n+=13){auto&v=vertices[n];std::cout<<std::setprecision(9)<<phase<<' '<<uint32_t(color)<<' '<<x<<' '<<frame<<' '<<n<<' '<<v.x<<' '<<v.y<<' '<<v.color<<' '<<a.meshPhaseX<<' '<<a.meshPhaseY<<' '<<a.meshProgress<<'\n';}
 }
}}
'''
LUA=r'''
local V=dofile('mod/GAME/original/modern_vm.lua');local M=dofile('mod/GAME/original/11/mesh.lua')
for _,phase in ipairs({1,0xad})do for _,color in ipairs({0xff40a080,0x6060ff40})do for _,x in ipairs({-150,0,170})do
 local a={mesh_progress=16,mesh_limit=128,mesh_phase_x=V.f32(.37),mesh_phase_y=V.f32(-1.2),mesh_color=color,world={position={x,166,0}}};local m={rows=17,columns=17}
 for frame=0,119 do M.actor(m,a,phase)
  for n=1,289,13 do local v=m.vertices[n];print(string.format('%d %.0f %.9g %d %d %.9g %.9g %.0f %.9g %.9g %.9g',phase,color,x,frame,n-1,v[1],v[2],v[6]%4294967296,a.mesh_phase_x,a.mesh_phase_y,a.mesh_progress))end
 end
end end end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();src=a.source/'src'
 mesh=(src/'StageMesh.cpp').read_text();reset=function(mesh,'MeshRowLimit(')+function(mesh,'ResetStageMesh(')
 actor=(src/'SecondaryActorUpdate.cpp').read_text();body=actor[actor.index('    if (self->mesh)'):actor.index('    if (self->timer1558.current > 0)')]
 cpp=HEADER+reset+CPP+'void update(Actor*self){'+body+'}\n'+MAIN
 with tempfile.TemporaryDirectory(prefix='th11-actor-mesh-')as raw:
  t=Path(raw);(t/'r.cpp').write_text(cpp);(t/'r.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r'])
  left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right);maximum=0
  for n,(l,r)in enumerate(zip(left,right)):
   for k,(x,y)in enumerate(zip(map(float,l.split()),map(float,r.split()))):
    if k in(0,1,2,3,4,7):assert x==y,(n,k,l,r)
    else:
     maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,k,l,r)
 receipt=dict(scope='原作SecondaryActorUpdate圆场网格；普通/173号符卡、两组颜色、三位置、120帧；不含GPU绘制',sampled_vertices=len(left),max_absolute_error=maximum,source_sha256=hashlib.sha256((src/'SecondaryActorUpdate.cpp').read_bytes()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/11/mesh.lua').read_bytes()).hexdigest())
 (ROOT/'tools/official-six/verification-th11-actor-mesh.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH11圆场网格',len(left),'个原始顶点采样通过，最大差',maximum)
if __name__=='__main__':main()
