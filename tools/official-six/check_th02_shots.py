#!/usr/bin/env python3
"""原shot.cpp三型武器与两页更新的全部38槽逐帧对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
from check_th02_math import asm_values
from check_th02_enemies import MATH
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#define near
#define pascal
#define PAGE_COUNT 2
#define RES_Y 400
#define SF_FREE 0
#define SF_ALIVE 1
#define SF_REMOVE 2
#define SHOT_LEVEL_MAX 9
#define scroll_screen_y_to_vram(ret,y) y;ret+=scroll_line;if(ret>=400){ret-=400;}
using screen_x_t=int16_t;using screen_y_t=int16_t;using vram_y_t=int16_t;using pixel_length_8_t=uint8_t;using vram_offset_t=uint16_t;using page_t=uint8_t;
struct screen_point_t{int16_t x,y;};enum player_hit_t:uint8_t{PLAYER_NOT_HIT=0,PLAYER_HIT=1,PLAYER_HIT_GAMEOVER=255};
bool reduce_effects;uint8_t shot_level,shot_param_1=64,shot_param_2=76;int8_t shot_option_frames_per_age=4;
uint8_t randring[256],randring_p=0;uint64_t random_samples=0;
uint8_t randring1_next8_and(uint8_t n){++random_samples;return randring[randring_p++]&n;}
uint32_t event_hash;unsigned event_count;
void hash_byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}
void event(int16_t a,int16_t b,int16_t c,int16_t d,int16_t e=0){for(auto n:{a,b,c,d,e}){hash_byte(event_hash,uint16_t(n)&255);hash_byte(event_hash,uint16_t(n)>>8);}++event_count;}
void tiles_invalidate_rect(int16_t x,int16_t y,int16_t w,int16_t h){event(1,x,y,w,h);}
void super_roll_put_tiny(int16_t x,int16_t y,int16_t p){event(2,x,y,p);}void super_roll_put(int16_t x,int16_t y,int16_t p){event(3,x,y,p);}
'''
MAIN=r'''
static_assert(sizeof(shot_t)==16,"original shot wire");
int main(int argc,char**argv){
 unsigned frames=argc>1?std::stoul(argv[1]):2048;for(unsigned i=0;i<256;++i)randring[i]=uint8_t(i*17+23);
 unsigned cases=0;
 for(int kind=0;kind<3;++kind)for(int level=0;level<10;++level)for(int effects=0;effects<2;++effects){
  shot_level=level;reduce_effects=effects;shots_clear();option_shots_active=false;shot_max_spread=0;
  if(kind==2)shot_option_frames_per_age=3;
  for(unsigned frame=0;frame<frames;++frame){
   page_back=frame%2;page_front=1-page_back;scroll_line=frame%400;stage_frame=frame;
   player_topleft={int16_t(40+(frame/32*47)%330),int16_t(32+(frame/64*67)%280)};
   player_option_left_topleft[page_back]={int16_t(player_topleft.x-16),int16_t(player_topleft.y+16)};
   player_option_left_left_on_back_page=&player_option_left_topleft[page_back].x;player_option_left_top_on_back_page=&player_option_left_topleft[page_back].y;
   shot_target_left=80+frame%280;shot_target_top=frame%97==0?-1:16+frame%200;
   event_hash=2166136261u;event_count=0;shots_invalidate();if(frame%271==0)shots_clear();
   if(frame%9==0){shot_param_1=level==9?(kind==0?48:kind==1?52:125):52;shot_param_2=level==9?(kind==0?76:kind==1?55:59):63;
    shot_max_spread=frame/9%27;if(kind==0)shot_a();else if(kind==1)shot_b();else shot_c();}
   if(frame%7==0){unsigned slot=frame/7%38;if(shots[slot].flag==SF_ALIVE){shots[slot].age=1+frame%7;shots[slot].velocity.x>>=3;shots[slot].velocity.y>>=3;}}
   shots_update_and_render();uint32_t hash=2166136261u;auto*bytes=reinterpret_cast<uint8_t*>(shots);
   for(unsigned i=0;i<sizeof(shots);++i)hash_byte(hash,bytes[i]);for(auto n:shot_frames)hash_byte(hash,n);
   std::cout<<cases<<' '<<frame<<' '<<hash<<' '<<event_hash<<' '<<event_count<<' '<<+randring_p<<' '<<random_samples<<' '
    <<+shot_param_1<<' '<<+shot_param_2<<' '<<+option_shots_active<<' '<<+shot_c_cycle<<' '<<shot_slot<<' '<<shot_top_new<<' '<<shot_target_left_unused<<'\n';
  }++cases;
 }
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--frames',type=int,default=2048);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/player/shot.cpp';header=a.repo/'src/main/player/shot.hpp'
    types=re.sub(r'^#include.*$','',header.read_text(),flags=re.M);types=types[types.index('struct shot_t'):types.index('extern shot_t')]
    code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M)
    lib=a.rec98/'libs/master.lib';sine=asm_values(lib/'sin8[data].asm','dw');atan=asm_values(lib/'atan8[data].asm','db')
    arrays='int16_t SinTable8[]={'+','.join(map(str,sine))+'};int16_t*CosTable8=SinTable8+64;uint8_t AtanTable8[]={'+','.join(map(str,atan))+'};\n'
    with tempfile.TemporaryDirectory(prefix='th02-shots-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+arrays+MATH+'\nint16_t iatan2(int16_t y,int16_t x){return angle16(x,y);}\n#pragma pack(push,2)\n'+types+'\n#define int int16_t\n'+code+'\n#undef int\n#pragma pack(pop)\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++14','-Wno-unknown-pragmas','-Wno-deprecated-register',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(a.frames)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        got=subprocess.Popen(['luajit','tools/official-six/check_th02_shots.lua',str(a.frames)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        trace=hashlib.sha256();count=0
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    f=Path(tempfile.gettempdir())/'th02-shot-mismatch.json';f.write_text(json.dumps(dict(frame=count,expected=x,actual=y),indent=2)+'\n')
                    raise ValueError((count,x,y,str(f)))
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0,want.stderr.read()+got.stderr.read()
        finally:
            for child in(want,got):
                if child.poll()is None:child.terminate();child.wait()
    assert count==60*a.frames
    files=[source,header,Path(__file__),ROOT/'tools/official-six/check_th02_shots.lua',ROOT/'mod/GAME/original/pc98/th02_shots.lua',ROOT/'mod/GAME/original/pc98/th02_math.lua']
    report=dict(passed=True,upstream_commit=head,frames=count,series=60,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='编译上游完整shot.cpp；三型×十等级×两种效果设置，全部38槽16字节与38个动画计数逐帧对照，包含原B型等级8落入9型分支、C型发射周期、池满、命中后的动画状态输入及有序显示请求。此检查不包含原ASM命中函数、控制/死亡/Bomb或完整MAIN。')
    (ROOT/'tools/official-six/verification-th02-shots.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原三型自机弹通过',count,'帧')
if __name__=='__main__':main()
