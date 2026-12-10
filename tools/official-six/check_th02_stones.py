#!/usr/bin/env python3
"""三面五颗魔法石完整源码、开合图块与实际共享道中/背景状态联动对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_stage3 import ENV as STAGE3_ENV
from check_th02_math import asm_values
from check_th02_enemies import MATH
ROOT=Path(__file__).resolve().parents[2]
ENV=STAGE3_ENV+r'''
#define PELLET_W 8
#define PLAYER_W 32
#define TILE_W 16
#define BG_5_SPREAD_WIDE_AIMED 24
#define BG_3_SPREAD_WIDE_AIMED 12
#define BG_8_RING 36
#define BG_4_RING 33
#define BG_2_RING 34
#define BG_2_SPREAD_HORIZONTALLY_SYMMETRIC 35
#define BSM_DECELERATE_THEN_TURN_AIMED 130
#define BSM_GRAVITY 131
#define PAT_BULLET16_OUTLINED_BALL_RED 81
#define PAT_BULLET16_OUTLINED_BALL_GREEN 82
#define PAT_BULLET16_BALL 86
#define SP_CLEAR 2
#define SP_BOSS 1
#define IT_BOMB 2
#define IT_BIGPOWER 3
screen_point_t player_topleft{};uint8_t stone_unknown[5]{};
uint8_t randring2_next8(){++random_samples;return randring[randring_p++];}
void items_add(int16_t x,int16_t y,int16_t type){event(45,x,y,type);}
void bullets_set_stack_multiplier(uint8_t n){event(46,n);}void sub_17A55(){event(47);}
void super_put(int16_t x,int16_t y,int16_t pattern){event(48,x,y,pattern);}
void egc_start_copy_noframe(){event(49);}
'''
MAIN=r'''
unsigned series=0;
void report(unsigned section,unsigned frame,int result){
 uint32_t hash=2166136261u;
 for(auto pair:std::vector<std::pair<void*,unsigned>>{{midboss3_left_on_page,sizeof(midboss3_left_on_page)},{midboss3_top_on_page,sizeof(midboss3_top_on_page)},{stage3_bg_dots,sizeof(stage3_bg_dots)},{stone_damage,sizeof(stone_damage)},{stone_flag,sizeof(stone_flag)},{stone_patnum,sizeof(stone_patnum)},{midboss3_kill_frame,sizeof(midboss3_kill_frame)},{stone_left,sizeof(stone_left)},{stone_top,sizeof(stone_top)},{stone_unknown,sizeof(stone_unknown)},{stone_kill_frame,sizeof(stone_kill_frame)},{angle_22FB1,sizeof(angle_22FB1)},{stones_ring_tile_flag,sizeof(stones_ring_tile_flag)}}){auto*data=reinterpret_cast<uint8_t*>(pair.first);for(unsigned i=0;i<pair.second;++i)hash_byte(hash,data[i]);}
 for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
 std::cout<<series<<' '<<section<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '<<result;
 for(auto n:std::vector<int64_t>{stone_frames,stones_phase,stones_pattern,stones_pattern_frame,stones_bullet_left,stones_bullet_top,stones_y_22D9C,angle_1EB28,stones_pillar_left,stones_pillar_state,angle_22FAF,angle_22FB0,stones_ring_phase,stones_ring_i,stones_ring_done,stones_ring_tile_1,stones_ring_tile_2,stones_ring_tile_3,word_20686,stage3_bg_radius,stage3_bg_center_x,stage3_bg_center_y,stage3_bg_angle,midboss3_angle[0],midboss3_angle[1],midboss3_rounds,boss_phase_frame,shot_target_left,shot_target_top,score_delta,PaletteTone,slowdown_factor,byte_2066E,byte_2066F,group_20670,byte_20671,angle_1E510,pillar_frames_new,player_invincibility_time,stage_id})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 memset(midboss3_left_on_page,0,sizeof(midboss3_left_on_page));memset(midboss3_top_on_page,0,sizeof(midboss3_top_on_page));memset(stage3_bg_dots,0,sizeof(stage3_bg_dots));memset(stone_damage,0,sizeof(stone_damage));memset(stone_flag,0,sizeof(stone_flag));memset(stone_patnum,0,sizeof(stone_patnum));memset(midboss3_kill_frame,0,sizeof(midboss3_kill_frame));memset(midboss3_angle,0,sizeof(midboss3_angle));memset(stone_left,0,sizeof(stone_left));memset(stone_top,0,sizeof(stone_top));memset(stone_unknown,0,sizeof(stone_unknown));memset(stone_kill_frame,0,sizeof(stone_kill_frame));memset(angle_22FB1,0,sizeof(angle_22FB1));memset(stones_ring_tile_flag,0,sizeof(stones_ring_tile_flag));
 stone_frames=stones_phase=stones_pattern=stones_pattern_frame=stones_bullet_left=stones_bullet_top=stones_y_22D9C=angle_1EB28=stones_pillar_left=stones_pillar_state=angle_22FAF=angle_22FB0=stones_ring_phase=stones_ring_i=stones_ring_done=stones_ring_tile_1=stones_ring_tile_2=stones_ring_tile_3=0;
 word_20686=stage3_bg_radius=stage3_bg_center_x=stage3_bg_center_y=stage3_bg_angle=midboss3_rounds=boss_phase_frame=shot_target_left=shot_target_top=score_delta=player_invincibility_time=stage_id=0;PaletteTone=100;slowdown_factor=1;byte_2066E=byte_2066F=group_20670=byte_20671=pillar_frames_new=0;angle_1E510=32;randring_p=0;random_samples=0;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
int main(int argc,char**argv){
 unsigned boss_frames=argc>1?std::stoul(argv[1]):8000;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<4;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(fixture_frame=0;fixture_frame<2000;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;scroll_line=fixture_frame%400;stage_frame=fixture_frame;tile_rows_scrolled=103+fixture_frame/4;scroll_speed_this_frame=fixture_frame%4==0?1:0;
   event_hash=2166136261u;event_count=0;sub_10E4F();sub_10E95();if(active)active=midboss3_invalidate();if(tile_rows_scrolled==103)active=true;if(active)midboss3_update_and_render();report(0,fixture_frame,active);
  }
  event_hash=2166136261u;event_count=0;scroll_line=37;stones_init();report(1,0,0);bool done=false;
  for(fixture_frame=0;fixture_frame<boss_frames;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;stage_frame=fixture_frame;event_hash=2166136261u;event_count=0;
   player_topleft={int16_t(40+(fixture_frame/32*47)%330),int16_t(16+(fixture_frame/64*67)%300)};
   sub_10E4F();sub_10E95();int result=0;if(!done){stones_bg_render();result=stones_update();if(result==SP_CLEAR){stones_end();done=true;}}report(2,fixture_frame,result);
  }++series;
 }
}
'''
def clean(path):return re.sub(r'^#include.*$','',path.read_text(),flags=re.M).replace('unsigned int','uint16_t')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--boss-frames',type=int,default=8000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    paths=[a.repo/'src/main/units/stage3.cpp',a.repo/'src/main/midboss/m3.cpp',a.repo/'src/main/boss/b3.cpp'];header=a.rec98/'th02/main/boss/b3.hpp'
    types=clean(header).replace('enum midboss3_flag_t {','enum midboss3_flag_t : uint8_t {').replace('enum stone_flag_t {','enum stone_flag_t : uint8_t {')
    globals='stone_flag_t stone_flag[5]{};int16_t stone_damage[5]{};screen_x_t midboss3_left_on_page[5][2]{};screen_y_t midboss3_top_on_page[5][2]{};\n'
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');atan=asm_values(lib/'atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\nint16_t iatan2(int16_t y,int16_t x){return angle16(x,y);}\n'
    # 只有Boss2的音乐加载服务不同；保留stop/load/play三次原调用。
    env=ENV.replace('if(std::string(fn)!="boss1.m")','if(std::string(fn)!="boss2.m")')+'\nvoid sub_13ABB(char*fn){snd_kaja_func(1,0);snd_load(fn,0x600);snd_kaja_func(0,0);}\n'
    code=''.join(clean(path)for path in paths)
    with tempfile.TemporaryDirectory(prefix='th02-stones-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(env+arrays+MATH+polar+'\n#define int int16_t\n'+types+globals+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.boss_frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_stones.lua',str(a.boss_frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0;attacks=set();phases=set()
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():raise ValueError(dict(frame=count,expected=x,actual=y))
                fields=list(map(int,x.split()))
                if fields[1]==2:
                    phase,pattern=fields[10],fields[11];phases.add(phase)
                    if phase in(1,2,4,6,8):attacks.add((phase,pattern))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*(2001+a.boss_frames);required={(1,0),(2,0)}|{(phase,n)for phase,amount in((4,6),(6,4),(8,6))for n in range(amount)};assert required<=attacks and phases==set(range(9)),(attacks,phases)
    files=[*paths,header,Path(__file__),ROOT/'tools/official-six/check_th02_stones.lua',ROOT/'mod/GAME/original/pc98/th02_stones.lua',ROOT/'mod/GAME/original/pc98/th02_stage3.lua',ROOT/'mod/GAME/original/pc98/th02_boss_common.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=40,phases=sorted(phases),attacks=[list(x)for x in sorted(attacks)],trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='完整原stage3.cpp/m3.cpp/b3.cpp，五难度×效果开关×四伤害输入。实际共享数组/背景、全部九阶段与18个攻击区间、石块开合/24列图块动画、HP/超时击破/掉落及完整结尾请求，逐帧全部池/随机/调色板与有序服务请求。包括dormant先消费自机弹再排除伤害的原顺序；命中、爆炸/能量柱/道具、音频和像素明确隔离，不是完整MAIN或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-stones.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原五颗魔法石通过',count,'条，攻击区间',len(required))
if __name__=='__main__':main()
