#!/usr/bin/env python3
"""TH04全部WORD亮度及原始通道/模拟DAC输出对照。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "pc98_palette.hpp"
#include <iostream>
namespace p=th04::portable::pc98_palette;
int main(){for(unsigned word=0;word<65536;++word)for(unsigned raw:{0u,1u,15u,16u,17u,47u,128u,240u,255u}){int tone=p::clamped_tone(word);auto component=p::component(std::uint8_t(raw),tone);std::cout<<tone<<' '<<+component<<' '<<+p::analog_rgb8(component)<<'\n';}for(int value=-1;value<=201;++value)for(unsigned seed=0;seed<16;++seed){p::Palette raw{};for(unsigned i=0;i<48;++i)raw[i]=std::uint8_t(i*73+seed*17);auto colors=p::argb(raw,value);for(auto c:colors)std::cout<<((c>>16)&255)<<' '<<((c>>8)&255)<<' '<<(c&255)<<' '<<(c>>24)<<' ';std::cout<<'\n';}}
'''
LUA=r'''
local P=dofile('mod/GAME/original/pc98/th04_palette.lua')
for word=0,65535 do for _,raw in ipairs({0,1,15,16,17,47,128,240,255})do local tone=P.tone(word);local c=P.component(raw,tone);print(tone..' '..c..' '..P.rgb8(c))end end
for value=-1,201 do for seed=0,15 do local raw={};for i=0,47 do raw[i]=(i*73+seed*17)%256 end;local colors=P.rgba(raw,value);local out={};for i=0,15 do for _,n in ipairs(colors[i])do out[#out+1]=n end end;print(table.concat(out,' '))end end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93';trace=hashlib.sha256();count=0
    with tempfile.TemporaryDirectory(prefix='th04-palette-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(CPP);lua=tmp/'candidate.lua';lua.write_text(LUA);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-I',str(src),str(cpp),'-o',str(exe)],check=True)
        want=subprocess.Popen([str(exe)],stdout=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit',str(lua)],stdout=subprocess.PIPE,text=True,cwd=ROOT)
        try:
            for x in want.stdout:
                y=got.stdout.readline();assert x.split()==y.split(),(count,x,y);trace.update((' '.join(x.split())+'\n').encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files=[src/'pc98_palette.hpp',ROOT/'mod/GAME/original/pc98/th04_palette.lua',Path(__file__)]
    report=dict(upstream_commit=head,records=count,trace_sha256=trace.hexdigest(),scope='CPU全部65536种WORD亮度及九种边界通道字节，另203种亮度×16组完整48通道RGBA；对应原上游DOSBox-X模拟DAC换算，非物理PC-98或Metal整屏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-palette.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04调色板对照通过',count,'条记录')
if __name__=='__main__':main()
