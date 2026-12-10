#!/usr/bin/env python3
"""编译固定仓库的TH16发射指令，逐字节比较记录、游标、复制和难度/rank。"""
import argparse,hashlib,json,re,tempfile
from pathlib import Path
from check_th11_emitters import ROOT,run

HEADER=r'''
#include <cstdint>
#include <cstring>
#include <cmath>
#include <iostream>
using i32=int32_t;using u32=uint32_t;using u16=uint16_t;using i16=int16_t;using u8=uint8_t;using f32=float;
using EtAimMode=u16;using BulletExType=u32;
struct Float3{float x=0,y=0,z=0;Float3()=default;Float3(float a,float b,float c):x(a),y(b),z(c){}
Float3 operator+(const Float3&o)const{return Float3(x+o.x,y+o.y,z+o.z);}};
namespace D3DX{using VECTOR3=Float3;}using D3DXVECTOR3=Float3;
struct BulletOrigin{struct{float x,y;}xy;float enabled;};
struct BulletEx{float r,s,m,n;i32 a,b,c,d;u32 type;i32 slot;u32 string;};
'''
SUPPORT=r'''
struct EclFloatArgIndex{int value;};
double args[20];
struct {int difficulty=0,rank=0;}g_Globals;
struct Instr{int opcode;}instruction,*instr=&instruction;
struct Manager{float et_protect_range=0;void shoot_bullets(EnemyBulletShooter*); }manager,*g_BulletManager=&manager;
using BulletManager=Manager;
EnemyBulletShooter captured;
void Manager::shoot_bullets(EnemyBulletShooter*p){captured=*p;}
struct EnemyData{
 EnemyBulletShooter bullet_props[16];i32 et_ex_index[16]{};Float3 bullet_mgr_offsets[16]{};BulletOrigin bullet_mgr_origins[16]{};
 struct{Float3 pos{12.5f,-20.f,.25f};}final_pos;float et_protect_range=.25f;
 int get_int_arg(int n){return int(args[n]);}float get_float_arg(EclFloatArgIndex n){return float(args[n.value]);}
 void command(int op);
};
void polar(Float3*p,float a,float r){p->x=float(cos(double(a))*r);p->y=float(sin(double(a))*r);p->z=0;}
auto enemy_ecl_sincosmul_func(){return &polar;}
#define ECL_DIFF_ARG(get,first) (g_Globals.difficulty==0?get(first):g_Globals.difficulty==1?get(first+1):g_Globals.difficulty==2?get(first+2):get(first+3))
#define ECL_DIFF_FLOAT_ARG(first) (g_Globals.difficulty==0?get_float_arg(EclFloatArgIndex{first}):g_Globals.difficulty==1?get_float_arg(EclFloatArgIndex{first+1}):g_Globals.difficulty==2?get_float_arg(EclFloatArgIndex{first+2}):get_float_arg(EclFloatArgIndex{first+3}))
'''
CPP=r'''
int main(){EnemyData state;int op,n;memset(&captured,0,sizeof(captured));
while(std::cin>>op>>g_Globals.difficulty>>g_Globals.rank>>n){
 for(int i=0;i<n;i++)std::cin>>args[i];instruction.opcode=op;state.command(op);
 std::cout.write((char*)state.bullet_props,sizeof(state.bullet_props));
 std::cout.write((char*)state.bullet_mgr_offsets,sizeof(state.bullet_mgr_offsets));
 std::cout.write((char*)state.bullet_mgr_origins,sizeof(state.bullet_mgr_origins));
 std::cout.write((char*)state.et_ex_index,sizeof(state.et_ex_index));
 std::cout.write((char*)&captured,sizeof(captured));
}}
'''
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local G=dofile('mod/GAME/original/16/emitters.lua')
local rank=0;local captured=ffi.new(G.Record)
local g=G.new({position=function()return{x=12.5,y=-20,z=.25}end,rank=function()return rank end,
emit=function(r)ffi.copy(captured,r,ffi.sizeof(r))end})
local v=V.new({game=16,programs={main={}}},'main',{});local out=assert(io.open(arg[2],'wb'));local indices=ffi.new('int32_t[16]')
for line in io.lines(arg[1])do
 local nums={};for n in line:gmatch('[^ ]+')do nums[#nums+1]=tonumber(n)end
 g.host.difficulty,rank=nums[2],nums[3];local a={};for i=5,#nums do a[#a+1]={value=nums[i],type='f'}end
 assert(G.command(g,v,{op=nums[1],args=a}));for i=0,15 do indices[i]=g.next_ex[i]end
 out:write(ffi.string(g.records,16*ffi.sizeof(G.Record)),ffi.string(g.offsets,192),ffi.string(g.origins,192),ffi.string(indices,64),ffi.string(captured,ffi.sizeof(captured)))
end
out:close()
-- 可移植字符串引用保留独立所有权，复制给自身也不能丢失。
local function command(op,a)local args={};for _,value in ipairs(a)do args[#args+1]={value=value,type=type(value)=='number'and'f'or'z'}end;assert(G.command(g,v,{op=op,args=args}))end
command(600,{0});command(640,{0,2,'SubProgram'});command(614,{0,0});assert(g.strings[0][2]=='SubProgram')
command(614,{1,0});command(600,{0});assert(g.strings[1][2]=='SubProgram')
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);a=p.parse_args()
    header=(a.source/'src/Enemy.h').read_text();original=(a.source/'src/EnemyEcl.cpp').read_text()
    record=header[header.index('struct EnemyLaserTiming\n'):header.index('// ECL etOffset uses')]
    enums='enum{'+','.join(f'{name}={value}'for name,value in re.findall(r'(ECL_OP_\w+)\s*=\s*(\d+)',header))+'};\n'
    cases=original[original.index('    // etNew(slot)'):original.index('    // setNext(index')]
    start,end=cases.index('    // etExSub(et'),cases.index('    // laserNew(et')
    cases=cases[:start]+cases[end:]
    code=HEADER+record+enums+SUPPORT+'void EnemyData::command(int op){switch(op){'+cases+'default:std::abort();}}\n'+CPP
    rows=[]
    def emit(op,*values,difficulty=3,rank=0):rows.append((op,difficulty,rank,len(values),*values))
    for slot in range(16):
        emit(600,slot);emit(602,slot,31,7);emit(603,slot,1.25,-3.5);emit(604,slot,.125,-.0625)
        emit(605,slot,3.25,.5);emit(606,slot,7,4);emit(607,slot,12);emit(608,slot,31,43)
        emit(626,slot,.25,25);emit(627,slot,16);emit(628,slot,-1000,15);emit(601,slot)
        emit(628,slot,71.25,82.5);emit(601,slot)
        for index in range(18):emit(610,slot,index,index%2,1<<index,-5,300,41,-62,.0625,.125,.25,-.5)
        for index in range(17,-1,-1):emit(609,slot,index,index%2,1<<index,5,31,.25,-.5)
        for _ in range(20):emit(641,slot)
        for index in range(18):
            if index%2:emit(612,slot,index%2,1<<index,-5,300,41,-62,.0625,.125,.25,-.5)
            else:emit(611,slot,index%2,1<<index,-5,300,.0625,.125)
        emit(700,slot,24,48,1.25,3.5);emit(701,slot,8,15,32,63,128)
        emit(614,(slot+1)%16,slot);emit(601,(slot+1)%16)
        for difficulty in range(5):
            emit(624,slot,1.25,2.5,3.75,4.5,.25,.5,.75,1,difficulty=difficulty)
            emit(625,slot,1,2,3,4,11,12,13,14,difficulty=difficulty)
        for rank in(-1024,-601,-600,-513,-512,-201,-200,-1,0,199,200,511,512,599,600,1024):
            for op in range(617,623):
                values=(1,2,3,4)if op in(619,622)else tuple(range(1,11))if op in(618,621)else tuple(range(1,7))
                emit(op,slot,*values,rank=rank)
    payload=''.join(' '.join(map(str,row))+'\n'for row in rows).encode()
    with tempfile.TemporaryDirectory(prefix='th16-command-')as raw:
        t=Path(raw);(t/'reference.cpp').write_text(code);(t/'check.lua').write_text(LUA);(t/'inputs').write_bytes(payload)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',t/'reference.cpp','-o',t/'reference'])
        expected=run([t/'reference'],input=payload);run(['luajit',t/'check.lua',t/'inputs',t/'actual'],cwd=ROOT);actual=(t/'actual').read_bytes()
        if actual!=expected:
            offset=next((i for i,(x,y)in enumerate(zip(expected,actual))if x!=y),min(len(expected),len(actual)))
            stride=16*0x380+384+64+0x380
            raise AssertionError((offset,rows[offset//stride],offset%stride,expected[offset:offset+16].hex(),actual[offset:offset+16].hex()))
    receipt=dict(commands=len(rows),bytes=len(actual),sha256=hashlib.sha256(actual).hexdigest(),
        source_commit=run(['git','-C',a.source,'rev-parse','HEAD']).decode().strip(),
        source_sha256=hashlib.sha256(original.encode()).hexdigest(),runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/emitters.lua').read_bytes()).hexdigest(),
        scope='固定仓库C++发射指令；16槽、18变换、完整/后续参数、复制游标、五难度及rank，700/701激光记录；不包含弹池与激光出生。字符串用可移植引用独立检查，不作为原始指针字节对照。')
    (ROOT/'tools/official-six/verification-th16-commands.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 发射指令逐字节通过',len(rows),'条，',len(actual),'字节')
if __name__=='__main__':main()
