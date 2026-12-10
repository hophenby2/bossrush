#!/usr/bin/env python3
"""直接编译TH12出生几何原始分支，对比九类阵列、随机消费和float舍入。"""
import argparse,hashlib,json,math,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run
from check_th11_motion import function
HEADER=r'''
#include <cmath>
#include <cstdint>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
struct CameraVector{float x=0,y=0,z=0;};
struct SessionActorRecordPolarPair{float x=0,y=0;void SetPolar(float a,float s){x=float(cos(a)*s);y=float(sin(a)*s);}};
struct SessionActorEmissionRequest{int descriptor=0,pattern=0,columns=1,rows=1;float speed=4.75f,minimumSpeed=.75f,angle=0,spread=.2f,offsetRadius=0;CameraVector position{17,122,0};};
struct Fields{float angle=0,speed=0;CameraVector position,velocity;};
using SessionActorRecordEmissionFields=Fields;
struct SessionActorFileRecordView{int state532=0;Fields fields;};
struct SessionActorFilesStorageView{SessionActorFileRecordView records[2001];SessionActorFileRecordView*nextRecord=records;};
Fields&EmissionFields(SessionActorFileRecordView*p){return p->fields;}
uint32_t g_TextRandomState=0;
uint32_t RandomNext32(uint32_t*p){return (++*p)*2654435761u;}
'''
CPP=r'''
int main(){SessionActorFilesStorageView owner;for(int kind=0;kind<9;kind++)for(int columns:{1,2,5,16})for(int rows:{1,2,3,7})for(float angle:{-3.f,-.7f,0.f,2.8f,1000.f})for(float radius:{0.f,12.f})for(int row=0;row<rows;row++)for(int column=0;column<columns;column++){
 SessionActorEmissionRequest r;r.pattern=kind;r.columns=columns;r.rows=rows;r.angle=angle;r.offsetRadius=radius;g_TextRandomState=0;
 CreateSessionActorRecord(&owner,&r,column,row,.7f);auto&s=owner.records[0].fields;
 std::cout<<std::setprecision(9)<<kind<<' '<<columns<<' '<<rows<<' '<<angle<<' '<<radius<<' '<<row<<' '<<column<<' '<<s.angle<<' '<<s.speed<<' '<<s.position.x<<' '<<s.position.y<<' '<<s.position.z<<' '<<g_TextRandomState<<' '<<s.velocity.x<<' '<<s.velocity.y<<'\n';
}}
'''
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local G=dofile('mod/GAME/original/12/emitters.lua')
for kind=0,8 do for _,columns in ipairs({1,2,5,16})do for _,rows in ipairs({1,2,3,7})do for _,angle in ipairs({-3,V.f32(-.7),0,V.f32(2.8),1000})do for _,radius in ipairs({0,12})do for row=0,rows-1 do for column=0,columns-1 do
 local r=ffi.new(G.Record);r.pattern,r.columns,r.rows,r.angle,r.spread,r.speed,r.minimumSpeed,r.offsetRadius=kind,columns,rows,angle,V.f32(.2),4.75,.75,radius;r.position.x,r.position.y=17,122
 local calls=0;local o=G.geometry(r,column,row,V.f32(.7),function()calls=calls+1;return calls*2654435761%4294967296 end)
 print(string.format('%d %d %d %.9g %.9g %d %d %.9g %.9g %.9g %.9g %.9g %d %.9g %.9g',kind,columns,rows,angle,radius,row,column,o.angle,o.speed,o.x,o.y,o.z,calls,o.vx,o.vy))
end end end end end end end
'''
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args();source=a.source/'src/SessionActorEmission.cpp';s=source.read_text()
 helper=function(s,'RandomEmissionRange(');body=s[s.index('int __stdcall CreateSessionActorRecord('):s.index('    float minimum =')]+"    reinterpret_cast<SessionActorRecordPolarPair *>(&self.velocity)->SetPolar(angle, speed);\n    return 0;\n}\n"
 angles=(a.source/'src/AngleMath.cpp').read_text();angles=angles[angles.index('namespace'):]
 with tempfile.TemporaryDirectory(prefix='th12-geometry-')as raw:
  t=Path(raw);(t/'r.cpp').write_text(HEADER+angles+helper+body+CPP);(t/'r.lua').write_text(LUA)
  run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r']);left=run([t/'r']).decode().splitlines();right=run(['luajit',t/'r.lua'],cwd=ROOT).decode().splitlines();assert len(left)==len(right);maximum=0
  for n,(l,r)in enumerate(zip(left,right)):
   for k,(x,y)in enumerate(zip(map(float,l.split()),map(float,r.split()))):
    if k<7 or k==12:assert x==y,(n,k,l,r)
    else:
     maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,k,l,r)
 receipt=dict(scope='TH12原始出生几何；九类阵列、两种偏移半径、五角度、16数量组合；不含对象指令及游戏验收',cases=len(left),max_absolute_error=maximum,source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/emitters.lua').read_bytes()).hexdigest())
 (ROOT/'tools/official-six/verification-th12-emitters.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12出生几何',len(left),'组原始C++对比通过，最大差',maximum)
if __name__=='__main__':main()
