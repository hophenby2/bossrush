#!/usr/bin/env python3
"""完整meira.cpp与实际共享一面背景粒子源代码的连续联动对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_rika import ENV as RIKA_ENV
ROOT=Path(__file__).resolve().parents[2]
ENV=RIKA_ENV.replace('void stage2_lightning_update(){event(26);}','').replace('uint16_t stage2_lightning_frame=0;','extern uint16_t stage2_lightning_frame;').replace('if(std::string(fn)!="boss1.m")','if(std::string(fn)!="boss1.m"&&std::string(fn)!="boss4.m")').replace('int16_t,uint16_t){event(19,x,y,pattern);}','int16_t,uint16_t plane){event(19,x,y,pattern,plane);}').replace('int16_t shots_hittest(int16_t,int16_t,int16_t,int16_t){return','int16_t shots_hittest(int16_t x,int16_t y,int16_t w,int16_t h){event(43,x,y,w,h);return')+r'''
#define BSM_CHASE 128
#define BSM_BOUNCE_LEFT_RIGHT_TOP_BOTTOM 135
#define PAT_BULLET16_NOROI 84
#define PAT_BULLET16_BILLIARD_BALL_RED 122
#define BG_5_SPREAD_MEDIUM_AIMED 23
screen_point_t player_topleft{};bool player_is_hit=false;
using subpixel_t=int16_t;
void super_roll_put_tiny(int16_t x,int16_t y,int16_t pattern){event(42,x,y,pattern);}
struct Special{struct{int16_t turns_max;}u3;};Special bullet_special{};
uint8_t randring2_next8(){++random_samples;return randring[randring_p++];}
void dialog_script_stage2_pre_intro_animate(){event(39);}
void palette_white_out(int16_t n){event(40,n);}void palette_white_in(int16_t n){event(41,n);}
'''
MAIN=r'''
static_assert(sizeof(meira_flower_t)==12,"original flower wire");unsigned series=0;
void report(unsigned section,unsigned frame,int result){
 uint32_t hash=2166136261u;
 for(auto pair:std::vector<std::pair<void*,unsigned>>{{stage1_particles,sizeof(stage1_particles)},{meira_flowers,sizeof(meira_flowers)},{meira_trail_left,sizeof(meira_trail_left)},{meira_trail_top,sizeof(meira_trail_top)}}){auto*data=reinterpret_cast<uint8_t*>(pair.first);for(unsigned i=0;i<pair.second;++i)hash_byte(hash,data[i]);}
 for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
 std::cout<<series<<' '<<section<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '<<result;
 for(auto n:std::vector<int64_t>{midboss2_active,stage2_lightning_next,meira_trail_active,meira_flower_patnum,meira_flower_fire_i,meira_flower_group,meira_flower_speed,meira_flower_frames,meira_dir,meira_speed_1,meira_speed_2,meira_origin_left,meira_origin_top,meira_target_left,meira_target_top,meira_step,meira_phase,meira_pattern,stage2_bg_frame,stage2_bg_clip_reset,midboss2_kill_frame,meira_kill_frame,boss_left_on_page[0],boss_top_on_page[0],boss_left_on_page[1],boss_top_on_page[1],boss_phase_frame,boss_damage,byte_2066A,patnum_2064E,byte_2066E,byte_2066F,group_20670,angle_1E510,shot_target_left,shot_target_top,stage2_lightning_frame,spark_accel_x.v,score_delta,player_invincibility_time,stage_frame,stage_id,bullet_special.u3.turns_max,player_is_hit,PaletteTone})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 memset(stage1_particles,0,sizeof(stage1_particles));memset(meira_flowers,0,sizeof(meira_flowers));memset(meira_trail_left,0,sizeof(meira_trail_left));memset(meira_trail_top,0,sizeof(meira_trail_top));
 midboss2_active=stage2_lightning_next=meira_trail_active=meira_flower_patnum=meira_flower_fire_i=meira_flower_group=meira_flower_speed=meira_flower_frames=meira_dir=meira_speed_1=meira_speed_2=meira_origin_left=meira_origin_top=meira_target_left=meira_target_top=meira_step=meira_phase=meira_pattern=stage2_bg_frame=midboss2_kill_frame=meira_kill_frame=0;stage2_bg_clip_reset=true;
 boss_phase_frame=boss_damage=patnum_2064E=shot_target_left=shot_target_top=0;for(unsigned i=0;i<2;++i)boss_left_on_page[i]=boss_top_on_page[i]=0;
 byte_2066A=byte_2066E=byte_2066F=group_20670=byte_20671=byte_20672=pillar_frames_new=0;angle_1E510=32;
 stage2_lightning_frame=spark_accel_x.v=score_delta=player_invincibility_time=stage_frame=stage_id=0;randring_p=0;random_samples=0;PaletteTone=100;bullet_special.u3.turns_max=1;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
int main(int argc,char**argv){
 unsigned boss_frames=argc>1?std::stoul(argv[1]):5000;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<4;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(fixture_frame=0;fixture_frame<2000;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;scroll_line=fixture_frame%400;stage_frame=fixture_frame;tile_rows_scrolled=80+fixture_frame/4;
   player_topleft={int16_t(40+(fixture_frame/32*47)%330),int16_t(16+(fixture_frame/64*67)%300)};player_is_hit=false;
   boss_left_on_back_page=&boss_left_on_page[page_back];boss_top_on_back_page=&boss_top_on_page[page_back];event_hash=2166136261u;event_count=0;
   sub_13513();sub_140AE();if(active)active=midboss2_invalidate();if(tile_rows_scrolled==80)active=true;if(active)midboss2_update_and_render();report(0,fixture_frame,active);
  }
  event_hash=2166136261u;event_count=0;scroll_line=37;meira_init();if(damage_mode==3)boss_damage=1501;report(1,0,0);bool done=false;
  for(fixture_frame=0;fixture_frame<boss_frames;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;stage_frame=fixture_frame;event_hash=2166136261u;event_count=0;
   player_topleft={int16_t(40+(fixture_frame/32*47)%330),int16_t(16+(fixture_frame/64*67)%300)};player_is_hit=false;
   sub_13513();sub_140AE();int result=0;if(!done){meira_bg_render();result=meira_update();if(result==2){meira_end();done=true;}}report(2,fixture_frame,result);
  }++series;
 }
}
'''
def clean(path):return re.sub(r'^#include.*$','',path.read_text(),flags=re.M).replace('unsigned int','uint16_t')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--boss-frames',type=int,default=5000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    rika=a.repo/'src/main/boss/rika.cpp';source=a.repo/'src/main/boss/meira.cpp';code=clean(rika)+clean(source)
    with tempfile.TemporaryDirectory(prefix='th02-meira-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+'\n#define int int16_t\n'+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.boss_frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_meira.lua',str(a.boss_frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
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
    assert count==40*(2001+a.boss_frames)
    files=[source,rika,Path(__file__),ROOT/'tools/official-six/check_th02_meira.lua',ROOT/'mod/GAME/original/pc98/th02_meira.lua',ROOT/'mod/GAME/original/pc98/th02_rika.lua',ROOT/'mod/GAME/original/pc98/th02_boss_common.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=40,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='完整原meira.cpp与rika.cpp共享背景实现；五难度×效果开关×四伤害输入，40槽花弹/双页残像、闪电与50槽背景粒子、道中击破/撤离、九攻击连续选取、三HP阶段、击破与出入场。逐帧所有池字节、共享RNG/调色板/玩家受弹及有序请求；命中、对话/渐变/结算、音频和像素明确隔离，不是完整MAIN或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-meira.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原明罗/道中/共享背景通过',count,'条')
if __name__=='__main__':main()
