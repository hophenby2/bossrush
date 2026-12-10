#!/usr/bin/env python3
"""原TH02完整HUD与覆盖层字形/属性输出对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstring>
#include <iostream>
#include <algorithm>
#define near
#define far
#define pascal
#define GAME 2
#define TX_WHITE 225
#define TX_YELLOW 193
#define TX_RED 65
#define TX_MAGENTA 97
#define TX_BLUE 33
#define TX_GREEN 129
#define TX_CYAN 161
#define TX_BLACK 1
#define RANK_COUNT 5
#define RANK_EASY 0
#define RANK_NORMAL 1
#define RANK_HARD 2
#define SCORE_DIGITS 8
#define POWER_MAX 80
#define SHOT_LEVEL_MAX 9
#define LIVES_MAX 5
#define BOMBS_MAX 5
#define GAIJI_TRAM_W 2
#define PLAYFIELD_W 384
#define GLYPH_FULL_W 16
#define PLAYFIELD_TRAM_TOP 1
#define PLAYFIELD_TRAM_BOTTOM 24
#define PLAYFIELD_TRAM_LEFT 4
#define PLAYFIELD_TRAM_RIGHT 52
using score_t=int32_t;using tram_x_t=int16_t;using tram_y_t=int16_t;using utram_x_t=uint16_t;using utram_y_t=uint16_t;using tram_cell_amount_t=int16_t;using shiftjis_kanji_amount_t=int16_t;
struct Resident{int16_t continues_used;};Resident resident_value{},*resident=&resident_value;
uint8_t power,rank;int32_t hiscore;int16_t hiscore_continues;
uint16_t codes[2000],attributes[2000];uint32_t waits;
void gaiji_putca(int16_t x,int16_t y,int16_t glyph,uint8_t attr){unsigned at=y*80+x;auto code=(glyph%128)*256+86+glyph/128;codes[at]=code;codes[at+1]=code|32768;attributes[at]=attributes[at+1]=attr;}
void gaiji_putsa(int16_t x,int16_t y,const void*data,uint8_t attr){auto*s=static_cast<const uint8_t*>(data);for(;*s;++s,x+=2)gaiji_putca(x,y,*s,attr);}
void text_putca(int16_t x,int16_t y,int16_t c,uint8_t attr){codes[y*80+x]=c;attributes[y*80+x]=attr;}
void frame_delay(int16_t n){waits+=n;}
void dump(){uint32_t h=2166136261u;for(auto*data:{codes,attributes})for(unsigned i=0;i<2000;++i)for(unsigned shift:{0,8})h=(h^uint8_t(data[i]>>shift))*16777619u;std::cout<<h<<' '<<+shot_level<<' '<<waits<<'\n';}
'''
MAIN=r'''
int main(){for(unsigned f=0;f<4096;++f){memset(codes,0,sizeof codes);memset(attributes,0,sizeof attributes);waits=0;power=f%81;rank=f%5;lives=int(f%9)-2;bombs=int((f/9)%9)-2;score=f*9171%10000000;hiscore=f*1387%10000000;resident->continues_used=f%33;hiscore_continues=f%17;hud_put();dump();}
for(unsigned f=0;f<128;++f){memset(codes,0,sizeof codes);memset(attributes,0,sizeof attributes);waits=0;overlay_uint_put(4,10,f%8+1,f*129379);dump();}
for(unsigned f=0;f<3;++f){memset(codes,0,sizeof codes);memset(attributes,0,sizeof attributes);waits=0;if(f==0)overlay_stage_enter_animate();else if(f==1)overlay_stage_leave_animate();else overlay_wipe();dump();}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    source=a.repo/'src/main/hud/hud.cpp';overlay=a.rec98/'th02/main/hud/overlay.cpp';gaiji=a.rec98/'th02/gaiji/gaiji.h';macros=a.rec98/'th02/gaiji/from_2.h';hud_header=a.rec98/'th02/main/hud/hud.hpp';score_header=a.rec98/'th02/gaiji/score_p.hpp';overlay_header=a.rec98/'th02/main/hud/overlay.hpp'
    def clean(text):return re.sub(r'^\s*#(?:include|pragma).*$', '',text,flags=re.M)
    enum=clean(gaiji.read_text()).replace('typedef enum {','enum gaiji_th02_t : uint8_t {').replace('} gaiji_th02_t;','};')
    hud=clean(source.read_text()).replace('char x[','uint8_t x[').replace('unsigned int','uint16_t')
    decl=ENV.replace('void dump(){','void dump();\nvoid dump(){')
    # dump在原HUD定义shot_level之后编译，其余桩先声明以供原函数使用。
    head,tail=decl.split('void dump();\n',1)
    code=head+macros.read_text()+enum+'\n#define int int16_t\n'+clean(hud_header.read_text())+clean(overlay_header.read_text())+hud+clean(score_header.read_text())+clean(overlay.read_text())+'\n#undef int\n'+tail+MAIN
    with tempfile.TemporaryDirectory(prefix='th02-hud-')as folder:
        tmp=Path(folder);cpp=tmp/'oracle.cpp';cpp.write_text(code);exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++17','-Wno-c++11-narrowing',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.check_output([str(exe)]);got=subprocess.check_output(['luajit','tools/official-six/check_th02_hud.lua'],cwd=ROOT)
        x,y=want.decode().splitlines(),got.decode().splitlines();assert len(x)==len(y)==4227
        for i,(u,v)in enumerate(zip(x,y)):
            if u.split()!=v.split():raise ValueError(dict(record=i,expected=u,actual=v))
    files=[source,overlay,gaiji,macros,hud_header,score_header,overlay_header,Path(__file__),ROOT/'tools/official-six/check_th02_hud.lua',ROOT/'mod/GAME/original/pc98/th02_hud.lua']
    report=dict(passed=True,cases=len(x),upstream_commit=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip(),trace_sha256=hashlib.sha256(want).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原hud.cpp全部HUD函数及overlay.cpp数字/擦除；4096组五难度/Power/分数/续关/有符号残机Bomb，128组覆盖数字及3组渐变/擦除，完整2000字符与属性双库、shot_level及等待VF。像素字体复用已逐像素对照的master.lib文本实现；不含原生整关。')
    (ROOT/'tools/official-six/verification-th02-hud.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原HUD对照通过',len(x),'组')
if __name__=='__main__':main()
