#!/usr/bin/env python3
"""编译上游完整bullet.cpp，对照150槽全部字节、调速/叠弹/特殊运动和有序输出。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_math import asm_values
from check_th02_enemies import MATH
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <vector>
#define near
#define pascal
#define PAGE_COUNT 2
#define GAME 2
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_TOP 16
#define PLAYFIELD_BOTTOM 384
#define RES_Y 400
#define PELLET_W 8
#define PELLET_H 8
#define BULLET16_W 16
#define BULLET16_H 16
#define V_WHITE 15
#define GC_RMW 0xc0
#define PAT_PLAYCHAR_STILL 0
#define PAT_OPTION_A 72
#define SPARK_COUNT 64
#define F_FREE 0
#define F_ALIVE 1
#define F_REMOVE 2
#define PLAYER_HIT 1
#define SRA_SPRITE 14
#define SRA_DOT 0
#define RANK_EASY 0
#define RANK_NORMAL 1
#define RANK_HARD 2
#define RANK_LUNATIC 3
#define TO_SP(v) ((v)<<4)
#define TO_SP_INPLACE(v) ((v)<<=4)
#define scroll_screen_y_to_vram(ret,y) y;ret+=scroll_line;if(ret>=400){ret-=400;}
using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using pixel_t=int16_t;
using subpixel_t=int16_t;using bool16=int16_t;using main_patnum_t=uint8_t;
inline int16_t to_sp(float n){return n*16;}inline uint8_t to_sp8(float n){return int(n*16);}
template<class T>struct Sub {T v;operator T()const{return v;}void set(float n){v=n*16;}int16_t to_pixel()const{return int16_t(v)>>4;}};
using Subpixel=Sub<int16_t>;using Subpixel8=Sub<int8_t>;using SubpixelLength8=Sub<uint8_t>;
struct SPPoint{Subpixel x,y;};
struct spark_t{uint8_t flag,angle;SubpixelLength8 speed_base;uint8_t default_render_as;};
int16_t rank,page_back,page_front,playperf,scroll_line,stage_frame;
bool reduce_effects,bombing;int16_t px,py;int player_is_hit=0;
int16_t player_center_x(){return px+16;}int16_t player_center_y(){return py+24;}
uint8_t randring[256],randring_p=0;uint64_t random_samples=0;uint32_t random_seed=1;
int16_t irand(){random_seed=random_seed*0x015a4e35u+1;return(random_seed>>16)&32767;}
uint8_t randring2_next8(){++random_samples;return randring[randring_p++];}
int16_t randring2_next8_ge_lt_sp(float a,float b){return to_sp(a)+(randring2_next8()&(to_sp(b-a)-1));}
uint32_t event_hash;unsigned event_count;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}
void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0){for(auto n:{a,b,c,d,e}){hash_byte(event_hash,uint16_t(n)&255);hash_byte(event_hash,uint16_t(n)>>8);}++event_count;}
void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(1,x,y,w,h);}
void grcg_setcolor(int16_t,int16_t color){event(2,color);}void grcg_off(){event(3);}
void pellet_render(int16_t x,int16_t y){event(4,x,y);}void super_roll_put_tiny(int16_t x,int16_t y,uint8_t p){event(5,x,y,p);}
'''
MAIN=r'''
static_assert(sizeof(bullet_t)==20,"original BYTE enums and 2-byte alignment");
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):4096;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 const int groups[]={0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,127,128,129,130,131,132,133,134,135,136,255};
 unsigned cases=0;
 for(rank=0;rank<5;++rank)for(int performance:{-6,0,8,24})for(int effects=0;effects<2;++effects){
  playperf=performance;reduce_effects=effects;bullets_and_sparks_init();
  for(unsigned frame=0;frame<frames;++frame){
   page_back=frame%2;page_front=1-page_back;scroll_line=frame%400;stage_frame=frame;
   px=40+(frame/32*47)%330;py=32+(frame/64*67)%280;player_is_hit=0;bombing=frame%193>=185;
   event_hash=2166136261u;event_count=0;bullets_invalidate();
   if(frame%11==0)bullets_set_stack_multiplier(frame/11%4);
   if(frame%13==0){bullet_special.u1.drift_angle=int(frame/13%33)-16;bullet_special.u2.drift_speed.v=int(frame/13%129)-64;bullet_special.u3.turns_max=(frame/13%5==0)?256:int(frame/13%9)-1;}
   if(frame%17==0)bullets_clear();
   if(frame%3==0){
    unsigned g=groups[(frame/3)%51];int16_t x=(frame*29)%440,y=(frame*17)%400;uint8_t a=frame*31;int16_t speed=frame/3%128;
    bullets_add_pellet(x,y,a,g,speed);bullets_add_16x16(440-x,400-y,a,bullet_group_or_special_motion_t(g),80+frame%7,speed);
   }
   bullets_update_and_render();uint32_t hash=2166136261u;auto*bytes=reinterpret_cast<uint8_t*>(bullets);
   for(unsigned i=0;i<sizeof(bullets);++i)hash_byte(hash,bytes[i]);
   uint32_t sparks_hash=2166136261u;for(auto&s:sparks)for(uint8_t n:{s.angle,s.speed_base.v,s.default_render_as})hash_byte(sparks_hash,n);
   std::cout<<cases<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<player_is_hit<<' '<<+randring_p<<' '<<random_samples<<' '
    <<+rank_base_speed.v<<' '<<+rank_base_stack<<' '<<+bullet_stack<<' '<<+easy_slow_skip_cycle<<' '<<sparks_hash<<' '<<random_seed<<' '
    <<bullet_screen_left<<' '<<bullet_screen_top<<'\n';
  }++cases;
 }
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=4096);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/bullet/bullet.cpp';header=a.repo/'src/main/bullet/bullet.hpp';macros=a.rec98/'th02/main/bullet/impl.hpp'
    types=re.sub(r'^#include.*$','',header.read_text(),flags=re.M).replace('enum bullet_group_or_special_motion_t {','enum bullet_group_or_special_motion_t : uint8_t {')
    types=types[:types.index('// ZUN bloat: Should be separate.')]
    code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M)
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');atan=asm_values(lib/'atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    with tempfile.TemporaryDirectory(prefix='th02-bullets-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp'
        cpp.write_text(ENV+arrays+MATH+'\n#pragma pack(push,2)\n'+types+'\n'+macros.read_text()+'\n#define int int16_t\n'+code+'\n#undef int\n#pragma pack(pop)\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        got=subprocess.Popen(['luajit','tools/official-six/check_th02_bullets.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    f=Path(tempfile.gettempdir())/'th02-bullet-mismatch.json';f.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n')
                    raise ValueError((count,x,y,str(f)))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*a.frames
    files=[source,header,macros,Path(__file__),ROOT/'tools/official-six/check_th02_bullets.lua',ROOT/'mod/GAME/original/pc98/th02_bullets.lua',ROOT/'mod/GAME/original/pc98/th02_math.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=40,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='完整原bullet.cpp与固定ReC98组宏；5难度×4表现值×2效果开关连续BSS状态。逐帧150槽全部20字节、原IRand火花初值、随机环消费、原叠弹/全部组值/特殊运动/碰撞/两页坐标以及全部有序VRAM失效和显示请求。数学函数单独有原16位ASM验证；本检查不是完整MAIN或原生游戏执行。')
    (ROOT/'tools/official-six/verification-th02-bullets.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原子弹核心通过',count,'帧')
if __name__=='__main__':main()
