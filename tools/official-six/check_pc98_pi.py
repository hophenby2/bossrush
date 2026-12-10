#!/usr/bin/env python3
"""TH02全部原Pi文件逐字节核对固定上游便携解码器。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
#include "pi_image.hpp"
#include <iostream>
#include <fstream>
uint32_t hash(const PiImage&im){uint32_t h=2166136261u;for(auto n:im.palette)h=(h^n)*16777619u;for(auto n:im.pixels)h=(h^n)*16777619u;return h;}
int main(int argc,char**argv){for(int i=1;i<argc;++i){std::ifstream f(argv[i],std::ios::binary);Bytes raw((std::istreambuf_iterator<char>(f)),{});auto im=decode_pi(raw);std::string path=argv[i];std::cout<<path.substr(path.find_last_of('/')+1)<<' '<<im.width<<' '<<im.height<<' '<<hash(im)<<'\n';}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('8468c6ff')
    source=a.repo/'port64/pi_image.cpp';header=a.repo/'port64/pi_image.hpp'
    with tempfile.TemporaryDirectory(prefix='pc98-pi-oracle-')as folder:
        tmp=Path(folder);cpp=tmp/'oracle.cpp';cpp.write_text(MAIN);subprocess.run(['luajit','tools/official-six/check_pc98_pi.lua','--export',str(tmp)],cwd=ROOT,check=True)
        exe=tmp/'oracle';subprocess.run(['c++','-O2','-std=c++17','-I',str(a.repo/'port64'),str(cpp),str(source),'-o',str(exe)],check=True)
        assets=sorted(tmp.glob('*.PI'));want=subprocess.check_output([str(exe),*map(str,assets)]);got=subprocess.check_output(['luajit','tools/official-six/check_pc98_pi.lua'],cwd=ROOT)
        x,y=want.decode().splitlines(),got.decode().splitlines();assert len(x)==len(y)==len(assets)>0
        for i,(u,v)in enumerate(zip(x,y)):
            if u.split()!=v.split():raise ValueError(dict(image=i,expected=u,actual=v))
        asset_sha={f.name:hashlib.sha256(f.read_bytes()).hexdigest()for f in assets};pixels=sum(int(q.split()[1])*int(q.split()[2])for q in x)
    files=[source,header,Path(__file__),ROOT/'tools/official-six/check_pc98_pi.lua',ROOT/'mod/GAME/original/pc98/pi.lua']
    report=dict(passed=True,upstream_commit=head,images=len(x),pixels=pixels,asset_sha256=asset_sha,trace_sha256=hashlib.sha256(want).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际包内TH02所有Pi图像，对照固定上游port64/pi_image.cpp的尺寸、48字节调色板及全部压缩像素字节。包括上下/斜向/交替复制、MTF颜色上下文与字面段；不代表实际VRAM显示、音频或原生完整MAIN。')
    (ROOT/'tools/official-six/verification-pc98-pi.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02全部Pi解码通过',len(x),'张，',pixels,'像素')
if __name__=='__main__':main()
