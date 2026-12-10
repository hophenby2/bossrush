#!/usr/bin/env python3
"""编译原完整dialog.cpp，对照六面文本/头像/滑动及续关分支请求。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <iostream>
#include <fstream>
#include <vector>
#define near
#define far
#define pascal
#define TOTAL_STAGE_COUNT 6
#define DS_COUNT 2
#define DS_PREBOSS 0
#define DS_POSTBOSS 1
#define PLAYFIELD_W 384
#define PLAYFIELD_LEFT 32
#define PLAYFIELD_RIGHT 416
#define PLAYFIELD_BOTTOM 384
#define RES_Y 400
#define GLYPH_H 16
#define GLYPH_HALF_W 8
#define TILE_H 16
#define TILE_W 16
#define DIALOG_BOX_LINES 2
#define DIALOG_LINE_LENGTH 36
#define DIALOG_LINE_SIZE 40
#define DIALOG_BOX_PART_W 32
#define DIALOG_BOX_PART_H 32
#define DIALOG_BOX_LEFT_W 96
#define FACE_W 48
#define FACE_H 48
#define PAT_PLAYCHAR_STILL 0
#define PAT_OPTION_A 72
#define PLAYER_OPTION_TO_OPTION_DISTANCE 48
#define PAT_DIALOG_BOX_LEFT_TOP 34
#define PAT_DIALOG_BOX_MIDDLE_TOP 37
#define PAT_DIALOG_BOX_RIGHT_TOP 38
#define PAT_DIALOG_BOX_LEFT_BOTTOM 42
#define PAT_DIALOG_BOX_MIDDLE_BOTTOM 45
#define PAT_DIALOG_BOX_RIGHT_BOTTOM 46
#define GC_RMW 0xc0
#define TX_WHITE 0xe1
#define TM_COL_0 0
#define TM_TILES 1
#define TM_NONE 2
#define KAJA_SONG_STOP 1
using pixel_t=int16_t;using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using tram_x_t=int16_t;using tram_cell_amount_t=int16_t;using tram_atrb2=uint8_t;using shiftjis_t=char;using shiftjis_kanji_t=uint16_t;using shiftjis_ank_amount_t=int16_t;using dialog_sequence_t=int16_t;
template<typename T,unsigned N>struct Array{T values[N];T&operator[](unsigned i){return values[i];}const T&operator[](unsigned i)const{return values[i];}constexpr unsigned count()const{return N;}T*data(){return values;}};
struct point_t{int16_t x,y;};point_t player_topleft{},player_option_left_topleft[2]{};
struct Resident{uint8_t continues_used;};Resident value{},*resident=&value;
int16_t stage_id=0,scroll_line=0;uint8_t tile_mode=1,page_front=1,page_back=0;uint16_t key_det=0;unsigned polls=0,keys_mode=0;
uint32_t event_hash,event_count,request_count;
void byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}void word(uint32_t&h,uint16_t n){byte(h,n);byte(h,n>>8);}
void event(int16_t a,int16_t b=0,int16_t c=0,int16_t d=0,int16_t e=0){for(auto n:{a,b,c,d,e})word(event_hash,n);++event_count;}
void overlay_wipe(){event(1);}void score_grant_current_delta_as_bonus(){event(2);}void graph_scrollup(int16_t n){event(3,n);}void palette_100(){event(4);}void graph_accesspage(int16_t n){event(5,n);}
void frame_delay(int16_t n){event(6,n);}void egc_start_copy(){event(7);}void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(8,x,y,w,h);}
void tiles_egc_render(){event(9);}void egc_off(){event(10);}void super_roll_put(int16_t x,int16_t y,int16_t n){event(11,x,y,n);}void super_roll_put_tiny(int16_t x,int16_t y,int16_t n){event(12,x,y,n);}
void grcg_setcolor(int16_t,int16_t n){event(13,n);}void grcg_boxfill(int16_t x,int16_t y,int16_t r,int16_t b){event(14,x,y,r,b);}void grcg_off(){event(15);}
void mpn_put_8(int16_t x,int16_t y,int16_t image){event(16,x,y,image);}
void text_putsa(int16_t x,int16_t y,const char*text,uint8_t atrb){event(17,x,y,atrb);unsigned n=strlen(text);word(event_hash,n);for(unsigned i=0;i<n;++i)byte(event_hash,text[i]);}
void input_reset_sense(){key_det=keys_mode==0?0:keys_mode==1?16:(polls%5==0?16:0);++polls;}void key_delay(){event(18);}
void snd_kaja_func(int16_t n,int16_t a){event(19,n,a);}void palette_white_out(int16_t n){event(20,n);}void palette_white_in(int16_t n){event(21,n);}void snd_se_play_force(int16_t n){event(22,n);}
std::vector<char>file_data;void file_ropen(const char*){};size_t file_size(){return file_data.size();}void file_read(void*dest,size_t n){memcpy(dest,file_data.data(),n);}void file_close(){}
char FW_0[]="\x82\x4f";char FW_1[]="\x82\x50";char FW_2[]="\x82\x51";char FW_3[]="\x82\x52";char FW_4[]="\x82\x53";char FW_5[]="\x82\x54";char FW_6[]="\x82\x55";char FW_7[]="\x82\x56";char FW_8[]="\x82\x57";char FW_9[]="\x82\x58";
'''
MAIN=r'''
unsigned cases=0;
void report(unsigned part){uint32_t hash=2166136261u;for(unsigned i=0;i<sizeof(dialog_text);++i)byte(hash,reinterpret_cast<uint8_t*>(dialog_text)[i]);std::cout<<cases<<' '<<part<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<polls<<' '<<+dialog_box_cur<<' '<<restore_tile_mode_none_at_post<<' '<<+tile_mode<<'\n';request_count+=event_count;event_hash=2166136261u;event_count=0;}
int main(int argc,char**argv){for(stage_id=0;stage_id<6;++stage_id){std::ifstream f(std::string(argv[1])+"/stage"+std::to_string(stage_id)+".txt",std::ios::binary);file_data.assign(std::istreambuf_iterator<char>(f),{});
 for(unsigned cont:{0,1,12,99})for(keys_mode=0;keys_mode<3;++keys_mode){
  resident->continues_used=cont;scroll_line=(cases*37)%400;page_back=cases%2;page_front=1-page_back;tile_mode=cases%3;polls=0;restore_tile_mode_none_at_post=false;memset(dialog_text,0,sizeof(dialog_text));dialog_load_and_init();
  player_topleft={208,320};player_option_left_topleft[0]={177,337};player_option_left_topleft[1]={193,353};event_hash=2166136261u;event_count=0;dialog_pre();report(0);
  if(stage_id==0||stage_id==2){dialog_script_generic_part_animate(0);dialog_post();dialog_pre();dialog_script_generic_part_animate(1);}
  else if(stage_id==1){dialog_script_stage2_pre_intro_animate();dialog_script_generic_part_animate(0);dialog_post();dialog_pre();dialog_script_generic_part_animate(1);}
  else if(stage_id==3){dialog_script_stage4_pre_intro_animate();dialog_script_generic_part_animate(0);dialog_script_stage4_pre_marisa_animate();dialog_post();dialog_pre();dialog_script_stage4_post_animate();}
  else if(stage_id==4){dialog_script_stage5_pre_intro_animate();dialog_script_stage5_pre_unsealed_animate();dialog_script_stage5_pre_winged_animate();dialog_post();dialog_pre();dialog_script_stage5_form1defeat_animate();if(!cont)dialog_script_stage5_post_animate();}
  else{dialog_script_extra_pre_intro_animate();dialog_script_generic_part_animate(0);dialog_post();dialog_pre();dialog_script_generic_part_animate(1);}
  report(1);dialog_post();report(2);++cases;
 }}std::cerr<<"requests "<<request_count<<'\n';}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/dialog/dialog.cpp';face=a.rec98/'th02/sprites/face.hpp';scroll=a.rec98/'th02/main/scroll.hpp';text_header=a.repo/'src/main/shiftjis/main.hpp'
    def clean(p):return re.sub(r'^#include.*$','',p.read_text(),flags=re.M)
    code=clean(source).replace('char* fn = "stage .txt";','char fn[] = "stage .txt";').replace('{ 0 },','{ static_cast<face_tile_topleft_t>(0) },')
    header=clean(face);scroll_code=clean(scroll).replace('extern uint8_t scroll_cycle;','').replace('extern pixel_length_8_t scroll_speed;','')
    blank=re.search(rb'^#define DIALOG_LINE_BLANK\s+"([^"]*)"',text_header.read_bytes(),re.M).group(1);defines='#define DIALOG_LINE_BLANK "'+''.join('\\x%02x'%n for n in blank)+'"\n'
    with tempfile.TemporaryDirectory(prefix='th02-dialog-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+defines+header+scroll_code+'\n#define int int16_t\n'+code+'\n#undef int\n'+MAIN)
        subprocess.run(['luajit','tools/official-six/check_th02_dialog.lua','--export',str(tmp)],cwd=ROOT,check=True)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++17','-Wno-write-strings','-Wno-unknown-pragmas','-Wno-deprecated-register','-Wno-braced-scalar-init',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.check_output([str(exe),str(tmp)],stderr=subprocess.PIPE);got=subprocess.check_output(['luajit','tools/official-six/check_th02_dialog.lua'],cwd=ROOT)
        x,y=want.decode().splitlines(),got.decode().splitlines();assert len(x)==len(y)==216
        for i,(u,v)in enumerate(zip(x,y)):
            if u.split()!=v.split():raise ValueError(dict(record=i,expected=u,actual=v))
    files=[source,face,scroll,text_header,Path(__file__),ROOT/'tools/official-six/check_th02_dialog.lua',ROOT/'mod/GAME/original/pc98/th02_dialog.lua',ROOT/'mod/GAME/original/2/dialog_sequences.lua',ROOT/'tools/official-six/export_th02_dialog.py']
    report=dict(passed=True,upstream_commit=head,cases=72,records=216,requests=sum(int(q.split()[4])for q in x),trace_sha256=hashlib.sha256(want).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='完整原dialog.cpp与face/scroll宏，六关实际TXT×四种续关数×三种按键输入。滑入/滑出、全部头像/文本逐字节、名字前6字节、正常/续关选段与原隐藏尾声、5120字节文本状态及全部有序请求；仅可写文件名改局部数组、零枚举显式转换以兼容现代C++，控制不变。像素/音频/命中/等待/按键等待/渐变/分数结算为服务边界，不代表原生完整MAIN。')
    (ROOT/'tools/official-six/verification-th02-dialog.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原完整对话通过72组/216条，',report['requests'],'请求')
if __name__=='__main__':main()
