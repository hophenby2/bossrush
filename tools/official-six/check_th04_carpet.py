#!/usr/bin/env python3
"""四面地毯全部上游向量、25×24图块环及双页脏标记核对。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "stage4.hpp"
#include <fstream>
#include <iostream>
namespace c=th04::portable::stage4;
void byte(unsigned n){constexpr char h[]="0123456789abcdef";std::cout<<h[n>>4&15]<<h[n&15];}
int main(int argc,char** argv){for(unsigned level=0;level<3;++level)for(unsigned x=0;x<24;++x)std::cout<<c::carpet_image(level,x)<<' ';std::cout<<'\n';for(unsigned cel=0;cel<8;++cel)for(unsigned x=0;x<24;++x)std::cout<<c::carpet_animation(cel,x)<<' ';std::cout<<'\n';std::ifstream in(argv[1]);int frame,cel,level,active,line,steps;
while(in>>frame>>cel>>level>>active>>line>>steps){c::CarpetState s{std::int16_t(cel),std::uint8_t(level),bool(active)};c::Ring ring{};for(auto& row:ring)for(auto& image:row)in>>image;
for(int tick=0;tick<steps;++tick){auto r=c::update_carpet(s,ring,std::uint16_t(frame+tick),unsigned(line));std::cout<<s.cel<<' '<<+s.level<<' '<<s.active<<' ';for(auto row:ring)for(auto image:row){byte(image);byte(image>>8);}std::cout<<' ';for(auto n:r.dirty)byte(n);std::cout<<' '<<r.invalidate_top<<' '<<r.invalidate_all<<'\n';}}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();src=a.repo/'port64';head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));rows=list(importlib.import_module('verify_carpet').fixtures());trace=hashlib.sha256();count=0
    with tempfile.TemporaryDirectory(prefix='th04-carpet-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(CPP);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-I',str(src),str(cpp),str(src/'stage4.cpp'),'-o',str(exe)],check=True)
        fixture=tmp/'fixtures.txt';fixture.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));want=subprocess.Popen([str(exe),str(fixture)],stdout=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th04_carpet.lua',str(fixture)],stdout=subprocess.PIPE,text=True,cwd=ROOT)
        try:
            for x in want.stdout:
                y=got.stdout.readline();assert x.split()==y.split(),('地毯状态/表/图块/脏标记',count);trace.update((' '.join(x.split())+'\n').encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files=[src/'stage4.cpp',src/'stage4.hpp',src/'verify_carpet.py',ROOT/'mod/GAME/original/pc98/th04_carpet.lua',ROOT/'tools/official-six/check_th04_carpet.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=count-2,trace_sha256=trace.hexdigest(),scope='CPU全部上游向量，含亮度表/不对称动画表、完整25×24图块、50×24双页脏标记、1664帧触发和WORD时钟回绕连续路径；非物理EGC/原生整屏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-carpet.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04地毯对照通过',len(rows),'组',count-2,'帧')
if __name__=='__main__':main()
