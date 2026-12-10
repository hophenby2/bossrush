#!/usr/bin/env python3
"""TH04全部七面滚动驱动、完整图块环、延后重绘边界及八套MPN逐字节对照。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
from import_sources import run
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "stage_background.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
namespace t=th04::portable::stage;
t::Bytes load(const std::string& path){std::ifstream in(path,std::ios::binary);if(!in)throw std::runtime_error("missing asset");return t::Bytes(std::istreambuf_iterator<char>(in),{});}
void byte(unsigned n){constexpr char h[]="0123456789abcdef";std::cout<<h[(n>>4)&15]<<h[n&15];}
void ring(const t::Background& s){for(const auto& row:s.ring())for(auto n:row){byte(n);byte(n>>8);}}
void pixels(const t::Background& s){for(unsigned i=0;i<48;++i){const unsigned x=(i*73)%384,y=(i*139)%400,n=s.draw_image_at(x,y);byte(n);byte(n>>8);}}
int main(int argc,char** argv){const std::string dir=argv[1];
for(unsigned stage=0;stage<7;++stage){const auto name="ST0"+std::to_string(stage);t::Background s(load(dir+"/"+name+".MAP"),load(dir+"/"+name+".STD"));unsigned stopped=0;bool done=false;
for(unsigned f=0;f<32768;++f){std::cout<<"F "<<stage<<' '<<f<<' '<<s.scroll_line()<<' '<<s.display_line()<<' '<<s.speed()<<' '<<s.section_cursor()<<' '<<s.row_in_section()<<' '<<+s.fraction()<<' '<<s.last_delta()<<' '<<s.required_image_count()<<' ';ring(s);std::cout<<' ';pixels(s);std::cout<<'\n';
if(s.stopped() && ++stopped==64){done=true;break;}
s.begin_frame();if(f%137==0)s.set_tile(std::int16_t((f*73)%5888),std::int16_t((f*13)%5632),(f*7)%64);s.update(f%191<143);
}if(!done)throw std::runtime_error("scroll did not stop");s.release_finished_streams();std::cout<<"R "<<stage<<' '<<s.streams_released()<<' ';ring(s);std::cout<<' ';pixels(s);std::cout<<'\n';}
for(const auto name:{"ST00","ST10","ST01","ST02","ST03","ST04","ST05","ST06"}){auto raw=load(dir+"/"+name+".MPN");t::TileImages bank(raw);std::cout<<"P "<<name<<' '<<bank.count()<<' ';for(unsigned i=6;i<54;++i)byte(raw[i]);std::cout<<' ';for(unsigned image=0;image<bank.count();++image)for(unsigned y=0;y<16;++y)for(unsigned x=0;x<16;++x)byte(bank.pixel(image,x,y));std::cout<<'\n';}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--thtk',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    files=[src/'stage_background.cpp',src/'stage_background.hpp',ROOT/'mod/GAME/original/pc98/th04_background.lua',ROOT/'mod/GAME/original/pc98/assets.lua',ROOT/'tools/official-six/check_th04_background.lua',ROOT/'tools/official-six/pc98-raw-4-manifest.json',Path(__file__)]
    with tempfile.TemporaryDirectory(prefix='th04-background-')as raw:
        tmp=Path(raw);assets=tmp/'assets';assets.mkdir();run([a.thtk/'thdat','-C',assets,'-x',4,a.inputs/'th04/東方幻想.郷'])
        cpp=tmp/'oracle.cpp';cpp.write_text(CPP);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-I',str(src),str(cpp),str(files[0]),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe),str(assets)],stdout=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th04_background.lua'],cwd=ROOT,stdout=subprocess.PIPE,text=True)
        trace=hashlib.sha256();frames=0;records=0
        try:
            for x in want.stdout:
                y=got.stdout.readline();xx,yy=x.split(),y.split()
                if xx!=yy:
                    at=next((i for i,(l,r)in enumerate(zip(xx,yy))if l!=r),min(len(xx),len(yy)));raise AssertionError(dict(record=records,field=at,expected=[v[:100]for v in xx[max(0,at-1):at+2]],actual=[v[:100]for v in yy[max(0,at-1):at+2]]))
                trace.update((' '.join(xx)+'\n').encode());records+=1;frames+=xx[0]=='F'
            assert not got.stdout.readline();assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
        hashes={f.name:hashlib.sha256(f.read_bytes()).hexdigest()for f in assets.iterdir()if f.suffix in('.MAP','.MPN','.STD')}
    report=dict(upstream_commit=head,frames=frames,records=records,trace_sha256=trace.hexdigest(),asset_sha256=hashes,scope='CPU七面至滚动结束后64帧，完整25×24图块环、暂缓滚动显示和前后图块重绘视图、定期图块改写、释放流后保留画面；八套MPN全部调色板及全部索引像素字节。非实际原生场景合成。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-background.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04地图/滚动/MPN对照通过',frames,'帧',records,'条记录')
if __name__=='__main__':main()
