#!/usr/bin/env python3
"""原魅魔两形态完整调度/结束与背景生产器，服务边界逐帧对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_marisa import ENV as MARISA_ENV
from check_th02_player import function
from check_th02_math import asm_values
ROOT=Path(__file__).resolve().parents[2]
ENV=MARISA_ENV.replace('uint8_t shottype;','uint8_t shottype,continues_used,stage;int16_t skill;int32_t score_highest,score;int8_t rem_lives,rem_bombs;').replace('if(std::string(fn)!="boss3.m")','if(std::string(fn)!="mima.m")').replace('union{int16_t drift_frames;}u3','union{int16_t drift_frames,turns_max;}u3').replace('void shots_clear(){event(71);}','void shots_clear(){event(71);}')
ENV=ENV.replace('return damage_mode==1&&fixture_frame%13==0?10:damage_mode==2?80:damage_mode==3&&w==24?1:0;','return damage_mode==0?(fixture_frame>=2000&&fixture_frame%13==0?5:0):2;')
ENV=ENV.replace('int n=std::string(fn)=="mima.bft"?0:std::string(fn)=="stage3_b.bft"?1:2;','int n=std::string(fn)=="mima.bft"?0:std::string(fn)=="mima1.bft"?3:std::string(fn)=="mima2.bft"?4:2;')+r'''
#define RES_X 640
#define PLAYER_W 32
#define BG_2_SPREAD_HORIZONTALLY_SYMMETRIC 35
#define BG_32_RING 39
#define BG_4_RING 33
#define BG_2_RING 34
#define BG_2_SPREAD_MEDIUM_AIMED 5
#define BG_3_SPREAD_NARROW 7
#define BSM_BOUNCE_TOP_BOTTOM 136
#define PAT_BULLET16_BALL 86
#define KAJA_SONG_FADE 2
int32_t score=0;uint8_t total_miss_count=0,total_bombs_used=0;int8_t lives=0;int16_t item_skill=0;bool finished=false;
void bullets_set_stack_multiplier(int16_t n){event(78,n);}
void circle_dots_put(int16_t x,int16_t y,int16_t r,int16_t step){event(79,x,y,r,step);}
void dialog_script_stage5_pre_intro_animate(){event(80,0);}void dialog_script_stage5_pre_unsealed_animate(){event(80,1);}
void dialog_script_stage5_pre_winged_animate(){event(80,2);}void dialog_script_stage5_form1defeat_animate(){event(80,3);}void dialog_script_stage5_post_animate(){event(80,4);}
void scoredat_game_clear_save(){event(81);}int16_t GameExecl(char*fn){if(std::string(fn)!="maine")std::abort();event(82);finished=true;return 0;}
'''
FIELDS='left_26C56,word_26C58,left_26C5A,x_26C5C,top_26C5E,word_26C60,top_26C62,y_26C64,word_26C66,word_26C68,word_26C6A,word_26CBC,word_26CBE,byte_26CC0,byte_26CC1,byte_26CC2,byte_26CC3,byte_26CC4,byte_26CC5,byte_26CC6,byte_26CC7,byte_26CC8,byte_26CC9,byte_26CCA,word_26CCC,word_26CCE,word_26CD0,angle_26CD2,byte_26CD3,byte_26CD4,point_26CD6.x,point_26CD6.y,angle_26CDA,speed_26CDB,angle_26CDC,point_26CDE.x,point_26CDE.y,angle_26CE2,direction_26CE3,angle_26CE4,word_26CE6,word_26CE8,word_26CEA,angle_26CEC,angle_26CED,angle_26CEE,byte_26CEF,word_26CF0,word_26CF2,word_26CF4,word_26CF6,byte_26CF8,byte_26CF9,byte_26CFA,angle_1EE54,word_1EE56'
MAIN=r'''
unsigned series=0;
void report(unsigned section,unsigned f){
 uint32_t hash=2166136261u;
 for(unsigned i=0;i<8;++i){for(unsigned page=0;page<2;++page){hash_word(hash,mima_sphere_left[page][i]);hash_word(hash,mima_sphere_top[page][i]);}hash_word(hash,mima_sphere_active[i]);}
 for(unsigned page=0;page<2;++page)for(auto n:{player_left_on_page[page],player_top_on_page[page],player_option_left_topleft[page].x,player_option_left_topleft[page].y})hash_word(hash,n);
 for(auto&p:Palettes)for(auto n:{p.c.r,p.c.g,p.c.b})hash_byte(hash,n);
 std::cout<<series<<' '<<section<<' '<<f<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples;
 for(auto n:std::vector<int64_t>{FIELDS,boss_left_on_page[0],boss_top_on_page[0],boss_left_on_page[1],boss_top_on_page[1],boss_phase_frame,boss_damage,byte_2066A,byte_2066B,patnum_2064E,byte_2066E,byte_2066F[0],byte_2066F[1],byte_20671,byte_20672,shot_target_left,shot_target_top,score_delta,score,player_invincibility_time,player_is_hit,bullet_special.u3.turns_max,PaletteTone,scroll_line,scroll_line_vo,tile_mode,finished,resident->score_highest,resident->score,resident->skill,resident->stage,resident->rem_lives,resident->rem_bombs,item_skill})std::cout<<' '<<n;std::cout<<'\n';
}
void reset(){
 RESET_FIELDS
 for(unsigned i=0;i<8;++i){mima_sphere_active[i]=0;for(unsigned page=0;page<2;++page)mima_sphere_left[page][i]=mima_sphere_top[page][i]=0;}
 for(unsigned page=0;page<2;++page)boss_left_on_page[page]=boss_top_on_page[page]=player_left_on_page[page]=player_top_on_page[page]=player_option_left_topleft[page].x=player_option_left_topleft[page].y=0;
 boss_phase_frame=boss_damage=patnum_2064E=byte_2066A=byte_2066B=byte_2066E=byte_2066F[0]=byte_2066F[1]=byte_20671=byte_20672=shot_target_left=shot_target_top=score_delta=score=player_invincibility_time=scroll_line=scroll_line_vo=super_patnum=0;tile_mode=1;player_is_hit=false;finished=false;randring_p=0;random_samples=0;PaletteTone=100;bullet_special.u3.turns_max=0;total_miss_count=7;total_bombs_used=3;item_skill=31;lives=2;bombs=4;resident->score_highest=123456;resident->score=resident->skill=resident->stage=resident->rem_lives=resident->rem_bombs=0;
 for(unsigned i=0;i<16;++i){Palettes[i].c.r=i*7;Palettes[i].c.g=i*11;Palettes[i].c.b=i*13;}
}
void inputs(unsigned f){fixture_frame=f;page_back=f%2;page_front=1-page_back;stage_frame=f;player_topleft={int16_t(40+(f/32*47)%330),int16_t(16+(f/64*67)%300)};player_is_hit=false;for(unsigned page=0;page<2;++page){player_left_on_page[page]=player_topleft.x;player_top_on_page[page]=player_topleft.y;}}
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):30000;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 for(rank=0;rank<5;++rank)for(unsigned effects=0;effects<2;++effects)for(unsigned cont=0;cont<2;++cont)for(damage_mode=0;damage_mode<2;++damage_mode){
  reset();reduce_effects=effects;resident->continues_used=cont;
  for(unsigned f=0;f<256;++f){inputs(f);byte_26CC1=f;byte_26CC2=f/2;byte_26CC3=f%16;byte_26CC4=(f+3)%16;byte_26CC5=(f+9)%16;event_hash=2166136261u;event_count=0;mima_bg_render();report(0,f);}
  event_hash=2166136261u;event_count=0;scroll_line=37;mima_init();report(1,0);
  for(unsigned f=0;f<frames;++f){inputs(f);event_hash=2166136261u;event_count=0;if(!finished){mima_17E91();boss_left_on_back_page=&boss_left_on_page[page_back];boss_top_on_back_page=&boss_top_on_page[page_back];*boss_left_on_back_page=boss_left_on_page[page_front];*boss_top_on_back_page=boss_top_on_page[page_front];mima_update();}report(2,f);}++series;
 }
}
'''.replace('FIELDS',FIELDS)
# 替换占位符时保留每个原字段独立赋值及两组矢量坐标。
MAIN=MAIN.replace('RESET_'+FIELDS,';'.join(x+'=0'for x in FIELDS.split(','))+';')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=30000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    paths=[a.repo/'src/main/boss/mima.cpp',a.repo/'src/main/boss/b5_.cpp',a.repo/'src/main/boss/marisa.cpp']
    def clean(p):return re.sub(r'^#include.*$','',p.read_text(),flags=re.M).replace('unsigned int','uint16_t').replace('extern bool byte_2066A;','extern uint8_t byte_2066A;')
    code=clean(paths[0])+clean(paths[1]);marisa=clean(paths[2]).replace("void pascal near sub_1A423", "void near sub_1A423");helpers=''.join(function(marisa,n)for n in('sub_1A423','sub_1A46B','sub_1A529','sub_1A6C5'))
    code=code.replace('vsync_Count1 = 0;', 'vsync_Count1 = 0;event(76);').replace('tile_mode = TM_NONE;', 'tile_mode = TM_NONE;event(77,TM_NONE);')
    helpers=helpers.replace('vsync_Count1 = 0;', 'vsync_Count1 = 0;event(76);')
    code=code.replace(function(code,'mima_17F27'),'''void mima_17F27(){if(byte_2066B){byte_26CC6++;if((byte_26CC6&3)==0){grcg_setcolor(GC_RMW,4);event(83,*boss_left_on_back_page,*boss_top_on_back_page,patnum_2064E);grcg_off();byte_2066B=false;return;}}for(int16_t part=0;part<3;++part)super_put_rect(boss_left_on_page[page_back]+part*48,boss_top_on_page[page_back],patnum_2064E+part);}''')
    sine=asm_values(a.rec98/'libs/master.lib/sin8[data].asm','dw');arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;\n'
    from check_th02_stones import MATH
    atan=asm_values(a.rec98/'libs/master.lib/atan8[data].asm','db');arrays+='uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    polar='int16_t polar_x_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*CosTable8[a])>>8);}\nint16_t polar_y_fast(int16_t c,int16_t r,uint8_t a){return c+((int32_t(r)*SinTable8[a])>>8);}\nint16_t iatan2(int16_t y,int16_t x){return angle16(x,y);}\n\n'
    with tempfile.TemporaryDirectory(prefix='th02-mima-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+MATH+polar+'\n#define int int16_t\n'+helpers+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-write-strings',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_mima.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0;attacks=set();phases=set();finished=set()
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():raise ValueError(dict(frame=count,expected=x,actual=y))
                f=list(map(int,x.split()))
                if f[1]==2:
                    phase,pattern=f[17],f[18];phases.add(phase)
                    if phase in(1,3,5,7,9):attacks.add((phase,pattern))
                    if f[89]:finished.add(f[0])
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==40*(257+a.frames);assert len(finished)==40 and set(range(11))<=phases,(finished,phases)
    required={(p,n)for p in(1,3,5,9)for n in range(3)}|{(7,n)for n in range(8)};assert required<=attacks,(required-attacks)
    files=[*paths,Path(__file__),ROOT/'tools/official-six/check_th02_mima.lua',ROOT/'mod/GAME/original/pc98/th02_mima.lua',ROOT/'mod/GAME/original/pc98/th02_marisa.lua']
    report=dict(passed=True,upstream_commit=head,records=count,series=40,phases=sorted(phases),attacks=[list(q)for q in sorted(attacks)],finished_series=len(finished),trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='完整原mima.cpp/b5_.cpp与原魔理沙共用入场辅助；五难度×效果开关×续关0/1×两种伤害输入。背景256组/序列独立核对，连续战斗仅调用原球失效和双页同步、不逐帧绘制背景丝带；全部原控制/球池/调色板、正常/续关结尾和记录/skill请求。闪光掩码像素、命中、声音/等待/对话/MAINE结束交接为边界，不代表原生完整MAIN。')
    (ROOT/'tools/official-six/verification-th02-mima.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原魅魔通过',count,'条，完成',len(finished),'组')
if __name__=='__main__':main()
