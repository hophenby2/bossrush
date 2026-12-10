#!/usr/bin/env python3
"""编译上游完整enemy.cpp，与Lua的25槽及全部有序请求逐帧对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <cstdio>
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>
#define near
#define far
#define pascal
#define __seg
#define PAGE_COUNT 2
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_TOP 16
#define PLAYFIELD_BOTTOM 384
#define RES_Y 400
#define V_WHITE 15
#define IT_BOMB 2
#define RANK_EASY 0
#define RANK_HARD 2
#define RANK_LUNATIC 3
using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using pixel_t=int16_t;using main_patnum_t=int16_t;
struct screen_point_t{int16_t x,y;};
enum bullet_group_or_special_motion_t{BG_1_AIMED=25};
int16_t rank,page_back,page_front,scroll_line,tile_rows_scrolled,stage_id;uint8_t scroll_speed_this_frame=1;
bool midboss_active=false,player_is_hit=false;screen_point_t player_topleft{};int16_t player_left_on_page[2]{};
int16_t shot_target_left,shot_target_top;uint32_t score_delta=0;unsigned clock_frame,damage_period;
uint8_t randring[256],randring_p=0;uint64_t random_samples=0;
uint8_t randring2_next8(){auto i=randring_p++;++random_samples;return randring[i];}
uint16_t randring2_next16(){auto i=randring_p++;++random_samples;return randring[i]+(i==255 ? randring_p : randring[i+1])*256;}
uint32_t event_hash;unsigned event_count;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}
void event(int16_t kind,int16_t a=0,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0,int16_t f=0,int16_t g=0){
 for(auto n:{kind,a,b,c,d,e,f,g}){hash_byte(event_hash,uint16_t(n)&255);hash_byte(event_hash,uint16_t(n)>>8);}++event_count;
}
void snd_se_play(int16_t n){event(1,n);}
void bullets_add_pellet(int16_t x,int16_t y,uint8_t a,uint8_t g,int16_t s){event(2,x,y,a,g,s);}
void bullets_add_16x16(int16_t x,int16_t y,uint8_t a,bullet_group_or_special_motion_t g,int16_t p,int16_t s){event(3,x,y,a,g,p,s);}
void tile_ring_set_and_put_both_8(int16_t x,int16_t y,int16_t p){event(4,x,y,p);}
void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(5,x,y,w,h);}
void items_add(int16_t x,int16_t y,int16_t t){event(6,x,y,t);}
void items_add_semirandom(int16_t x,int16_t y){event(6,x,y,-1);}
void sparks_add(int16_t x,int16_t y,int16_t speed,int16_t count,bool unused){event(7,x,y,speed,count,unused);}
void super_roll_put(int16_t x,int16_t y,int16_t p){event(8,x,y,p,0);}
void super_roll_put_1plane(int16_t x,int16_t y,int16_t p,int16_t,unsigned){event(8,x,y,p,1);}
unsigned super_plane(unsigned n){return n;}
int16_t shots_hittest(int16_t x,int16_t y,int16_t,int16_t){return damage_period && clock_frame%damage_period==0 ? uint16_t(x+y+clock_frame)%32 : 0;}
uint16_t super_patsize[65536];uint8_t map[320];std::vector<uint8_t>input;size_t input_at;
int16_t map_length;uint8_t stage_formation_script_count,stage_formation_scripts[40][64]{};
void file_ropen(const char*){input_at=0;}void file_close(){}
void file_read(void*p,size_t n){if(n>input.size()-input_at)throw std::runtime_error("file");memcpy(p,input.data()+input_at,n);input_at+=n;}
void*hmem_allocbyte(size_t n){void*p=malloc(n+512);memset(p,0xa5,n+512);return p;}void hmem_free(void*p){free(p);}
const int STAGE_FORMATION_SCRIPT_SIZE=64;
unsigned opcode_counts[256]{};
'''
MATH=r'''
int16_t angle16(int16_t x,int16_t y){
 uint16_t ax=x<0 ? -int(x) : x,ay=y<0 ? -int(y) : y;unsigned a;
 if(!ax&&!ay)return 0;if(ax==ay)a=32;
 else{bool major=int16_t(ax)<int16_t(ay);unsigned den=major ? ay : ax,num=(major ? ax : ay)*256;
 if(!den||num/den>65535)throw std::runtime_error("iatan2 divide");a=AtanTable8[(num/den)&255];if(major)a=64-a;}
 if(x<0)a=128-a;if(y<0)a=256-a;return a&255;
}
void vector2(int16_t&x,int16_t&y,uint8_t a,int16_t r){x=(int32_t(r)*CosTable8[a])>>8;y=(int32_t(r)*SinTable8[a])>>8;}
void vector2_between_plus(int16_t x1,int16_t y1,int16_t x2,int16_t y2,uint8_t a,int16_t&x,int16_t&y,int16_t r){
 vector2(x,y,uint8_t(angle16(int16_t(x2-x1),int16_t(y2-y1))+a),r);
}
'''
MAIN=r'''
static_assert(sizeof(enemy_t)==38,"enemy wire layout");
int main(int argc,char**argv){
 if(argc!=5)return 2;rank=std::stoi(argv[2]);unsigned frames=std::stoul(argv[3]);damage_period=std::stoul(argv[4]);
 for(unsigned i=0;i<65536;++i)super_patsize[i]=0x0420;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(stage_id=0;stage_id<6;++stage_id){
  std::ifstream file(std::string(argv[1])+"/stage"+std::to_string(stage_id)+".dt1",std::ios::binary);
  input.assign(std::istreambuf_iterator<char>(file),{});stage_data_load();sub_16A6B();
  for(clock_frame=0;clock_frame<frames;++clock_frame){
   page_back=clock_frame%2;page_front=1-page_back;tile_rows_scrolled=clock_frame/8;scroll_line=clock_frame%400;
   midboss_active=clock_frame/512%4==3;player_topleft={int16_t(200+(int(clock_frame/64%5)-2)*24),320};
   player_left_on_page[page_front]=player_topleft.x;player_is_hit=false;event_hash=2166136261u;event_count=0;
   sub_17979();sub_16D9B();sub_1766E();uint32_t hash=2166136261u;
   for(auto n:std::vector<uint8_t>(reinterpret_cast<uint8_t*>(enemies),reinterpret_cast<uint8_t*>(enemies)+sizeof(enemies)))hash_byte(hash,n);
   std::cout<<stage_id<<' '<<clock_frame<<' '<<page_back<<' '<<stage_line_cur<<' '<<+enemy_count<<' '<<shot_target_left<<' '<<shot_target_top<<' '
    <<player_is_hit<<' '<<score_delta<<' '<<+randring_p<<' '<<random_samples<<' '<<hash<<' '<<event_hash<<' '<<event_count<<'\n';
  }
  for(auto*p:stage_lines)free(p);
 }
 std::cerr<<"OPCODES";for(unsigned i=0;i<256;++i)if(opcode_counts[i])std::cerr<<' '<<i<<':'<<opcode_counts[i];std::cerr<<'\n';
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--rank',type=int,default=3);p.add_argument('--frames',type=int,default=20000);p.add_argument('--damage-period',type=int,default=127);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    header=a.repo/'src/main/enemy/enemy.hpp';source=a.repo/'src/main/enemy/enemy.cpp';loader=a.repo/'src/main/units/main_05.cpp'
    types=re.sub(r'^#include.*$','',header.read_text(),flags=re.M)
    code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M)
    code=code.replace('uint8_t len;','uint8_t len=0;').replace('cmd = enemy_script[ip];','cmd = enemy_script[ip];opcode_counts[cmd]++;')
    code=code.replace('// Waiting command','if(!len)throw std::runtime_error("unowned enemy opcode");\n// Waiting command')
    raw=loader.read_text();load=raw[raw.index('void stage_data_load(void)'):raw.index('void stage_data_free(void)')].replace('fn = "STAGE .DT1";','char writable_name[]="STAGE .DT1";fn=writable_name;')
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');atan=asm_values(lib/'atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    with tempfile.TemporaryDirectory(prefix='th02-enemy-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+MATH+'\n#pragma pack(push,2)\n'+types+'\n#pragma pack(pop)\n#define int int16_t\n'+code+load+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        subprocess.run(['luajit','tools/official-six/check_th02_stage.lua','--export',str(tmp)],cwd=ROOT,check=True)
        args=list(map(str,[a.rank,a.frames,a.damage_period]));err=tmp/'cpp.log'
        with err.open('w')as errors:
            want=subprocess.Popen([str(exe),str(tmp),*args],stdout=subprocess.PIPE,stderr=errors,text=True)
            got=subprocess.Popen(['luajit','tools/official-six/check_th02_enemies.lua',*args],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
            trace=hashlib.sha256();count=0
            try:
                for x in want.stdout:
                    y=got.stdout.readline()
                    if x.split()!=y.split():
                        path=Path(tempfile.gettempdir())/'th02-enemy-mismatch.json';path.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n')
                        raise ValueError((count,x,y,str(path)))
                    trace.update(x.encode());count+=1
                assert not got.stdout.readline();assert want.wait()==got.wait()==0,err.read_text()+got.stderr.read()
            finally:
                for child in(want,got):
                    if child.poll()is None:child.terminate();child.wait()
        assert count==6*a.frames
        report=dict(passed=True,upstream_commit=head,rank=a.rank,frames=count,damage_period=a.damage_period,trace_sha256=trace.hexdigest(),opcodes=err.read_text(),
            scope='编译上游完整enemy.cpp并提供明确的滚动、自机、伤害和回调边界；六关真实DT1、25槽全部38字节、每帧全局状态及有序发弹/图块/声音/掉落/失效/显示请求散列对照。重建数学函数已另经原ASM核对；不含真实子弹池、Boss、背景、自机或原生MAIN。STAGE3原C++未拥有行使用测试堆A5值且不可达；Lua显式截断四行。')
    files=[header,source,loader,Path(__file__),ROOT/'tools/official-six/check_th02_enemies.lua',*sorted((ROOT/'mod/GAME/original/pc98').glob('th02_*.lua'))]
    report['sha256']={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files}
    (ROOT/f'tools/official-six/verification-th02-enemies-{a.rank}-{a.damage_period}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02上游敌机核心通过',count,'帧',report['opcodes'])
if __name__=='__main__':main()
