#!/usr/bin/env python3
"""上游道具、20槽分数数字和计分核心的完整联动对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#define near
#define pascal
#define PAGE_COUNT 2
#define RES_Y 400
#define SUBPIXEL_BITS 4
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_W 384
#define PLAYFIELD_TOP 16
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_BOTTOM 384
#define PLAYER_W 32
#define PLAYER_H 48
#define POWER_MAX 80
#define POWER_OVERFLOW_MAX 42
#define ITEM_MISS_COUNT 5
#define F_FREE 0
#define F_ALIVE 1
#define F_REMOVE 2
#define RANK_EASY 0
#define RANK_NORMAL 1
#define RANK_HARD 2
#define RANK_LUNATIC 3
#define RANK_EXTRA 4
#define PAT_ITEM_POWER 68
#define PAT_ITEM_POINT 69
#define PAT_ITEM_BOMB 70
#define PAT_ITEM_BIGPOWER 71
#define PAT_ITEM_1UP 87
#define V_WHITE 15
#define GC_RMW 0xc0
#define SEG_PLANE_B 0xa800
#define POINTNUM_DIGITS 4
#define HUD_SCORE_Y 6
#define HUD_HISCORE_Y 4
#define LIVES_MAX 5
#define BOMBS_MAX 5
#define scroll_screen_y_to_vram(ret,y) y;ret+=scroll_line;if(ret>=400){ret-=400;}
using pixel_t=int16_t;using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using bool16=int16_t;using score_t=int32_t;
using main_patnum_t=uint8_t;using entity_flag_t=uint8_t;using vc_t=uint8_t;using pixel_delta_8_t=int8_t;using subpixel_t=int16_t;
template<class T>struct Sub{T v;operator T()const{return v;}void set(float n){v=n*16;}int16_t to_pixel()const{return int16_t(v)>>4;}};
using Subpixel=Sub<int16_t>;using Subpixel8=Sub<int8_t>;inline int16_t to_sp(float n){return n*16;}
struct screen_point_t{int16_t x,y;};screen_point_t player_topleft{};
uint8_t rank,page_back,page_front,power=1,shot_level=0;int8_t lives=3,bombs=3;int16_t power_overflow=0;
bool player_is_hit=false,reduce_effects=false;int16_t scroll_line=0;uint16_t _ES;
score_t score=0,score_delta=0,hiscore=0;uint16_t extends_gained=0,score_delta_transferred_prev=0;int32_t score_reset_unknown_40000=40000;
uint8_t randring[256],randring_p=0;uint64_t random_samples=0;
uint8_t randring1_next8(){++random_samples;return randring[randring_p++];}
uint16_t randring1_next16(){auto i=randring_p++;++random_samples;return randring[i]+(i==255?randring_p:randring[i+1])*256;}
uint8_t randring1_next8_ge_lt(uint8_t a,uint8_t b){return a+(randring1_next8()%(b-a));}
uint16_t randring1_next16_ge_lt(uint16_t a,uint16_t b){return a+(randring1_next16()%(b-a));}
uint32_t event_hash;unsigned event_count;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}void hash_word(uint32_t&h,uint16_t n){hash_byte(h,n&255);hash_byte(h,n>>8);}
void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0){for(auto n:{a,b,c,d,e})hash_word(event_hash,n);++event_count;}
void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(1,x,y,w,h);}
void super_roll_put_tiny(int16_t x,int16_t y,uint8_t p){event(2,x,y,p);}
void grcg_setcolor(int16_t,int16_t n){event(3,n);}void grcg_off(){event(4);}
void snd_se_play(int16_t n){event(5,n);}void pointnum_put(int16_t x,int16_t y,int16_t n){event(6,x,y,n);}
void hud_score_put(int16_t y,int32_t value){event(7,y,uint32_t(value)&65535,uint32_t(value)>>16);}
void hud_lives_put(){event(8,lives);}void hud_bombs_put(){event(9,bombs);}
void player_shot_level_update_and_hud_power_put(){const uint8_t levels[]={0,1,2,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,8,9};shot_level=levels[power>>2];event(10,power,shot_level,power_overflow);}
'''
MAIN=r'''
static_assert(sizeof(item_t)==16,"original item wire");static_assert(sizeof(CPointnums)==204,"original pointnum wire");
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):2048;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);unsigned cases=0;
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(unsigned seed=0;seed<4;++seed){
  const uint8_t powers[]={1,69,70,80};power=powers[seed];power_overflow=0;reduce_effects=effects;items_init_and_reset();
  score_reset();score=(cases%5)*100000+99990;score_extend_init();
  for(unsigned frame=0;frame<frames;++frame){
   page_back=frame%2;page_front=1-page_back;scroll_line=frame%400;player_topleft={int16_t(40+(frame/32*47)%330),int16_t(16+(frame/64*67)%300)};
   player_is_hit=frame%193>=185;if(frame%128==0){lives=frame/128%6;bombs=frame/128%6;}if(frame%1024==1)item_bigpower_override=3;
   event_hash=2166136261u;event_count=0;items_invalidate();
   if(frame%7==0)items_add_semirandom((frame*29)%440,(frame*17)%400);
   if(frame%17==0)items_add(player_topleft.x+8,player_topleft.y+16,(frame/17)%5);
   if(frame%239==0){items_miss_add_gameover=frame%478==0;items_miss_add(player_topleft.x,player_topleft.y);items_miss_add_gameover=false;}
   if(frame%19==0)pointnums_add(frame%400,frame%380,(frame*31)%65536);
   items_update_and_render();if(frame%31==0)score_delta+=65520;if(frame%257==1)score_grant_current_delta_as_bonus();if(frame%401==2)score_delta_commit();score_update_and_render();
   uint32_t hash=2166136261u;for(auto*data:{reinterpret_cast<uint8_t*>(items),reinterpret_cast<uint8_t*>(&pointnums)}){
    unsigned n=data==reinterpret_cast<uint8_t*>(items)?sizeof(items):sizeof(pointnums);for(unsigned i=0;i<n;++i)hash_byte(hash,data[i]);}
   std::cout<<cases<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples;
   for(auto n:std::vector<int64_t>{item_bigpower_override,item_skill,point_items_collected,item_semirandom_ring_p,items_miss_add_gameover,item_semirandom_cycle,item_score_this_frame,item_collect_skill,item_frame_unused,item_p_left,item_p_top.screen,power,shot_level,power_overflow,lives,bombs,score,score_delta,hiscore,extends_gained,score_delta_transferred_prev,score_reset_unknown_40000})std::cout<<' '<<n;std::cout<<'\n';
  }++cases;
 }
}
'''
def clean(path):return re.sub(r'^#include.*$','',path.read_text(),flags=re.M).replace('unsigned int','uint16_t')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=2048);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    paths=[a.repo/'src/main/item/item.cpp',a.repo/'src/main/pointnum/pointnum.cpp',a.repo/'src/main/score.cpp',a.repo/'src/main/hud/hud.cpp'];ih=a.rec98/'th02/main/item/item.hpp';nh=a.rec98/'th02/sprites/pointnum.h'
    types=clean(nh).replace('enum pointnum_cel_t {','enum pointnum_cel_t : uint8_t {')+clean(ih).replace('enum item_type_t {','enum item_type_t : uint8_t {')
    thresholds=re.search(r'score_t EXTEND_SCORES\[\] = \{[^}]+\};',paths[3].read_text()).group()
    code=clean(paths[1])+clean(paths[0])+clean(paths[2])
    with tempfile.TemporaryDirectory(prefix='th02-items-score-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+thresholds+'\n#pragma pack(push,2)\n#define int int16_t\n'+types+code+'\n#undef int\n#pragma pack(pop)\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_items_score.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    f=Path(tempfile.gettempdir())/'th02-items-score-mismatch.json';f.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n');raise ValueError((count,x,y,str(f)))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*a.frames
    files=[*paths,ih,nh,Path(__file__),ROOT/'tools/official-six/check_th02_items_score.lua',*[ROOT/('mod/GAME/original/pc98/th02_'+name+'.lua')for name in('items','pointnums','score')]]
    report=dict(passed=True,upstream_commit=head,frames=count,series=40,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='原完整item.cpp/pointnum.cpp/score.cpp；五难度×效果开关×四初始火力，20槽道具全16字节及204字节数字池、跨关BSS、半随机/死亡掉落、实际拾取/上限、倍率、追赶计分/即时提交/双加奖金及加残机/封顶转Bomb，有序图形/音频/HUD服务请求逐帧核对。含随机0..65535数字的原异常首位请求，不含其ASM字形像素；不代表完整MAIN/原生游戏。')
    (ROOT/'tools/official-six/verification-th02-items-score.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原道具/数字/计分联动通过',count,'帧')
if __name__=='__main__':main()
