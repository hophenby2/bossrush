#!/usr/bin/env python3
"""完整原stage/bonus.cpp的16位计算、显示字段及奖金提交顺序对照。"""
import argparse,hashlib,json,re,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ENV=r'''
#include <cstdint>
#include <cstring>
#include <iostream>
#define near
#define far
#define pascal
#define PLAYFIELD_TRAM_LEFT 4
#define PLAYFIELD_TRAM_CENTER_X 28
#define PLAYFIELD_TRAM_RIGHT 52
#define GAIJI_TRAM_W 2
#define BONUS_LABEL_TRAM_W 12
#define TX_WHITE 0xe1
#define INPUT_UP 1
#define gb_B 0xab
#define gb_O 0xb8
#define gb_N 0xb6
#define gb_U 0xbe
#define gb_S 0xbc
#define gs_NULL 0
using tram_cell_amount_t=int16_t;using tram_x_t=int16_t;using tram_y_t=int16_t;using shiftjis_t=char;using score_t=int32_t;
struct Resident{uint8_t start_bombs,start_lives;};Resident resident_value{},*resident=&resident_value;
uint8_t rank=0,stage_bombs_used=0,stage_miss_count=0;int16_t playperf=0,point_items_collected=0;uint32_t sigma_frame=0;int32_t score_delta=0;uint16_t key_det=0;
uint32_t event_hash;unsigned event_count;
void byte(uint32_t&h,uint8_t n){h=(h^n)*16777619u;}void word(uint32_t&h,uint16_t n){byte(h,n);byte(h,n>>8);}
void event(uint32_t a,uint32_t b=0,uint32_t c=0,uint32_t d=0,uint32_t e=0){for(auto n:{a,b,c,d,e}){word(event_hash,n);word(event_hash,n>>16);}++event_count;}
void string_event(uint32_t kind,int16_t x,int16_t y,const void*data,uint8_t attr){event(kind,x,y,attr);auto*text=reinterpret_cast<const char*>(data);unsigned len=strlen(text);word(event_hash,len);for(unsigned i=0;i<len;++i)byte(event_hash,text[i]);}
void overlay_wipe(){event(1);}void palette_settone(int16_t n){event(2,n);}void gaiji_putsa(int16_t x,int16_t y,const void*data,uint8_t a){string_event(3,x,y,data,a);}
void text_putsa(int16_t x,int16_t y,const char*data,uint8_t a){string_event(4,x,y,data,a);}void overlay_uint_put(int16_t x,int16_t y,int16_t digits,uint32_t val){event(5,x,y,digits,val);}
void snd_se_reset(){event(6);}void score_grant_current_delta_as_bonus(){event(7);}void snd_se_update(){event(8);}void key_delay(){event(9);}
'''
MAIN=r'''
int main(){for(unsigned extra=0;extra<2;++extra)for(unsigned f=0;f<4096;++f){
 rank=f%5;playperf=f%23-6;stage_miss_count=f*3%256;stage_bombs_used=f*7%256;resident->start_bombs=f%5;resident->start_lives=f/5%5;point_items_collected=f*113%32768;sigma_frame=f*65537;score_delta=f*9171;event_hash=2166136261u;event_count=0;key_det=0;
 if(extra)stage_extra_clear_bonus_animate();else stage_clear_bonus_animate();std::cout<<extra<<' '<<f<<' '<<score_delta<<' '<<event_hash<<' '<<event_count<<' '<<key_det<<'\n';}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333');source=a.repo/'src/main/stage/bonus.cpp';labels=a.repo/'src/main/shiftjis/bonus_d.hpp'
    raw=re.sub(rb'"([^"\r\n]*)"',lambda m:b'"'+b''.join(b'\\x%02x'%n for n in m.group(1))+b'"',labels.read_bytes()).decode('ascii')
    code=re.sub(r'^#include.*$','',source.read_text(),flags=re.M).replace('char x[6]','uint8_t x[6]')
    with tempfile.TemporaryDirectory(prefix='th02-bonus-oracle-')as folder:
        tmp=Path(folder);cpp=tmp/'oracle.cpp';cpp.write_text(ENV+raw+'\n#define int int16_t\n'+code+'\n#undef int\n'+MAIN);exe=tmp/'oracle'
        subprocess.run(['c++','-O2','-std=c++17',str(cpp),'-o',str(exe)],check=True)
        want=subprocess.check_output([str(exe)]);got=subprocess.check_output(['luajit','tools/official-six/check_th02_bonus.lua'],cwd=ROOT);x,y=want.decode().splitlines(),got.decode().splitlines();assert len(x)==len(y)==8192
        for i,(u,v)in enumerate(zip(x,y)):
            if u.split()!=v.split():raise ValueError(dict(record=i,expected=u,actual=v))
    files=[source,labels,Path(__file__),ROOT/'tools/official-six/check_th02_bonus.lua',ROOT/'mod/GAME/original/pc98/th02_bonus.lua',ROOT/'mod/GAME/original/2/bonus_text.lua',ROOT/'tools/official-six/export_th02_bonus.py']
    report=dict(passed=True,upstream_commit=head,cases=8192,requests=sum(int(q.split()[4])for q in x),trace_sha256=hashlib.sha256(want).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='完整原bonus.cpp两种奖金控制：五难度/表现值、BYTE死亡/Bomb计数、初始资源、点道具与32位Sigma时钟边界。16位行求和/时间回卷和32位乘法、CP932标签/gaiji标题/全部数字字段、delta保留及提交顺序；标题char按原无符号字节编译。实际分数授予、音频/像素与按键等待为明确服务边界，非原生整关。')
    (ROOT/'tools/official-six/verification-th02-bonus.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原奖金通过8192组，',report['requests'],'请求')
if __name__=='__main__':main()
