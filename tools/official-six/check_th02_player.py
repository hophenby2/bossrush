#!/usr/bin/env python3
"""编译TH02原player.cpp、shot.cpp、双页失效和机体设置的联动对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_shots import ENV as SHOT_ENV
from check_th02_enemies import MATH
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=SHOT_ENV.replace('void event(int16_t a,int16_t b,int16_t c,int16_t d,int16_t e=0){for(auto n:{a,b,c,d,e})',
    'void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0,int16_t f=0){for(auto n:{a,b,c,d,e,f})')+r'''
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_TOP 16
#define PLAYFIELD_BOTTOM 384
#define PLAYFIELD_ROLL_MARGIN 32
#define PLAYER_W 32
#define PLAYER_H 48
#define PLAYER_OPTION_W 16
#define PLAYER_OPTION_H 16
#define PLAYER_OPTION_TO_OPTION_DISTANCE 48
#define PLAYER_LEFT_TO_OPTION_LEFT_LEFT 16
#define PLAYER_LEFT_START 208
#define PLAYER_TOP_START 336
#define MISS_INVINCIBILITY_FRAMES 220
#define MISS_ANIM_CELS 6
#define PAT_PLAYCHAR_STILL 0
#define PAT_PLAYCHAR_LEFT 2
#define PAT_PLAYCHAR_RIGHT 3
#define PAT_PLAYCHAR_MISS 4
#define PAT_OPTION_A 72
int16_t player_patnum=0,playperf=0;uint8_t power=1,player_option_patnum=72;
using pixel_t=int16_t;uint16_t key_det;inline int16_t to_sp(float n){return n*16;}
int8_t lives=0,bombs=0;bool miss_active=false,items_miss_add_gameover=false;
static const int16_t playperf_min=-6;
struct Resident{uint8_t shottype,start_bombs;};Resident storage{},*resident=&storage;
void snd_se_play(int16_t n){event(4,n);}
void sparks_add(int16_t x,uint16_t y,int16_t speed,int16_t count,int16_t sprite){event(5,x,y,speed,count,sprite);}
void score_delta_commit(){event(6);}
void items_miss_add(int16_t x,int16_t y){event(7,x,y,items_miss_add_gameover);}
extern "C" void player_bomb(){event(8);}
void hud_lives_put(){event(9,lives);}void hud_bombs_put(){event(10,bombs);}
void player_shot_level_update_and_hud_power_put(){const uint8_t levels[]={0,1,2,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,8,9};shot_level=levels[power>>2];event(11,power,shot_level);}
'''
MAIN=r'''
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):1024;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 const uint16_t keys[]={0,1,2,4,8,5,9,6,10,3,12,15,0x1000,0x2000,0x4000,0x8000,0x3009,0xf005};unsigned cases=0;
 for(unsigned kind=0;kind<3;++kind)for(unsigned level=0;level<10;++level)for(unsigned effects=0;effects<2;++effects){
  resident->shottype=kind;resident->start_bombs=3;reduce_effects=effects;sub_C5B0();power=level==9?80:1+level*8;shot_level=level;lives=2;bombs=3;playperf=8;
  player_left_on_page[0]=player_left_on_page[1]=208;player_top_on_page[0]=player_top_on_page[1]=336;
  for(unsigned frame=0;frame<frames;++frame){
   page_back=frame%2;page_front=1-page_back;scroll_line=frame%400;stage_frame=frame;
   key_det=keys[frame/7%18]|(frame%43<37?16:0)|(frame%107==0?32:0);if(frame%240==100)player_is_hit=PLAYER_HIT;
   event_hash=2166136261u;event_count=0;player_invalidate();player_controls_update();player_update_and_render();
   uint32_t hash=2166136261u;auto*bytes=reinterpret_cast<uint8_t*>(shots);for(unsigned i=0;i<sizeof(shots);++i)hash_byte(hash,bytes[i]);for(auto n:shot_frames)hash_byte(hash,n);
   std::cout<<cases<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples;
   for(int32_t n:{player_topleft.x,player_topleft.y,player_left_on_page[0],player_top_on_page[0],player_left_on_page[1],player_top_on_page[1],player_option_left_topleft[0].x,player_option_left_topleft[0].y,player_option_left_topleft[1].x,player_option_left_topleft[1].y,player_patnum,int32_t(player_option_patnum),int32_t(power),int32_t(shot_level),int32_t(player_is_hit),int32_t(player_invincibility_time),int32_t(player_invincible_via_bomb),int32_t(miss_active),int32_t(miss_frame),int32_t(stage_miss_count),int32_t(total_miss_count),int32_t(lives),int32_t(bombs),int32_t(playperf),int32_t(quit),int32_t(shot_cycle_1),int32_t(shot_cycle_2),int32_t(shot_cooldown_1),int32_t(shot_cooldown_2),int32_t(shot_param_1),int32_t(shot_param_2),int32_t(shot_max_spread),int32_t(option_shots_active),int32_t(shot_c_cycle)})std::cout<<' '<<n;
   std::cout<<'\n';
  }++cases;
 }
}
'''
def clean(path):return re.sub(r'^#include.*$','',path.read_text(),flags=re.M)
def function(raw,name):
    start=raw.index('void near '+name+'(');a=raw.index('{',start);depth=1;b=a+1
    while depth:
        if raw[b]=='{':depth+=1
        elif raw[b]=='}':depth-=1
        b+=1
    return raw[start:b]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=1024);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    paths=[a.repo/'src/main/player/shot.cpp',a.repo/'src/main/player/player.cpp',a.repo/'src/main/units/main_01e.cpp',a.repo/'src/main/units/main_01d.cpp'];header=a.repo/'src/main/player/shot.hpp';input_path=a.rec98/'th02/hardware/input.hpp'
    types=clean(header);types=types[types.index('struct shot_t'):types.index('extern shot_t')]
    code=(clean(paths[0])+clean(paths[1])+clean(paths[2])+function(paths[3].read_text(),'sub_C5B0')).replace('player_is_hit = false;','player_is_hit = PLAYER_NOT_HIT;')
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');atan=asm_values(lib/'atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    with tempfile.TemporaryDirectory(prefix='th02-player-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+clean(input_path)+arrays+MATH+'\nint16_t iatan2(int16_t y,int16_t x){return angle16(x,y);}\n#pragma pack(push,2)\n'+types+'\n#define int int16_t\n'+code+'\n#undef int\n#pragma pack(pop)\n'+MAIN.replace('for(int32_t n:{','for(int32_t n:std::vector<int32_t>{'))
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        got=subprocess.Popen(['luajit','tools/official-six/check_th02_player.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    f=Path(tempfile.gettempdir())/'th02-player-mismatch.json';f.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n');raise ValueError((count,x,y,str(f)))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==60*a.frames
    files=[*paths,header,input_path,Path(__file__),ROOT/'tools/official-six/check_th02_player.lua',ROOT/'mod/GAME/original/pc98/th02_shots.lua',ROOT/'mod/GAME/original/pc98/th02_player.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=60,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='编译原player.cpp/shot.cpp/player_invalidate及sub_C5B0；三型×十等级×两种效果，真实双周期发射、38槽推进、两页位置、18种按键组合、受弹锁存/无敌/死亡/复活/残机耗尽和全部显示/失效请求逐帧核对。Bomb启动、计分提交、火花和掉落作为有序请求边界，火力等级使用原HUD表；不是完整MAIN或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-player.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原自机控制/死亡联动通过',count,'帧')
if __name__=='__main__':main()
