#!/usr/bin/env python3
"""编译原stage_loop，保持全部服务调用顺序，核对滚动与帧末时钟。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#define near
#define pascal
#define RES_Y 400
#define PAGE_COUNT 2
#define TILE_BITS_H 4
#define TILES_X 24
#define TILE_H 16
#define MAP_ROWS_PER_SECTION 8
#define INPUT_CANCEL 64
#define _outportb_(port,value) (void)(value)
#define egc_off_after_copy() ((void)0)
using pixel_t=int16_t;using pixel_delta_8_t=int8_t;using bool16=int16_t;using vram_y_t=int16_t;using vram_offset_t=uint16_t;using stage_progression_t=uint8_t;
bool quit=false,midboss_active=false,scroll_done=false;uint8_t page_back=0,page_front=0,scroll_speed=1,scroll_interval=4,scroll_cycle=0,scroll_speed_this_frame=0,playperf_max=3,stage_progression=0,slowdown_factor=1;
int16_t scroll_line=0,tile_rows_scrolled=0,tile_row_scrolled=0,midboss_tile_row,playperf=-6,vsync_Count1=0;vram_offset_t scroll_line_vo=0;
int8_t tile_line_at_top=0;uint16_t map_full_row_at_top_of_screen=23;int16_t map_length;uint32_t stage_frame=0;uint16_t key_det=0;
struct Resident{uint32_t frame=0;uint8_t demo_num=0;};Resident resident_value{},*resident=&resident_value;
unsigned profile,frame_limit;uint32_t event_hash=2166136261u;unsigned event_count=0;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}void hash_word(uint32_t&h,uint16_t n){hash_byte(h,n&255);hash_byte(h,n>>8);}
void event(uint16_t id){for(uint16_t n:{id,uint16_t(scroll_line),uint16_t(tile_rows_scrolled),uint16_t(scroll_speed_this_frame),uint16_t(stage_frame)})hash_word(event_hash,n);++event_count;}
void snd_se_update(){event_hash=2166136261u;event_count=0;event(1);}
void farfp_1F498(){event(2);if(profile&&stage_frame%97==0){scroll_speed=1<<(stage_frame/97%4);scroll_interval=1<<(stage_frame/97%3);}}
void bgm_show(){event(3);}void boss_bg_render(){event(4);}bool midboss_invalidate(){event(5);return stage_frame%31!=0;}
void farfp_26C3C(){event(6);}void player_invalidate(){event(7);}void bullets_invalidate(){event(8);}void farfp_23A72(){event(9);}
void items_invalidate(){event(10);}void sparks_invalidate(){event(11);}void sub_E2D9(){event(12);}void sub_16D9B(){event(13);}
void egc_start_copy_1(){}void farfp_1F4A0(){event(14);}void tiles_egc_render(){}void farfp_1F490(){event(15);}
void input_reset_sense(){event(16);}void DemoPlay(){}void player_controls_update(){event(17);}void bomb_update_and_render(){event(18);}
void farfp_26C40(){event(19);}int16_t boss_update(){event(20);return 0;}void midboss_update_and_render(){event(21);}void player_update_and_render(){event(22);}
void items_update_and_render(){event(23);}void farfp_23A76(){event(24);}void bullets_update_and_render(){event(25);}void sparks_update_and_render(){event(26);}
int16_t pause_menu(){return 0;}void farfp_1F494(){event(27);}bool farfp_1F48C(){event(28);return false;}
void score_delta_commit(){}void score_update_and_render();
inline pixel_delta_8_t tile_line_0(){return 0;}
'''
MAIN=r'''
unsigned stage_index;
void score_update_and_render(){
 event(29);std::cout<<profile<<' '<<stage_index<<' '<<stage_frame<<' '<<event_hash<<' '<<event_count;
 for(auto n:std::vector<int64_t>{page_back,page_front,scroll_line,scroll_speed,scroll_interval,scroll_cycle,scroll_speed_this_frame,scroll_done,tile_rows_scrolled,tile_row_scrolled,map_full_row_at_top_of_screen,tile_line_at_top,scroll_line_vo,resident->frame,playperf,midboss_active})std::cout<<' '<<n;std::cout<<'\n';
 if(stage_frame>=frame_limit)quit=true;
}
int main(int argc,char**argv){
 frame_limit=argc>1?std::stoul(argv[1]):20000;
 const int lengths[]={20,21,21,143,14,46},mid_rows[]={116,80,103,944,-1,200},intervals[]={4,4,4,1,1,2};
 for(profile=0;profile<2;++profile)for(stage_index=0;stage_index<6;++stage_index){
  page_back=0;page_front=1;scroll_line=0;scroll_cycle=0;scroll_done=false;scroll_speed_this_frame=0;scroll_line_vo=0;tile_rows_scrolled=tile_row_scrolled=0;map_full_row_at_top_of_screen=23;tile_line_at_top=0;stage_frame=0;midboss_active=false;
  map_length=lengths[stage_index];midboss_tile_row=mid_rows[stage_index];scroll_speed=stage_index==3?2:1;scroll_interval=intervals[stage_index];playperf=-6;playperf_max=profile?8:3;stage_loop();
 }
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--frames',type=int,default=20000);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/units/main_01a.cpp';tile=a.repo/'src/main/tile/tile.cpp';raw=source.read_text()
    definition=raw.index('int stage_loop(void)\n{');code=raw[definition:raw.index('// Segment 1, after the stage loop')]
    gdc=code.index('\t\t\tgdc_lines =');end=code.index('\t\t\tif(scroll_done)',gdc);code=code[:gdc]+code[end:]
    code=code.replace('\t\twhile(slowdown_factor > vsync_Count1) {\n\t\t}\n','')
    assert 'asm {'not in code and 'gdc_wait'not in code and 'while(slowdown_factor'not in code
    structs=raw[raw.index('struct scroll_line_on_page_t'):raw.index('extern uint8_t scroll_speed_this_frame;',raw.index('struct scroll_line_on_page_t'))]
    perf=raw[raw.index('inline void playperf_raise_over_time'):definition]
    raw=tile.read_text();start=raw.index('bool16 pascal tiles_scroll_and_egc_render_both');end=raw.index('// ZUN bloat: Generates',start)
    tile_clock=raw[start:end]+'}\n#undef row_offset\nreturn false;\n}\n'
    with tempfile.TemporaryDirectory(prefix='th02-clock-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+'\n#define int int16_t\n'+structs+tile_clock+perf+code+'\n#undef int\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th02_clock.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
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
    assert count==12*a.frames
    files=[source,tile,Path(__file__),ROOT/'tools/official-six/check_th02_clock.lua',ROOT/'mod/GAME/original/pc98/th02_clock.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=12,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='编译原stage_loop并保持全部逻辑和调用顺序，只移除硬件GDC端口绘制/忙等并以请求服务替换实体、图形和音频。图块函数保留原地图步进至停止判定，实际图块复制隔离。六关原参数与另一组明确的变速输入、双页失效/滚动、地图终止行自增/跳过cycle、16/32位计数及表现值提升共24万帧；不是完整实体、地图像素、真实中Boss/原生游戏执行。')
    (ROOT/'tools/official-six/verification-th02-clock.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN循环时钟通过',count,'帧')
if __name__=='__main__':main()
