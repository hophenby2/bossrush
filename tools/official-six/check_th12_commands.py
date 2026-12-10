#!/usr/bin/env python3
"""直接编译TH12原始发射指令；记录、变换槽、复制、难度与rank逐字节比较。"""
import argparse, hashlib, json, tempfile
from pathlib import Path
from check_th11_emitters import ROOT, run
from check_th11_motion import function

HEADER=r'''
#include <cstdint>
#include <cstring>
#include <cmath>
#include <iostream>
#define __forceinline inline
struct CameraVector{float x,y,z;};
'''
SUPPORT=r'''
using SecondaryConstructionRecord=SessionActorEmissionRequest;
template<class T>T&At(void*o,int offset){return*reinterpret_cast<T*>(static_cast<unsigned char*>(o)+offset);}
constexpr int SecondaryInstructionRecordVectorCount=8;
struct SecondaryInstructionRecordVectors{CameraVector values[16];};
struct SettingsView{int difficulty=0,rank=0;}g_SessionSettings;
struct ActorInstructionPair{float x,y;void SetPolar(float a,float r){x=cos(double(a))*r;y=sin(double(a))*r;}};
struct SessionActorEmissionHostFields{float minimumDistanceSquared=0;}files;
void*g_SecondaryActorFiles=&files;
struct SecondaryActorConstructionState{
 unsigned char prefix[0x48c]{};
 SessionActorEmissionRequest records[8]{};
 unsigned char unknown152c[16*12]{};
 unsigned char remainder[0x200]{};
 struct{CameraVector position{12.5f,-20.f,.25f};}world;
 void command(int op);
 int ReadIntArgument(int);
 float ReadFloatArgument(int);
};
double args[20];SessionActorEmissionRequest captured{};
struct Owner{void*current=nullptr;}ownerValue,*owner=&ownerValue;
int SecondaryActorConstructionState::ReadIntArgument(int i){return int(args[i]);}
float SecondaryActorConstructionState::ReadFloatArgument(int i){return float(args[i]);}
float ReadSecondaryFloatArgument(void*,int i){return float(args[i]);}
void EmitSessionActorRecords(SessionActorEmissionRequest*r){captured=*r;}
SettingsView&Settings(){return g_SessionSettings;}
'''
CPP=r'''
int main(){SecondaryActorConstructionState state;int op,n;
 while(std::cin>>op>>g_SessionSettings.difficulty>>g_SessionSettings.rank>>n){
  for(int i=0;i<n;i++)std::cin>>args[i];state.command(op);
  std::cout.write(reinterpret_cast<char*>(state.records),sizeof(state.records));
  std::cout.write(reinterpret_cast<char*>(state.unknown152c),sizeof(state.unknown152c));
  std::cout.write(reinterpret_cast<char*>(&captured),sizeof(captured));
 }
}
'''
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local G=dofile('mod/GAME/original/12/emitters.lua')
local difficulty,rank=0,0;local captured=ffi.new(G.Record)
local g=G.new({position=function()return{x=12.5,y=-20,z=.25}end,rank=function()return rank end,emit=function(r)ffi.copy(captured,r,ffi.sizeof(r))end})
local v=V.new({game=12,programs={main={}}},'main',{})
local out=assert(io.open(arg[2],'wb'))
for line in io.lines(arg[1])do
 local nums={};for n in line:gmatch('[^ ]+')do nums[#nums+1]=tonumber(n)end
 difficulty,rank=nums[2],nums[3];g.host.difficulty=difficulty
 local args={};for i=5,#nums do args[#args+1]={value=nums[i],type='f'}end
 assert(G.command(g,v,{op=nums[1],args=args}))
 out:write(ffi.string(g.records,8*ffi.sizeof(G.Record)),ffi.string(g.local_pos,96),ffi.string(g.offset,96),ffi.string(captured,ffi.sizeof(captured)))
end
out:close()
'''

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args()
    src=a.source/'src';original=(src/'SecondaryActorInstructions.cpp').read_text()
    record=(src/'SessionActorEmission.hpp').read_text();record=record[record.index('union SessionActorEmissionValue'):record.index('struct AnimationVmExecutionView;')]
    record+= (src/'SessionActorEmission.hpp').read_text().split('struct SessionActorEmissionRequest\n',1)[1].split('struct SessionActorRecordPolarPair',1)[0]
    # 保留原始请求定义，仅移除其不参与本检查的构造函数声明。
    union_end=record.index('};',record.index('struct SessionActorEmissionControl'))+2
    record=record[:union_end]+'\nstruct SessionActorEmissionRequest\n'+record[union_end:]
    record=record.replace('    SessionActorEmissionRequest();','')
    overlays=original[original.index('struct SessionActorEmissionControlAddressView'):original.index('template<class T>')]
    helpers='\n'.join(function(original,n) for n in ('__forceinline SessionActorEmissionRequest &Request(', '__forceinline SecondaryInstructionRecordVectors &RecordVectors(', '__forceinline int Add(', '__forceinline int Interpolate(', '__forceinline void SetEmissionPosition('))
    cases=original[original.index('    case 500:'):original.index('    case 414:')]
    command='''void SecondaryActorConstructionState::command(int op){
    SecondaryActorInstructionEmissionSpeedRecordView*selectedSpeedRecord;
    SecondaryActorInstructionEmissionRecordView*selectedEmissionRecord;
    int selectedIndex,selectedRank,selectedCount,secondArgument;unsigned selectedOffset;
    switch(op){'''+cases+'}}\n'
    rows=[]
    def emit(op,*values,difficulty=3,rank=0):rows.append((op,difficulty,rank,len(values),*values))
    for index in range(8):
        emit(500,index);emit(502,index,2+index,7);emit(503,index,1.25,-3.5);emit(504,index,.125,-.0625)
        emit(505,index,3.25,.5);emit(506,index,7,4);emit(507,index,8);emit(508,index,31,43)
        emit(523,index,0,25);emit(524,index,16);emit(525,index,-1000,15);emit(501,index)
        emit(525,index,71.25,82.5);emit(501,index)
        for control in range(18):emit(509,index,control,control%2,1<<control,-5,300,.0625,.125)
        emit(600,index,24,48,1.25,3.5);emit(601,index,8,15,32,63,128)
        emit(511,(index+1)%8,index);emit(501,(index+1)%8)
        for difficulty in range(5):
            emit(521,index,1.25,2.5,3.75,4.5,.25,.5,.75,1,difficulty=difficulty)
            emit(522,index,1,2,3,4,11,12,13,14,difficulty=difficulty)
        for rank in (-1024,-601,-600,-513,-512,-201,-200,-1,0,199,200,511,512,599,600,1024):
            for op in range(514,520):
                values=(1,2,3,4)if op in (516,519)else tuple(range(1,11))if op in(515,518)else tuple(range(1,7))
                emit(op,index,*values,rank=rank)
        emit(500,index)
    payload=''.join(' '.join(map(str,row))+'\n'for row in rows).encode()
    with tempfile.TemporaryDirectory(prefix='th12-command-')as raw:
        t=Path(raw);(t/'r.cpp').write_text(HEADER+record+SUPPORT+overlays+helpers+command+CPP);(t/'r.lua').write_text(LUA);(t/'inputs').write_bytes(payload)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'r.cpp','-o',t/'r'])
        expected=run([t/'r'],input=payload);run(['luajit',t/'r.lua',t/'inputs',t/'actual'],cwd=ROOT);actual=(t/'actual').read_bytes()
        if expected!=actual:
            offset=next((n for n,(x,y)in enumerate(zip(expected,actual))if x!=y),min(len(expected),len(actual)))
            stride=8*0x214+192+0x214;raise AssertionError((offset,rows[offset//stride],expected[offset:offset+16].hex(),actual[offset:offset+16].hex()))
    receipt=dict(commands=len(rows),bytes=len(actual),sha256=hashlib.sha256(actual).hexdigest(),source_sha256=hashlib.sha256(original.encode()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/emitters.lua').read_bytes()).hexdigest(),scope='原始发射指令500..525及600/601的记录、偏移、复制、五难度和rank；不代表完整游戏验收')
    (ROOT/'tools/official-six/verification-th12-commands.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12发射指令',len(rows),'条、',len(actual),'字节与原始C++一致')

if __name__=='__main__':main()
