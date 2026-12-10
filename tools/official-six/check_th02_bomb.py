#!/usr/bin/env python3
"""原三型Bomb的完整状态/RNG/调色板及图形服务请求对照，声明已知BFT越界。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_player import function
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <iterator>
#include <vector>
#define near
#define far
#define pascal
#define PAGE_COUNT 2
#define RES_Y 400
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_TOP 16
#define PLAYFIELD_W 384
#define PLAYFIELD_H 368
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_BOTTOM 384
#define BOMB_CIRCLE_FRAMES 32
#define TILE_W 16
#define TILE_H 16
#define V_WHITE 15
#define GC_RMW 0xc0
#define TM_NONE 2
#define TX_RED 0x41
#define TX_REVERSE 4
#define TX_WHITE 0xe1
using pixel_t=int16_t;using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using tram_x_t=int16_t;using bool16=int16_t;using dots8_t=uint8_t;using tile_mode_t=uint8_t;
struct point_t{int16_t x,y;};using screen_point_t=point_t;
union RGB8{struct{uint8_t r,g,b;}c;uint8_t v[3];};RGB8 Palettes[16]{};
int16_t PaletteTone=100,scroll_line;uint8_t slowdown_factor=1,page_back=0;bool reduce_effects,tiles_egc_render_all=false;tile_mode_t tile_mode=1;
int8_t bombs=0;bool player_invincible_via_bomb=false;uint8_t player_invincibility_time=0;
struct Resident{uint8_t shottype;};Resident resident_value{},*resident=&resident_value;
uint8_t randring[256],randring_p=0;uint64_t random_samples=0;
uint16_t randring1_next16(){auto i=randring_p++;++random_samples;return randring[i]+(i==255?randring_p:randring[i+1])*256;}
uint32_t event_hash;unsigned event_count;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}
void hash_word(uint32_t&h,uint16_t n){hash_byte(h,n&255);hash_byte(h,n>>8);}
void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0,int16_t f=0){for(auto n:{a,b,c,d,e,f})hash_word(event_hash,n);++event_count;}
void snd_se_play(int16_t n){event(1,n);}void palette_show(){event(2,PaletteTone);for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_word(event_hash,n);}
void grcg_setcolor(int16_t,int16_t n){event(3,n);}void grcg_off(){event(4);}
void grcg_boxfill(int16_t l,int16_t t,int16_t r,int16_t b){event(5,l,t,r,b);}
void pi_put_8(int16_t x,int16_t y,int16_t slot){event(6,x,y,slot);}
void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(7,x,y,w,h);}
void bomb_circle_point_put(int16_t x,int16_t y){event(8,x,y);}void bomb_particle_put_8(int16_t x,int16_t y,int16_t cel){event(9,x,y,cel);}
void bomb_smear_put_8(int16_t x,int16_t y){event(10,x,y);}
void bomb_bft_8tiles_put_8(int16_t x,int16_t y,uint8_t dots);
void text_putsa(int16_t x,int16_t y,const char*,uint16_t attribute){event(12,x,y,attribute);}
void overlay_wipe(){event(13);}void hud_bombs_put(){event(14,bombs);}void bullets_clear(){event(15);}
void sparks_add(int16_t x,uint16_t y,int16_t speed,int16_t count,bool16 sprite){event(16,x,y,speed,count,sprite);}
void palette_100(){PaletteTone=100;event(17);}
'''
MAIN=r'''
unsigned unknown_frame_requests=0;
void bomb_bft_8tiles_put_8(int16_t x,int16_t y,uint8_t dots){
 // 原第31帧72个字节没有文件所有权；只在此边界排除未定义dots，坐标/数量仍对照。
 if(bomb_frame==31&&bomb_circle_done==1){dots=0;++unknown_frame_requests;}event(11,x,y,dots);
}
int main(int argc,char**argv){
 if(argc!=2)return 2;std::ifstream fa(std::string(argv[1])+"/bombs.bft",std::ios::binary),fb(std::string(argv[1])+"/bomb1.bft",std::ios::binary);
 std::vector<uint8_t>a(std::istreambuf_iterator<char>(fa),{}),b(std::istreambuf_iterator<char>(fb),{});
 if(a.size()!=1112||b.size()!=5264)return 3;uint8_t guarded[1152];bombs_bft=guarded;bomb_b_bft=b.data()+80;
 for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);unsigned cases=0;
 for(unsigned kind=0;kind<3;++kind)for(unsigned effects=0;effects<2;++effects)for(unsigned heap=0;heap<2;++heap){
  memcpy(guarded,a.data()+32,1080);memset(guarded+1080,heap?0x5a:0xa5,72);
  resident->shottype=kind;reduce_effects=effects;sub_E271();bombs=5;player_invincibility_time=0;player_invincible_via_bomb=false;tile_mode=1;PaletteTone=100;slowdown_factor=1;
  for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
  playchar_bomb_func=kind==0?bomb_reimu_a:kind==1?bomb_reimu_b:bomb_reimu_c;
  for(unsigned frame=0;frame<880;++frame){
   page_back=frame%2;scroll_line=frame%400;tiles_egc_render_all=false;event_hash=2166136261u;event_count=0;sub_E2D9();if(frame%220==0)player_bomb();bomb_update_and_render();
   uint32_t hash=2166136261u;for(auto&q:bomb_c_columns){hash_word(hash,q.x);hash_word(hash,q.y);}for(auto n:bomb_particle_age)hash_byte(hash,n);
   for(auto&q:bomb_particles){hash_word(hash,q.x);hash_word(hash,q.y);}for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
   for(auto n:{bomb_a_col0.c.r,bomb_a_col0.c.g,bomb_a_col0.c.b,bomb_a_col3.c.r,bomb_a_col3.c.g,bomb_a_col3.c.b})hash_byte(hash,n);
   std::cout<<cases<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples;
   for(auto n:std::vector<int32_t>{bombing,bomb_frame,stage_bombs_used,total_bombs_used,bomb_circle_center.x,bomb_circle_center.y,bomb_circle_frame,bomb_circle_done,bomb_scroll_line_on_page[0],bomb_scroll_line_on_page[1],bomb_a_tile_mode,bomb_b_tile_mode,bomb_c_tile_mode,bomb_b_row,bombs,player_invincible_via_bomb,player_invincibility_time,tiles_egc_render_all,tile_mode,PaletteTone,slowdown_factor})std::cout<<' '<<n;std::cout<<'\n';
  }++cases;
 }
 std::cerr<<"unowned_bft_requests "<<unknown_frame_requests<<'\n';
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/player/bombanim.cpp';control=a.repo/'src/main/player/bomb.cpp';code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M).replace('unsigned int','uint16_t')
    for name in('sub_E178','sub_E24A'):code=code.replace(function(code,name),'')
    # 图形层只替换为请求边界；保留原控制器，不编译其后独立的内联汇编像素实现。
    raw=control.read_text();control_code=raw[raw.index('void near bomb_update_and_render(void)'):raw.index('// ZUN bloat: Needed')]
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\n'
    with tempfile.TemporaryDirectory(prefix='th02-bomb-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+polar+'\n#define int int16_t\n'+code+control_code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        subprocess.run(['luajit','tools/official-six/check_th02_bomb.lua','--export',str(tmp)],cwd=ROOT,check=True)
        want=subprocess.Popen([str(exe),str(tmp)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_bomb.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    f=Path(tempfile.gettempdir())/'th02-bomb-mismatch.json';f.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n');raise ValueError((count,x,y,str(f)))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read();unknown=want.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==12*880;assert unknown.strip()=='unowned_bft_requests 3456',unknown
    files=[source,control,Path(__file__),ROOT/'tools/official-six/check_th02_bomb.lua',ROOT/'mod/GAME/original/pc98/th02_bomb.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=12,bombs=48,trace_sha256=trace.hexdigest(),unowned_bft_requests=3456,
        sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原bombanim.cpp和bomb_update_and_render，三型×效果开关×两种明确的DOS堆尾部，连续48次完整Bomb；全部状态、调色板、共享RNG、列/粒子池及图形/声音/消弹请求。BOMBS.BFT仅15帧，原frame31的72个越界dots不比较，坐标和数量仍比较；Lua明确启用修复以最后有效帧代替并逐字节断言。图形像素、真实消弹池、PI与音频为服务边界，不代表完整MAIN或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-bomb.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原三型Bomb通过',count,'帧，48次完整生命周期')
if __name__=='__main__':main()
