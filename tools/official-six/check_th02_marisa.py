#!/usr/bin/env python3
"""完整原marisa.cpp对照：道中、本体/魔法球与全部攻击切换及入离场请求。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_rika import ENV as RIKA_ENV
from check_th02_player import function
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=RIKA_ENV.replace('byte_2066F=0,group_20670=0','byte_2066F[2]{}').replace('if(std::string(fn)!="boss1.m")','if(std::string(fn)!="boss3.m")')
ENV=ENV[:ENV.index('int16_t shots_hittest(')]+r'''
#define BULLET16_W 16
#define to_sp(n) int16_t((n)*16)
#define BG_1_AIMED 25
#define BG_4_SPREAD_MEDIUM_AIMED 17
#define BG_2_SPREAD_MEDIUM 2
#define BG_5_SPREAD_MEDIUM 20
#define BG_5_SPREAD_MEDIUM_AIMED 23
#define BG_5_SPREAD_WIDE_AIMED 24
#define BG_3_SPREAD_NARROW_AIMED 10
#define BSM_CHASE 128
#define BSM_DRIFT_ANGLE_AND_SPEED 132
#define BSM_DRIFT_ANGLE_CHASE 133
#define BSM_1 255
#define PAT_BULLET16_STAR 85
#define IT_1UP 4
#define IT_BOMB 2
#define IT_BIGPOWER 3
#define SP_BOSS 1
#define SP_CLEAR 2
#define PLAYER_HIT 1
#define PLAYFIELD_VRAM_LEFT 4
#define PLAYFIELD_VRAM_RIGHT 52
#define PLAYER_LEFT_TO_OPTION_LEFT_LEFT 16
#define PLAYER_OPTION_TO_OPTION_DISTANCE 48
#define PLAYER_H 48
#define PLAYER_OPTION_H 16
#define PAT_PLAYCHAR_STILL 0
#define PAT_OPTION_A 72
#define GC_BRGI 0
#define EGC_ACTIVEPLANEREG 0x4a0
#define EGC_READPLANEREG 0x4a2
#define EGC_MASKREG 0x4a8
#define EGC_ADDRRESSREG 0x4ac
#define EGC_BITLENGTHREG 0x4ae
#define EGC_MODE_ROP_REG 0x4a4
#define EGC_WS_PATREG 0x1000
#define EGC_RL_MEMREAD 0x100
#define EGC_WS_ROP 0x800
using subpixel_t=int16_t;using vram_offset_t=int16_t;using vram_x_t=int16_t;
int16_t word_1FFF0=0,word_1FFF2=0,word_1FFF6=0,midboss_tile_row=944,scroll_line_vo=0,vsync_Count1=0,super_patnum=0;
uint8_t byte_1FFF8=0,byte_1EB88=1,power=0;bool byte_2066B=false,player_is_hit=false;
point_t player_topleft{},player_option_left_topleft[2]{};int16_t player_left_on_page[2]{},player_top_on_page[2]{};
struct Special{union{int16_t drift_angle;}u1;union{Subpixel drift_speed;}u2;union{int16_t drift_frames;}u3;};Special bullet_special{};
int16_t shots_hittest(int16_t x,int16_t y,int16_t w,int16_t h){event(43,x,y,w,h,byte_1EB88);return damage_mode==1&&fixture_frame%13==0?10:damage_mode==2?80:damage_mode==3&&w==24?1:0;}
uint8_t randring2_next8(){++random_samples;return randring[randring_p++];}
void items_add(int16_t x,int16_t y,int16_t n){event(44,x,y,n);}
void super_put_rect(int16_t x,int16_t y,int16_t n){event(45,x,y,n);}void super_put(int16_t x,int16_t y,int16_t n){event(46,x,y,n);}
void super_roll_put_tiny(int16_t x,int16_t y,int16_t n){event(47,x,y,n);}
void super_put_1plane(int16_t x,int16_t y,int16_t n,int16_t color,uint16_t mode){event(48,x,y,n,color,mode);}
void grcg_line(int16_t x,int16_t y,int16_t x2,int16_t y2){event(49,x,y,x2,y2);}
void graph_accesspage(int16_t n){event(50,n);}void grcg_byteboxfill_x(int16_t x,int16_t y,int16_t x2,int16_t y2){event(51,x,y,x2,y2);}
void outport2(int16_t port,uint16_t n){event(52,port,n);}void egc_on(){event(53);}void tiles_egc_render(){event(54);}
void tile_egc_roll_copy_8(int16_t x,int16_t y,int16_t n){event(55,x,y,n);}
void palette_white_out(int16_t n){event(40,n);}void palette_white_in(int16_t n){event(41,n);}
void graph_clear(){event(56);}void frame_delay(int16_t n){event(57,n);}void graph_scrollup(int16_t n){event(58,n);}
void player_and_options_put(){event(59);}void super_clean(int16_t a,int16_t b){event(60,a,b);}
void super_entry_bfnt(const char*fn){int n=std::string(fn)=="mima.bft"?0:std::string(fn)=="stage3_b.bft"?1:2;event(61,super_patnum,n);}
void dialog_script_stage4_pre_intro_animate(){event(62);}void dialog_script_stage4_pre_marisa_animate(){event(63);}void dialog_script_stage4_post_animate(){event(64);}
void grcg_circlefill(int16_t x,int16_t y,int16_t n){event(65,x,y,n);}void grcg_circle(int16_t x,int16_t y,int16_t n){event(66,x,y,n);}void grcg_fill(){event(67);}void snd_se_update(){event(68);}
void sub_13ABB(char*fn){snd_kaja_func(1,0);snd_load(fn,0x600);snd_kaja_func(0,0);}
void graph_copy_page(int16_t n){event(69,n);}void graph_showpage(int16_t n){event(70,n);}void shots_clear(){event(71);}
void sub_3E1C(int16_t x,int16_t y,uint8_t angle){event(72,x,y,angle);}void sub_3F8A(){event(73);}void sub_3EF4(){event(74);}
'''
FIELDS='marisa_phase,word_26CFE,midboss4_bullet_top,marisa_topleft.x,marisa_topleft.y,midboss4_active,midboss4_pattern,midboss4_patterns_done,midboss4_kill_frame,marisa_defeat_frame,byte_1EE96,byte_1EEA4,byte_1EEA5,marisa_bit_state_sum,marisa_bg_col_p,marisa_pattern,marisa_pattern_cycle,marisa_bit_patterns_seen,word_26D54,byte_26D7E,angle_26D7F,angle_26D80,byte_26D81,word_26D82,word_26D84,angle_26D86,angle_26D87,angle_26D88,byte_26D89,word_26D8E,word_26D90,marisa_pattern_rounds,boss_left_on_page[0],boss_top_on_page[0],boss_left_on_page[1],boss_top_on_page[1],boss_phase_frame,boss_damage,byte_2066A,byte_2066B,patnum_2064E,byte_2066E,byte_2066F[0],byte_2066F[1],byte_20671,angle_1E510,pillar_frames_new,shot_target_left,shot_target_top,score_delta,player_invincibility_time,stage_id,bullet_special.u1.drift_angle,bullet_special.u2.drift_speed.v,bullet_special.u3.drift_frames,player_is_hit,byte_1EB88,word_1FFF0,word_1FFF2,word_1FFF6,byte_1FFF8,PaletteTone,scroll_line,midboss_tile_row,tile_mode,scroll_line_vo'
MAIN=r'''
unsigned series=0;
void report(unsigned section,unsigned frame,int result){
 uint32_t hash=2166136261u;
 for(unsigned page=0;page<2;++page)for(unsigned i=0;i<4;++i){hash_word(hash,marisa_bit_left[page][i]);hash_word(hash,marisa_bit_top[page][i]);}
 for(unsigned i=0;i<4;++i){for(auto n:{marisa_bit_hits[i],marisa_bit_state[i],marisa_bit_hit_this_frame[i],marisa_bit_radius[i],marisa_bit_speed[i],marisa_bit_flash_frames[i]})hash_word(hash,n);hash_byte(hash,marisa_bit_angle[i]);hash_byte(hash,marisa_bit_spin[i]);}
 for(unsigned page=0;page<2;++page)for(auto n:{player_left_on_page[page],player_top_on_page[page],player_option_left_topleft[page].x,player_option_left_topleft[page].y})hash_word(hash,n);
 std::cout<<series<<' '<<section<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '<<result;
 for(auto n:std::vector<int64_t>{FIELDS})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 for(unsigned i=0;i<4;++i){marisa_bit_hits[i]=marisa_bit_state[i]=marisa_bit_hit_this_frame[i]=marisa_bit_radius[i]=marisa_bit_speed[i]=marisa_bit_flash_frames[i]=0;marisa_bit_angle[i]=marisa_bit_spin[i]=0;for(unsigned page=0;page<2;++page)marisa_bit_left[page][i]=marisa_bit_top[page][i]=0;}
 marisa_phase=word_26CFE=midboss4_bullet_top=midboss4_active=midboss4_pattern=midboss4_patterns_done=midboss4_kill_frame=marisa_defeat_frame=byte_1EE96=marisa_bit_state_sum=marisa_bg_col_p=marisa_pattern=marisa_pattern_cycle=marisa_bit_patterns_seen=word_26D54=byte_26D7E=angle_26D7F=angle_26D80=byte_26D81=word_26D82=word_26D84=angle_26D86=angle_26D87=angle_26D88=byte_26D89=word_26D8E=word_26D90=marisa_pattern_rounds=0;byte_1EEA4=2;byte_1EEA5=1;marisa_topleft={0,0};
 boss_phase_frame=boss_damage=patnum_2064E=shot_target_left=shot_target_top=byte_2066A=byte_2066B=byte_2066E=byte_2066F[0]=byte_2066F[1]=byte_20671=pillar_frames_new=0;angle_1E510=32;
 score_delta=player_invincibility_time=stage_id=word_1FFF0=word_1FFF2=word_1FFF6=byte_1FFF8=scroll_line_vo=0;PaletteTone=100;tile_mode=1;midboss_tile_row=944;byte_1EB88=1;power=0;
 bullet_special.u1.drift_angle=bullet_special.u2.drift_speed.v=bullet_special.u3.drift_frames=0;randring_p=0;random_samples=0;player_is_hit=false;
 for(unsigned page=0;page<2;++page)boss_left_on_page[page]=boss_top_on_page[page]=player_left_on_page[page]=player_top_on_page[page]=player_option_left_topleft[page].x=player_option_left_topleft[page].y=0;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
void inputs(unsigned f){fixture_frame=f;page_back=f%2;page_front=1-page_back;stage_frame=f;player_topleft={int16_t(40+(f/32*47)%330),int16_t(16+(f/64*67)%300)};player_is_hit=false;for(unsigned page=0;page<2;++page){player_left_on_page[page]=player_topleft.x;player_top_on_page[page]=player_topleft.y;}}
int main(int argc,char**argv){
 unsigned boss_frames=argc>1?std::stoul(argv[1]):20000;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<4;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(unsigned f=0;f<2000;++f){inputs(f);scroll_line=f%400;event_hash=2166136261u;event_count=0;sub_19E2F();if(active)active=midboss4_invalidate();if(f==0)active=true;if(active)midboss4_update_and_render();report(0,f,active);}
  event_hash=2166136261u;event_count=0;scroll_line=37;marisa_init();report(1,0,0);bool done=false;
  for(unsigned f=0;f<boss_frames;++f){inputs(f);event_hash=2166136261u;event_count=0;int result=0;if(!done){marisa_bg_render();result=marisa_update();if(result==2){marisa_end();done=true;}}report(2,f,result);}++series;
 }
}
'''.replace('FIELDS',FIELDS)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--boss-frames',type=int,default=20000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/boss/marisa.cpp';code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M).replace('unsigned int','uint16_t')
    # 仅直接VRAM写入的闪光掩码函数改为绘图服务，控制、清标记及GRCG顺序保持原样。
    code=code.replace('vsync_Count1 = 0;', 'vsync_Count1 = 0;event(76);').replace('tile_mode = TM_NONE;', 'tile_mode = TM_NONE;event(77,TM_NONE);')
    code=code.replace(function(code,'marisa_1AE98'),'''void marisa_1AE98(){if(byte_2066B){grcg_setcolor(GC_RMW,4);event(75,marisa_topleft.x,marisa_topleft.y,patnum_2064E);grcg_off();byte_2066B=false;}else{super_put_rect(marisa_topleft.x,marisa_topleft.y,patnum_2064E);super_put_rect(marisa_topleft.x+48,marisa_topleft.y,patnum_2064E+1);}}''')
    sine=asm_values(a.rec98/'libs/master.lib/sin8[data].asm','dw');arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\n'
    with tempfile.TemporaryDirectory(prefix='th02-marisa-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+polar+'\n#define int int16_t\n'+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.boss_frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_marisa.lua',str(a.boss_frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0;attacks=set();mid_patterns=set();finished=set()
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():raise ValueError(dict(frame=count,expected=x,actual=y))
                f=list(map(int,x.split()));section=f[1]
                if section==2 and f[9]==2:attacks.add(f[24])
                if section==0:mid_patterns.add(f[15])
                if section==2 and f[8]==2:finished.add(f[0])
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*(2001+a.boss_frames);assert set(range(-3,7))<=attacks and mid_patterns==set(range(5)),(attacks,mid_patterns);assert len(finished)==40,finished
    files=[source,Path(__file__),ROOT/'tools/official-six/check_th02_marisa.lua',ROOT/'mod/GAME/original/pc98/th02_marisa.lua',ROOT/'mod/GAME/original/pc98/th02_boss_common.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=40,attacks=sorted(attacks),mid_patterns=sorted(mid_patterns),finished_series=len(finished),trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='完整原marisa.cpp控制/数值，五难度×效果开关×四伤害输入；双页四魔法球、全部攻击/破坏/无伤超时、道中五攻击、入场150帧漩涡/对话和离场逐帧对照。闪光掩码直接VRAM写入与其他像素、命中/移动点池、音频、等待/对话为明确服务边界，不是完整MAIN或原生游戏。')
    (ROOT/'tools/official-six/verification-th02-marisa.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原魔理沙通过',count,'条，完成',len(finished),'组')
if __name__=='__main__':main()
