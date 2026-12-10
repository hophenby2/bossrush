#!/usr/bin/env python3
"""直接编译上游stage_data_load函数，核对真实六关数据及跨关脚本库。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
HEADER=r'''
#include <cstdint>
#include <cstddef>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
#define far
#define near
#define __seg
using screen_x_t=int16_t;using screen_y_t=int16_t;using pixel_t=int16_t;
struct screen_point_t{int16_t x,y;};
enum{RANK_EASY=0,RANK_NORMAL=1,RANK_HARD=2,RANK_LUNATIC=3};
#pragma pack(push,2)
'''
MIDDLE=r'''
#pragma pack(pop)
static_assert(offsetof(stage_formation_t,w)==28);
stage_formation_t stage_formations[128]{};
uint8_t map[320]{};uint16_t super_patsize[65536]{};
int stage_id;int16_t rank;
const int STAGE_FORMATION_SCRIPT_SIZE=64,STAGE_LINE_COLUMNS=49;
int16_t*stage_lines[49]{};int stage_line_count,map_length;
uint8_t stage_formation_script_count,stage_formation_scripts[40][64]{};
std::vector<uint8_t> input;size_t input_at;unsigned fill_value;
void file_ropen(const char*){input_at=0;}
void file_read(void*to,size_t n){if(n>input.size()-input_at)throw 1;memcpy(to,input.data()+input_at,n);input_at+=n;}
void file_close(){}
void*hmem_allocbyte(size_t n){void*p=malloc(n+512);memset(p,fill_value,n+512);return p;}
void hmem_free(void*p){free(p);}
'''
FOOTER=r'''
void word(FILE*f,uint16_t n){fputc(n&255,f);fputc(n>>8,f);}
int main(int argc,char**argv){
 if(argc!=6)return 2;rank=std::stoi(argv[2]);unsigned seed=std::stoul(argv[3]);fill_value=std::stoul(argv[4]);
 for(unsigned i=0;i<65536;++i)super_patsize[i]=uint16_t(i*31+seed);
 FILE*out=fopen(argv[5],"wb");if(!out)return 3;
 for(stage_id=0;stage_id<6;++stage_id){
  std::ifstream in(std::string(argv[1])+"/stage"+std::to_string(stage_id)+".dt1",std::ios::binary);
  input.assign(std::istreambuf_iterator<char>(in),{});stage_data_load();
  const int owned=stage_id==3 ? 266 : stage_line_count;
  word(out,map_length);word(out,0); // formation count is emitted below via its original file header.
  long position=ftell(out);fseek(out,-2,SEEK_CUR);
  const unsigned map_size=input[4]+input[5]*256;
  const unsigned count=input[6+map_size]+input[7+map_size]*256;word(out,count);fseek(out,position,SEEK_SET);
  word(out,stage_formation_script_count);word(out,stage_line_count);word(out,owned);fwrite(map,1,map_length,out);
  for(unsigned i=0;i<count;++i){auto&f=stage_formations[i];fwrite(&f,1,28,out);word(out,f.w);word(out,f.h);
   word(out,(f.script-&stage_formation_scripts[0][0])/64);
  }
  fwrite(stage_formation_scripts,1,sizeof(stage_formation_scripts),out);
  for(int row=0;row<owned;++row)for(int col=0;col<49;++col)word(out,stage_lines[col][row]);
  if(stage_id==3){if(stage_line_count!=270)return 4;
   for(int row=266;row<270;++row){if(uint16_t(stage_lines[0][row])!=fill_value*257)return 5;
    for(int col=1;col<49;++col)if(stage_lines[col][row]!=fill_value)return 6;}
  }
  for(auto*p:stage_lines)free(p);
 }
 fclose(out);return 0;
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/units/main_05.cpp';header=a.repo/'src/main/enemy/enemy.hpp'
    text=source.read_text();body=text[text.index('void stage_data_load(void)'):text.index('void stage_data_free(void)')]
    body=body.replace('fn = "STAGE .DT1";','char writable_name[]="STAGE .DT1";fn=writable_name;')
    types=header.read_text();types=types[types.index('struct stage_formation_t'):types.index('static const int STAGE_FORMATION_COUNT')]
    records=[]
    with tempfile.TemporaryDirectory(prefix='th02-stage-oracle-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(HEADER+types+MIDDLE+body+FOOTER);exe=tmp/'oracle'
        subprocess.run(['c++','-O2','-std=c++17',str(cpp),'-o',str(exe)],check=True)
        subprocess.run(['luajit','tools/official-six/check_th02_stage.lua','--export',str(tmp)],cwd=ROOT,check=True)
        manifest=json.loads((ROOT/'tools/official-six/pc98-raw-2-manifest.json').read_text())['source']['members']
        for stage in range(6):assert hashlib.sha256((tmp/f'stage{stage}.dt1').read_bytes()).hexdigest()==manifest[f'a1/STAGE{stage}.DT1']['sha256']
        for rank in (0,1,2,3,4,255,256,258,259,-1):
            for seed in (0,255,256,65535):
                got=tmp/'lua.bin';subprocess.run(['luajit','tools/official-six/check_th02_stage.lua',str(rank),str(seed),str(got)],cwd=ROOT,check=True)
                for fill in (0xa5,0x5a):
                    want=tmp/'cpp.bin';subprocess.run([str(exe),str(tmp),str(rank),str(seed),str(fill),str(want)],check=True)
                    assert got.read_bytes()==want.read_bytes(),(rank,seed,fill)
                records.append(dict(rank=rank,size_seed=seed,sha256=hashlib.sha256(got.read_bytes()).hexdigest(),bytes=got.stat().st_size))
    files=[source,header,Path(__file__),ROOT/'tools/official-six/check_th02_stage.lua',ROOT/'mod/GAME/original/pc98/th02_stage.lua',ROOT/'tools/official-six/pc98-raw-2-manifest.json']
    report=dict(passed=True,upstream_commit=head,series=records,stage_loads=len(records)*6*2,unowned_spawn_bytes=200,
        sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},
        scope='直接编译上游加载函数，六关连续装载的地图、编队全部字段、难度变换、图像尺寸、40×64字节跨关脚本库/别名、真实时间表逐字节核对。两种堆填充值证明STAGE3最后200字节不属于文件；Lua需显式选择截断该未拥有范围。无原始16位CPU、敌机执行、Boss、绘制或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th02-stage.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02上游关卡加载函数通过',report['stage_loads'],'次，已核对四面200字节未拥有范围')
if __name__=='__main__':main()
