"""编译实际四边形批次提交分支，核对逐片颜色、旧整体染色和512片边界。"""
import argparse
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT/'android/native/quad_batch.inc').read_text(encoding='utf-8-sig')
BODY = SOURCE[SOURCE.index('    if (!lua_isnoneornil(L,9)) {'):
              SOURCE.index('    int previousDepth=-1;')]
PREFIX = r'''
#include <vector>
#include <array>
#include <algorithm>
#include <cassert>
#include <iostream>
using namespace std;
struct Color {int r,g,b,a;bool operator==(const Color& o)const{return r==o.r&&g==o.g&&b==o.b&&a==o.a;}};
struct Point {double x,y,z;void set(double a,double b,double c){x=a;y=b;z=c;}};
struct UV {double u,v;};
namespace cocos2d {
using Color4B=Color;
struct V3F_C4B_T2F {Point vertices;Color colors;UV texCoords;};
struct Quad {V3F_C4B_T2F p[4];};
struct TrianglesCommand {struct Triangles {V3F_C4B_T2F* verts;size_t vertCount;unsigned short* indices;size_t indexCount;};};
}
struct Texture {int getPixelsWide(){return 256;}int getPixelsHigh(){return 128;}};
struct Material {};
struct Data {Texture* texture;Material* mode;Color color;double value[38]{};bool visible=true;};
struct Batch {vector<Data> quads;};
struct Lua {size_t count;bool individual;Color tint;};
bool lua_isnoneornil(Lua* p,int i){return i==10&&p->individual;}
int luaL_checkint(Lua* p,int){return p->count;}
namespace lua {void _luaval_to_color4b(Lua* p,int,Color* out){*out=p->tint;}}
struct Device {void setDepthTest(bool b){assert(!b);}void setDepthWrite(bool b){assert(!b);}};
struct Renderer {
 vector<cocos2d::V3F_C4B_T2F> output;size_t commands=0;
 void updateRenderMode(Material*){}
 void renderTexture(Texture*,const cocos2d::TrianglesCommand::Triangles& tri){
  assert(tri.vertCount<=512*4&&tri.indexCount==tri.vertCount/4*6);
  output.insert(output.end(),tri.verts,tri.verts+tri.vertCount);commands++;
 }
};
struct Pool {array<cocos2d::Quad,512> q;auto* getLaserQuads(){return &q;}} LMP;
struct XRenderer {static unsigned short quadIndices512[512*6];};
unsigned short XRenderer::quadIndices512[512*6]{};
int submit(Lua* L,Batch* batch,Renderer* renderer,Device* deviceRenderer){
 double ix=7,iy=-3,iz=0,ox=0,oy=0,oz=0;
'''
SUFFIX = r'''
return -1;}
int main(){
 Texture texture[2];Material mode[2];Device device;
 for(int n:{0,1,511,512,513,1025})for(bool individual:{false,true})for(bool mixed:{false,true}){
  Batch batch;vector<Data> expected;
  for(int i=0;i<n;i++){
   Data q;q.texture=&texture[mixed?(i/37)%2:0];q.mode=&mode[mixed?(i/53)%2:0];
   q.color={i%256,(i*3)%256,(i*7)%256,(i*11)%256};q.visible=!mixed||i%29!=0;
   for(int j=0;j<4;j++){q.value[10+j*3]=i*10+j;q.value[11+j*3]=-i*10-j;q.value[12+j*3]=.5;}
   q.value[22]=11;q.value[23]=17;q.value[24]=139;q.value[25]=145;
   batch.quads.push_back(q);if(q.visible)expected.push_back(q);
  }
  Lua L{size_t(n),individual,{1,2,3,4}};Renderer renderer;
  assert(submit(&L,&batch,&renderer,&device)==0);
  assert(renderer.output.size()==expected.size()*4);
  const int order[]={0,1,3,2};
  for(size_t i=0;i<expected.size();i++)for(int j=0;j<4;j++){
   auto& v=renderer.output[i*4+j];auto& q=expected[i];int k=order[j];
   assert(v.colors==(individual?q.color:L.tint));
   assert(v.vertices.x==q.value[10+k*3]+7&&v.vertices.y==q.value[11+k*3]-3&&v.vertices.z==.5);
   assert(v.texCoords.u==q.value[k==0||k==3?22:24]/256&&v.texCoords.v==q.value[k<2?23:25]/128);
  }
  if(!mixed)assert(renderer.commands==(n+511)/512);
 }
 cout<<"PASS 实际C++四边形批次：逐片颜色/整体染色、材质切换、隐藏片、UV/顶点顺序及512片边界\n";
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--work-dir', type=Path, required=True)
    work = parser.parse_args().work_dir.resolve(); work.mkdir(parents=True, exist_ok=True)
    compiler = shutil.which('g++') or shutil.which('clang++')
    assert compiler, '需要主机C++编译器'
    source = work/'quad-colors.cpp'; source.write_text(PREFIX+BODY+SUFFIX, encoding='utf-8')
    exe = work/'quad-colors.exe'
    subprocess.run([compiler, '-std=c++17', '-O2', '-static', '-fno-use-linker-plugin',
                    str(source), '-o', str(exe)], check=True)
    subprocess.run([str(exe)], check=True)


if __name__ == '__main__':
    main()
