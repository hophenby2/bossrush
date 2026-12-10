#!/usr/bin/env python3
"""NPC精灵、滚动/平面、WORD地址、三倍缩放及GRCG形状的实际像素核对。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from import_sources import run
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "reimu.hpp"
#include "marisa.hpp"
#include "yuuka5.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <sstream>
namespace p=th04::portable;
using Bytes=std::vector<std::uint8_t>;
Bytes load(std::string path){std::ifstream f(path,std::ios::binary);if(!f)throw std::runtime_error("asset");return Bytes(std::istreambuf_iterator<char>(f),{});}
int main(int argc,char** argv){std::vector<p::sprite::Sheet> sheets;for(auto name:{"MIKO32.BFT","ST04.BB1","ST04.BB2"})sheets.emplace_back(load(std::string(argv[2])+"/"+name));std::ifstream in(argv[1]);std::string row;
while(std::getline(in,row)){std::istringstream r(row);char op;r>>op;std::vector<int> t;int value;while(r>>value)t.push_back(value);std::vector<std::uint8_t> page(640*400);for(unsigned i=0;i<page.size();++i)page[i]=std::uint8_t((i*73+t.back())&15);auto read=[&](int x,int y){return page[y*640+x];};auto write=[&](int x,int y,std::uint8_t c){page[y*640+x]=c;};
if(op=='S'){auto& s=sheets[t[1]];if(t[0]==0)p::reimu::raster_sprite(s,t[2],t[3],t[4],p::orange::DrawKind(t[5]),read,write);else if(t[0]==1)p::marisa::raster_sprite(s,t[2],t[3],t[4],p::orange::DrawKind(t[5]),read,write);else p::yuuka5::raster_sprite(s,t[2],t[3],t[4],p::yuuka5::DrawKind(t[5]),read,write);}
else {std::vector<p::motion::Point> points;if(op=='D')points=p::yuuka5::disc_pixels({std::int16_t(t[0]),std::int16_t(t[1])},std::uint16_t(t[2]));else if(op=='R')points=p::yuuka5::rectangle_pixels({std::int16_t(t[0]),std::int16_t(t[1])},{std::int16_t(t[2]),std::int16_t(t[3])});else if(op=='V')points=p::yuuka5::vertical_line_pixels(std::int16_t(t[0]),std::int16_t(t[1]),std::int16_t(t[2]));else throw std::runtime_error("operation");for(auto point:points)write(point.x,point.y,11);}
std::cout.write(reinterpret_cast<const char*>(page.data()),page.size());}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--thtk',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93';files=[src/f for f in('reimu_render.cpp','marisa_render.cpp','yuuka5_render.cpp','grcg_raster.cpp','sprite_sheet.cpp','orange_render.cpp','kurumi_render.cpp','thick_lasers.cpp','motion.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-raster-')as raw:
        tmp=Path(raw);assets=tmp/'assets';assets.mkdir();run([a.thtk/'thdat','-C',assets,'-x',4,a.inputs/'th04/東方幻想.郷']);cpp=tmp/'oracle.cpp';cpp.write_text(CPP);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),str(cpp),*map(str,files),'-o',str(exe)],check=True)
        rows=[];edges=(-32768,-17,-16,-1,0,31,32,415,639,640,32767);tops=(-32768,-1,0,16,368,399,400,32767)
        for owner in range(3):
            for sheet,name in enumerate(('MIKO32.BFT','ST04.BB1','ST04.BB2')):
                raw=(assets/name).read_bytes();first,last=struct.unpack_from('<2H',raw,12);count=last-first+1
                for i,(image,left,top,kind)in enumerate(itertools.product((0,count-1),edges,tops,((0,6,7)if owner==0 else(0,1,7,8)if owner==1 else(0,1,10)))):
                    if i%7==0:rows.append(('S',owner,sheet,image,left,top,kind,i%16))
        for i,(x,y,radius)in enumerate(itertools.product((-32768,32,224,415,32767),(-32768,16,200,383,32767),(0,1,16,64,255,1024,32767,32768,65535))):
            if i%5==0:rows.append(('D',x,y,radius,i%16))
        for i,(x,y,ex,ey)in enumerate(itertools.product((-32768,-1,32,415,32767),(-32768,16,383,32767),(-32768,0,31,416,32767),(-32768,-1,16,384,32767))):
            if i%17==0:rows.append(('R',x,y,ex,ey,i%16))
        rows +=[('V',x,first,last,i%16)for i,(x,first,last)in enumerate(itertools.product((31,32,415,416),(-32768,-1,16,383,32767),(-32768,0,16,384,32767)))]
        fixture=tmp/'fixtures.txt';fixture.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));want=subprocess.Popen([str(exe),str(fixture),str(assets)],stdout=subprocess.PIPE);got=subprocess.Popen(['luajit','tools/official-six/check_th04_raster.lua',str(fixture)],cwd=ROOT,stdout=subprocess.PIPE);trace=hashlib.sha256()
        try:
            for i,row in enumerate(rows):
                x,y=want.stdout.read(640*400),got.stdout.read(640*400)
                if len(x)!=640*400 or len(y)!=640*400 or x!=y:
                    at=next((j for j,(l,r)in enumerate(zip(x,y))if l!=r),min(len(x),len(y)));raise AssertionError(dict(case=i,input=row,pixel=at,expected=x[max(0,at-2):at+3].hex(),actual=y[max(0,at-2):at+3].hex()))
                trace.update(x)
            assert not want.stdout.read(1)and not got.stdout.read(1);assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[ROOT/'mod/GAME/original/pc98/th04_sprites.lua',ROOT/'mod/GAME/original/pc98/th04_grcg.lua',ROOT/'tools/official-six/check_th04_raster.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),pixel_bytes=len(rows)*640*400,trace_sha256=trace.hexdigest(),scope='CPU三类NPC精灵完整索引画面，含有符号顶部/底部滚动、单平面按位混色/白闪、WORD VRAM地址及3倍缩放；实心圆/矩形/竖线的极值WORD裁剪。非Metal完整场景。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-raster.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04 NPC/图形像素对照通过',len(rows),'组',len(rows)*640*400,'字节')
if __name__=='__main__':main()
