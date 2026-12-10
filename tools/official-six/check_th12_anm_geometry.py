#!/usr/bin/env python3
"""TH12矩形顶点与渐变圆扇：直接编译原始构建循环，对照正式绘制数据。"""
import argparse,hashlib,json,math,re,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function

HEADER=r'''
#include <cmath>
#include <iostream>
#include <iomanip>
#define __forceinline inline
#define __stdcall
struct ScenePrimitivePoint{float x,y;void SetPolar(float a,float r){x=std::cos(double(a))*r;y=std::sin(double(a))*r;}};
struct ScenePrimitiveVertex{ScenePrimitivePoint position;float z,rhw;unsigned color;};
struct RenderBatchView{};
struct Storage{ScenePrimitiveVertex*next;};ScenePrimitiveVertex vertices[260];Storage storage{vertices};Storage*Buffer(RenderBatchView*){return&storage;}
'''
CPP=r'''
int main(){RenderBatchView renderer;for(float angle:{-100.f,-3.14159274f,-.7f,0.f,.5f,30.f})for(float width:{0.f,-3.5f,16.f,1000.f})for(float height:{0.f,-8.f,64.f}){
 RectanglePositions(vertices,12.5f,112.25f,width,height,angle);
 for(int n=0;n<4;n++)std::cout<<std::setprecision(9)<<vertices[n].position.x<<' '<<vertices[n].position.y<<'\n';
}for(float angle:{-100.f,-3.14159274f,-.7f,0.f,.5f,30.f})for(float radius:{0.f,-3.5f,16.f,1000.f})for(int count:{3,4,16,31,64,128}){
 circle(&renderer,0xff102030,12.5f,112.25f,radius,angle,count,0x00402010);
 for(int n=0;n<count+2;n++)std::cout<<std::setprecision(9)<<vertices[n].position.x<<' '<<vertices[n].position.y<<'\n';
}}
'''
LUA=r'''
local G=dofile('mod/GAME/original/12/anm_geometry.lua');local V=dofile('mod/GAME/original/modern_vm.lua');local f=V.f32
for _,angle in ipairs({-100,f(-3.14159274),f(-.7),0,.5,30})do for _,width in ipairs({0,-3.5,16,1000})do for _,height in ipairs({0,-8,64})do
 for _,p in ipairs(G.rectangle(12.5,112.25,width,height,angle,0xff102030,0x00402010))do print(string.format('%.9g %.9g',p[1],p[2]))end
end end end
for _,angle in ipairs({-100,f(-3.14159274),f(-.7),0,.5,30})do for _,radius in ipairs({0,-3.5,16,1000})do for _,count in ipairs({3,4,16,31,64,128})do
 for _,p in ipairs(G.circle(12.5,112.25,radius,angle,count,0xff102030,0x00402010))do print(string.format('%.9g %.9g',p[1],p[2]))end
end end end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();src=a.source/'src'
    rectangles=(src/'ScenePrimitiveRectangles.cpp').read_text();circles=(src/'ScenePrimitiveCircles.cpp').read_text();angles=(src/'AngleMath.cpp').read_text()
    body=circles[circles.index('    ScenePrimitiveVertex *v='):circles.index('    FlushRenderBatch')]
    code=HEADER+angles[angles.index('namespace'):]+function(rectangles,'RectanglePositions(')+'void circle(RenderBatchView*renderer,unsigned center,float x,float y,float radius,float angle,int count,unsigned edge){\n'+body+'}\n'+CPP
    with tempfile.TemporaryDirectory(prefix='th12-anm-geometry-')as raw:
        t=Path(raw);(t/'r.cpp').write_text(code);(t/'r.lua').write_text(LUA);run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r']);left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right);maximum=0
        for n,(l,r)in enumerate(zip(left,right)):
            for x,y in zip(map(float,l.split()),map(float,r.split())):
                maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,l,r)
    receipt=dict(vertices=len(left),max_absolute_error=maximum,source_files={name:hashlib.sha256((src/name).read_bytes()).hexdigest()for name in ('ScenePrimitiveRectangles.cpp','ScenePrimitiveCircles.cpp','AngleMath.cpp')},runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/anm_geometry.lua').read_bytes()).hexdigest(),scope='矩形与圆形扇顶点；底层x87极坐标原语替换为宿主double三角函数，不含原生绘制或像素验收')
    (ROOT/'tools/official-six/verification-th12-anm-geometry.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12动画原语',len(left),'顶点与原始C++对比通过，最大差',maximum)
if __name__=='__main__':main()
