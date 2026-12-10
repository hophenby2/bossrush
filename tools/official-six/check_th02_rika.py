#!/usr/bin/env python3
"""原完整rika.cpp：一面背景50槽、道中坦克、里香三段与出入场请求。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_bomb import ENV as BOMB_ENV
ROOT=Path(__file__).resolve().parents[2]
ENV=BOMB_ENV.replace('void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0,int16_t f=0){for(auto n:{a,b,c,d,e,f})',
    'void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0,int16_t f=0,int16_t g=0,int16_t h=0){for(auto n:{a,b,c,d,e,f,g,h})')+r'''
#define far
#define RANK_EASY 0
#define RANK_HARD 2
#define KAJA_SONG_STOP 1
#define KAJA_SONG_PLAY 0
#define SND_LOAD_SONG 0x600
#define DS_PREBOSS 0
#define DS_POSTBOSS 1
#define BOSS_DEFEAT_INVINCIBILITY_FRAMES 200
#define BG_1 32
#define BG_3_SPREAD_MEDIUM_AIMED 11
#define BG_4_SPREAD_WIDE_AIMED 18
#define BG_16_RING 37
#define BG_4_SPREAD_WIDE 15
#define BG_4_SPREAD_MEDIUM 14
#define BG_RANDOM_ANGLE_AND_SPEED 28
#define PAT_BULLET16_OUTLINED_BALL_BEIGE 80
using bullet_group_or_special_motion_t=uint8_t;
uint8_t page_front=0;
int16_t boss_phase_frame=0,boss_left_on_page[2]{},boss_top_on_page[2]{},*boss_left_on_back_page,*boss_top_on_back_page,boss_damage=0,patnum_2064E=0;
int16_t shot_target_left=0,shot_target_top=0,tile_rows_scrolled=0,circle_dot_left=0,circle_dot_top=0;
uint8_t byte_2066A=0,byte_2066E=0,byte_2066F=0,group_20670=0,byte_20671=0,byte_20672=0,angle_1E510=0,pillar_frames_new=0,rank=0;
uint16_t stage2_lightning_frame=0;struct Subpixel{int16_t v;};Subpixel spark_accel_x{};
int32_t score_delta=0;uint32_t stage_frame=0;int16_t stage_id=0;unsigned fixture_frame,damage_mode;
uint8_t randring2_next8_and(uint8_t n){++random_samples;return randring[randring_p++]&n;}
uint16_t randring2_next16(){return randring1_next16();}
void super_roll_put(int16_t x,int16_t y,int16_t pattern){event(18,x,y,pattern);}
void super_roll_put_1plane(int16_t x,int16_t y,int16_t pattern,int16_t,uint16_t){event(19,x,y,pattern);}
uint16_t super_plane(uint16_t n){return n;}
void super_zoom(int16_t x,int16_t y,int16_t pattern,int16_t zoom){event(20,x,y,zoom,pattern);}
void bullets_add_pellet(int16_t x,int16_t y,uint8_t a,uint8_t g,int16_t speed){event(21,x,y,a,g,speed);}
void bullets_add_16x16(int16_t x,int16_t y,uint8_t a,uint8_t g,int16_t patnum,int16_t speed){event(22,x,y,a,g,patnum,speed);}
void pillar_add(int16_t x,int16_t y,int16_t duration,int16_t patnum){event(23,x,y,duration,patnum);}
void tile_ring_set_and_put_both_8(int16_t x,int16_t y,int16_t n){event(24,x,y,n);}
void circle_dot_put(int16_t radius){event(25,circle_dot_left,circle_dot_top,radius);}
void stage2_lightning_update(){event(26);}void egc_off(){event(27);}
void grc_setclip(int16_t l,int16_t t,int16_t r,int16_t b){event(28,l,t,r,b);}
void snd_load(const char*fn,uint16_t mode){if(std::string(fn)!="boss1.m")std::abort();event(29,mode);}
void snd_kaja_func(uint16_t command,uint16_t parameter){event(30,command,parameter);}
void dialog_pre(){event(31);}void dialog_post(){event(32);}void dialog_script_generic_part_animate(uint16_t n){event(33,n);}
void stage_clear_bonus_animate(){event(34);}void key_delay(){event(35);}void overlay_stage_leave_animate(){event(36);}
void sub_129FC(){event(37);}void sub_FFF8(int16_t x,int16_t y,int16_t frame){event(38,x,y,frame);}
int16_t shots_hittest(int16_t,int16_t,int16_t,int16_t){return damage_mode==1&&fixture_frame%13==0?10:damage_mode==2?80:0;}
'''
MAIN=r'''
static_assert(sizeof(stage1_particle_t)==12,"original stage1 particle wire");
unsigned series=0;
void report(unsigned section,unsigned frame,int result){
 uint32_t hash=2166136261u;
 for(unsigned i=0;i<sizeof(stage1_particles);++i)hash_byte(hash,reinterpret_cast<uint8_t*>(stage1_particles)[i]);
 for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
 std::cout<<series<<' '<<section<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '<<result;
 for(auto n:std::vector<int64_t>{rika_topleft.x,rika_topleft.y,rika_phase,midboss1_active,midboss1_patnum,rika_angle,rika_frame,stage1_bg_frame,midboss1_kill_frame,rika_kill_frame,boss_left_on_page[0],boss_top_on_page[0],boss_left_on_page[1],boss_top_on_page[1],boss_phase_frame,boss_damage,byte_2066A,patnum_2064E,byte_2066E,byte_2066F,group_20670,byte_20671,byte_20672,angle_1E510,pillar_frames_new,shot_target_left,shot_target_top,stage2_lightning_frame,spark_accel_x.v,score_delta,player_invincibility_time,stage_frame,stage_id})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 memset(stage1_particles,0,sizeof(stage1_particles));rika_topleft={0,0};rika_phase=midboss1_active=midboss1_patnum=rika_angle=rika_frame=stage1_bg_frame=midboss1_kill_frame=rika_kill_frame=0;
 boss_phase_frame=boss_damage=patnum_2064E=shot_target_left=shot_target_top=0;for(unsigned i=0;i<2;++i)boss_left_on_page[i]=boss_top_on_page[i]=0;
 byte_2066A=byte_2066E=byte_2066F=group_20670=byte_20671=byte_20672=pillar_frames_new=0;angle_1E510=32;
 stage2_lightning_frame=spark_accel_x.v=score_delta=player_invincibility_time=stage_frame=stage_id=0;randring_p=0;random_samples=0;PaletteTone=100;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
int main(int argc,char**argv){
 unsigned boss_frames=argc>1?std::stoul(argv[1]):3200;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<4;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(fixture_frame=0;fixture_frame<1000;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;scroll_line=fixture_frame%400;stage_frame=fixture_frame;tile_rows_scrolled=116+fixture_frame/4;
   boss_left_on_back_page=&boss_left_on_page[page_back];boss_top_on_back_page=&boss_top_on_page[page_back];event_hash=2166136261u;event_count=0;
   sub_13513();sub_13671();if(active)active=midboss1_invalidate();if(tile_rows_scrolled==116)active=true;if(active)midboss1_update_and_render();report(0,fixture_frame,active);
  }
  event_hash=2166136261u;event_count=0;scroll_line=37;rika_init();if(damage_mode==3)boss_damage=1400;report(1,0,0);bool done=false;
  for(fixture_frame=0;fixture_frame<boss_frames;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;stage_frame=fixture_frame;event_hash=2166136261u;event_count=0;sub_13513();sub_13671();int result=0;
   if(!done){rika_bg_render();result=rika_update();if(result==2){rika_end();done=true;}}report(2,fixture_frame,result);
  }++series;
 }
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--boss-frames',type=int,default=3200);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/boss/rika.cpp';code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M).replace('unsigned int','uint16_t')
    with tempfile.TemporaryDirectory(prefix='th02-rika-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+'\n#define int int16_t\n'+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.boss_frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_rika.lua',str(a.boss_frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():raise ValueError(dict(frame=count,expected=x,actual=y))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*(1001+a.boss_frames)
    files=[source,Path(__file__),ROOT/'tools/official-six/check_th02_rika.lua',ROOT/'mod/GAME/original/pc98/th02_rika.lua',ROOT/'mod/GAME/original/pc98/th02_boss_common.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=40,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='完整原rika.cpp，五难度×效果开关×四伤害输入；一面50槽背景粒子/调色板与道中坦克击破/撤离、里香三个HP区间和击破/未击破、初始化/离场全部请求逐帧核对。滚动/命中、闪电、爆炸/柱、对话、音频和像素为明确服务边界，不是完整池/关卡或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th02-rika.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原里香/道中坦克/背景通过',count,'条')
if __name__=='__main__':main()
