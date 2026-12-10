#!/usr/bin/env python3
"""原三面背景与双道中Boss，含stone_flag/damage的实际别名及共享phase_frame。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_rika import ENV as RIKA_ENV
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=RIKA_ENV.replace('int16_t shots_hittest(int16_t,int16_t,int16_t,int16_t){return damage_mode==1&&fixture_frame%13==0?10:damage_mode==2?80:0;}',
    'int16_t shots_hittest(int16_t x,int16_t y,int16_t w,int16_t h){event(43,x,y,w,h);return damage_mode==1&&fixture_frame%13==0?10:damage_mode==2?80:damage_mode==3&&x<200&&fixture_frame%7==0?20:0;}')+r'''
#define MASTER_RET
#define TILES_X 24
#define BG_1_AIMED 25
#define BG_2_SPREAD_MEDIUM 2
uint16_t word_20686=0;uint8_t scroll_speed_this_frame=0;
void grcg_pset(int16_t x,int16_t y){event(42,x,y);}
extern "C" void graph_scroll(unsigned lines,unsigned address1,unsigned address2){event(44,lines,address1,address2);}
'''
MAIN=r'''
unsigned series=0;
void report(unsigned frame,int active){
 uint32_t hash=2166136261u;for(auto pair:std::vector<std::pair<void*,unsigned>>{{midboss3_left_on_page,sizeof(midboss3_left_on_page)},{midboss3_top_on_page,sizeof(midboss3_top_on_page)},{stage3_bg_dots,sizeof(stage3_bg_dots)},{stone_damage,sizeof(stone_damage)},{stone_flag,sizeof(stone_flag)},{stone_patnum,sizeof(stone_patnum)},{midboss3_kill_frame,sizeof(midboss3_kill_frame)}}){auto*data=reinterpret_cast<uint8_t*>(pair.first);for(unsigned i=0;i<pair.second;++i)hash_byte(hash,data[i]);}
 for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
 std::cout<<series<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<active;
 for(auto n:std::vector<int64_t>{word_20686,stage3_bg_radius,stage3_bg_center_x,stage3_bg_center_y,stage3_bg_angle,midboss3_angle[0],midboss3_angle[1],midboss3_rounds,boss_phase_frame,shot_target_left,shot_target_top,score_delta,PaletteTone,slowdown_factor})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 memset(midboss3_left_on_page,0,sizeof(midboss3_left_on_page));memset(midboss3_top_on_page,0,sizeof(midboss3_top_on_page));memset(stage3_bg_dots,0,sizeof(stage3_bg_dots));memset(stone_damage,0,sizeof(stone_damage));memset(stone_flag,0,sizeof(stone_flag));memset(stone_patnum,0,sizeof(stone_patnum));memset(midboss3_kill_frame,0,sizeof(midboss3_kill_frame));memset(midboss3_angle,0,sizeof(midboss3_angle));
 word_20686=stage3_bg_radius=stage3_bg_center_x=stage3_bg_center_y=stage3_bg_angle=midboss3_rounds=boss_phase_frame=shot_target_left=shot_target_top=score_delta=0;PaletteTone=100;slowdown_factor=1;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):4000;
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<4;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(fixture_frame=0;fixture_frame<frames;++fixture_frame){
   page_back=fixture_frame%2;page_front=1-page_back;scroll_line=fixture_frame%400;stage_frame=fixture_frame;tile_rows_scrolled=103+fixture_frame/4;scroll_speed_this_frame=fixture_frame%4==0?1:0;
   event_hash=2166136261u;event_count=0;sub_10E4F();sub_10E95();if(active)active=midboss3_invalidate();if(tile_rows_scrolled==103)active=true;if(active)midboss3_update_and_render();report(fixture_frame,active);
  }++series;
 }
}
'''
def clean(path):return re.sub(r'^#include.*$','',path.read_text(),flags=re.M).replace('unsigned int','uint16_t')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=4000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/midboss/m3.cpp';unit=a.repo/'src/main/units/stage3.cpp';header=a.rec98/'th02/main/boss/b3.hpp'
    types=clean(header).replace('enum midboss3_flag_t {','enum midboss3_flag_t : uint8_t {').replace('enum stone_flag_t {','enum stone_flag_t : uint8_t {')
    globals='stone_flag_t stone_flag[5]{};int16_t stone_damage[5]{};screen_x_t midboss3_left_on_page[5][2]{};screen_y_t midboss3_top_on_page[5][2]{};\n'
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\n'
    code=clean(unit)+clean(source)
    with tempfile.TemporaryDirectory(prefix='th02-stage3-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+polar+'\n#define int int16_t\n'+types+globals+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_stage3.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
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
    assert count==40*a.frames
    files=[source,unit,header,Path(__file__),ROOT/'tools/official-six/check_th02_stage3.lua',ROOT/'mod/GAME/original/pc98/th02_stage3.lua',ROOT/'mod/GAME/original/pc98/th02_boss_common.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=40,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='原完整midboss/m3.cpp与stage3.cpp真实共享全局布局；五难度×效果开关×四伤害输入，背景两页64点/调色板/GDC与双道中完整攻击、非对称击破/超时，保留stone_flag/damage别名及两实体对同一phase_frame/角度的当帧修改。所有池与有序服务请求逐帧核对；命中/显示/声音为边界，不含五颗魔法石Boss、真实子弹池或原生关卡。')
    (ROOT/'tools/official-six/verification-th02-stage3.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原三面背景/双道中通过',count,'帧')
if __name__=='__main__':main()
