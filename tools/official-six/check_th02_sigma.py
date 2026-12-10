#!/usr/bin/env python3
"""完整原sigma.cpp的道中/圆形池、全部12攻击与九阶段/结束请求对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_mima import ENV as MIMA_ENV
from check_th02_player import function
from check_th02_math import asm_values
from check_th02_enemies import MATH
ROOT=Path(__file__).resolve().parents[2]
ENV=MIMA_ENV.replace('if(std::string(fn)!="mima.m")','if(std::string(fn)!="boss5.m")').replace('int16_t shots_hittest(', 'extern uint8_t sigma_patterns_done;\nint16_t shots_hittest(').replace('return damage_mode==0?(fixture_frame>=2000&&fixture_frame%13==0?5:0):2;','return damage_mode==0?(sigma_patterns_done?8:0):damage_mode==1?2:80;')
ENV=ENV.replace('event(23,x,y,duration,patnum);','event(23,x,y,duration,patnum,pillar_frames_new);').replace('int n=std::string(fn)=="mima.bft"?0:std::string(fn)=="mima1.bft"?3:std::string(fn)=="mima2.bft"?4:2;','int n=std::string(fn)=="stage5b1.bft"?5:6;')+r'''
#define MASTER_RET
#define BG_8_RING 36
#define BG_2_SPREAD_ULTRAWIDE_AIMED 38
#define PAT_BULLET16_BILLIARD_BALL_RED 122
#define BSM_BOUNCE_LEFT_RIGHT_TOP_BOTTOM 135
uint32_t sigma_frame=0;
extern "C" void graph_scroll(uint16_t line,uint16_t a,uint16_t b){event(84,line,a,b);}
void grcg_vline(int16_t x,int16_t y,int16_t end){event(85,x,y,end);}
void dialog_script_extra_pre_intro_animate(){event(86);}void scoredat_extra_clear_save(){event(87);}void stage_extra_clear_bonus_animate(){event(88);}
'''
FIELDS='midbossx_active,sigma_bullet_left,sigma_bullet_top,sigma_topleft.x,sigma_topleft.y,midbossx_spread,sigma_circle_frame_mask,sigma_circle_hitbox_shrink,sigma_beam_w,sigma_beam_vram_left,sigma_beam_vram_right,sigma_beam_left,sigma_beam_right,sigma_15D56_frames,sigma_15D56_velocity,sigma_15EF7_velocity,sigma_15F95_center_x,sigma_15F95_center_y,sigma_15F95_angle,sigma_1619C_left,sigma_1619C_round,sigma_pillar_i,sigma_16421_velocity.x,sigma_16421_velocity.y,sigma_16421_left_1,sigma_16421_top,sigma_16421_velocity_x_2,sigma_16421_left_2,sigma_165A5_velocity,sigma_16650_angle,sigma_phase,sigma_patterns_done,sigma_pattern,sigma_phase_damage,sigma_ring_angle'
KEYS=('15D56','15E84','15F6F','15F95','16176','1619C','162D3','16421','16555','16606','16650','1668E')
MAIN=r'''
static_assert(sizeof(midbossx_tile_t)==10,"tile wire");static_assert(sizeof(sigma_circle_t)==10,"circle wire");unsigned series=0;
int fnid(void(*fn)()){FNIDS return 0;}
void report(unsigned section,unsigned f,int result){
 uint32_t hash=2166136261u;
 for(auto pair:std::vector<std::pair<void*,unsigned>>{{midbossx_tiles,sizeof(midbossx_tiles)},{sigma_circles,sizeof(sigma_circles)}}){auto*data=reinterpret_cast<uint8_t*>(pair.first);for(unsigned i=0;i<pair.second;++i)hash_byte(hash,data[i]);}
 for(unsigned page=0;page<2;++page)for(auto n:{player_left_on_page[page],player_top_on_page[page],player_option_left_topleft[page].x,player_option_left_topleft[page].y})hash_word(hash,n);
 std::cout<<series<<' '<<section<<' '<<f<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '<<result;
 for(auto n:std::vector<int64_t>{FIELDS,fnid(sigma_pattern_funcs[0]),fnid(sigma_pattern_funcs[1]),fnid(sigma_pattern_funcs[2]),boss_left_on_page[0],boss_top_on_page[0],boss_left_on_page[1],boss_top_on_page[1],boss_phase_frame,boss_damage,byte_2066A,patnum_2064E,pillar_frames_new,shot_target_left,shot_target_top,score,sigma_frame,player_is_hit,bullet_special.u3.turns_max,PaletteTone,scroll_line,scroll_line_vo,tile_mode,slowdown_factor,finished,resident->score,resident->stage})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 RESET_FIELDS
 memset(midbossx_tiles,0,sizeof(midbossx_tiles));memset(sigma_circles,0,sizeof(sigma_circles));for(unsigned i=0;i<3;++i)sigma_pattern_funcs[i]=nullptr;
 for(unsigned page=0;page<2;++page)boss_left_on_page[page]=boss_top_on_page[page]=player_left_on_page[page]=player_top_on_page[page]=player_option_left_topleft[page].x=player_option_left_topleft[page].y=0;
 boss_phase_frame=boss_damage=patnum_2064E=byte_2066A=pillar_frames_new=shot_target_left=shot_target_top=score=sigma_frame=scroll_line=scroll_line_vo=super_patnum=resident->score=resident->stage=0;tile_mode=1;slowdown_factor=1;player_is_hit=false;finished=false;randring_p=0;random_samples=0;PaletteTone=100;bullet_special.u3.turns_max=0;resident->continues_used=1;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
void inputs(unsigned f){fixture_frame=f;page_back=f%2;page_front=1-page_back;stage_frame=f;player_topleft={int16_t(40+(f/32*47)%330),int16_t(16+(f/64*67)%300)};player_is_hit=false;for(unsigned page=0;page<2;++page){player_left_on_page[page]=player_topleft.x;player_top_on_page[page]=player_topleft.y;}}
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):16000;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(damage_mode=0;damage_mode<3;++damage_mode){
  reset();reduce_effects=effects;bool active=false;
  for(unsigned f=0;f<1600;++f){inputs(f);scroll_line=f%400;event_hash=2166136261u;event_count=0;if(active)active=midbossx_invalidate();if(f==0)active=true;if(active)midbossx_update_and_render();report(0,f,active);}
  event_hash=2166136261u;event_count=0;scroll_line=37;sigma_init();report(1,0,0);
  for(unsigned f=0;f<frames;++f){inputs(f);event_hash=2166136261u;event_count=0;int result=0;if(!finished){sigma_bg_render();result=sigma_update();if(result==2)sigma_end();}report(2,f,result);}++series;
 }
}
'''.replace('FNIDS',''.join(f'if(fn==sigma_{n})return {i+1};'for i,n in enumerate(KEYS))).replace('FIELDS',FIELDS)
MAIN=MAIN.replace('RESET_'+FIELDS,';'.join(x+'=0'for x in FIELDS.split(','))+';')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=16000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    paths=[a.repo/'src/main/boss/sigma.cpp',a.repo/'src/main/boss/marisa.cpp']
    def clean(p):return re.sub(r'^#include.*$','',p.read_text(),flags=re.M).replace('unsigned int','uint16_t')
    code=clean(paths[0]).replace('unsigned line1, unsigned adr1, unsigned adr2','uint16_t line1, uint16_t adr1, uint16_t adr2');helper=function(clean(paths[1]),'sub_1A6C5').replace('vsync_Count1 = 0;', 'vsync_Count1 = 0;event(76);');code=code.replace('tile_mode = TM_NONE;', 'tile_mode = TM_NONE;event(77,TM_NONE);')
    sine=asm_values(a.rec98/'libs/master.lib/sin8[data].asm','dw');atan=asm_values(a.rec98/'libs/master.lib/atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;\nuint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\n'
    with tempfile.TemporaryDirectory(prefix='th02-sigma-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+MATH+polar+'\n#define int int16_t\n'+helper+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_sigma.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0;attacks=set();phases=set();finished=set()
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():raise ValueError(dict(frame=count,expected=x,actual=y))
                f=list(map(int,x.split()))
                if f[1]==2:
                    phase,pattern=f[39],f[41];phases.add(phase)
                    if phase in(1,3,5,7,9):attacks.add((phase,pattern))
                    if f[8]==2:finished.add(f[0])
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    required={(p,n)for p,amount in((1,3),(3,2),(5,2),(7,2),(9,3))for n in range(amount)}
    assert count==30*(1601+a.frames)and len(finished)==30 and phases==set(range(10))and required<=attacks,(count,finished,phases,required-attacks)
    files=[*paths,Path(__file__),ROOT/'tools/official-six/check_th02_sigma.lua',ROOT/'mod/GAME/original/pc98/th02_sigma.lua',ROOT/'mod/GAME/original/pc98/th02_marisa.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=30,phases=sorted(phases),attacks=[list(q)for q in sorted(attacks)],finished_series=len(finished),trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='完整原sigma.cpp及原共用自机入场辅助。五难度×效果开关×三种伤害（含完整一轮后才射击）；30槽图块、16槽圆形池全部字节、十阶段/12攻击、运动/球体与光束受弹、柱蓄力逐请求、击破GDC错位/减速与原Extra结束请求。命中、音频/像素/对话/等待/结算/MAINE交接为明确服务边界，不代表原生完整MAIN。')
    (ROOT/'tools/official-six/verification-th02-sigma.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原Extra Σ通过',count,'条，完成',len(finished),'组')
if __name__=='__main__':main()
