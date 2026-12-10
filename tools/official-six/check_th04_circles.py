#!/usr/bin/env python3
"""固定TH04上游圆环分配、16帧状态和GRCG顺序像素对照。"""
import argparse,hashlib,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
#include "circles.hpp"
#include <fstream>
#include <iostream>
namespace c=th04::portable::circle;namespace m=th04::portable::motion;
int main(int argc,char** argv){std::ifstream in(argv[1]);char op;int x,y,r,l,t,right,bottom,color;
 while(in>>op>>x>>y){if(op=='P'){in>>r>>l>>t>>right>>bottom;std::uint32_t h=2166136261u;unsigned count=0;
 for(auto p:c::raster({m::wrap(x),m::wrap(y)},std::uint16_t(r),{m::wrap(l),m::wrap(t),m::wrap(right),m::wrap(bottom)})){
 ++count;for(int n:{int(p.x),int(p.y)})for(unsigned shift:{0u,8u})h=(h^std::uint8_t(unsigned(n)>>shift))*16777619u;}
 std::cout<<count<<' '<<h<<'\n';continue;}
 in>>color;c::Snapshot s;s.color=std::uint8_t(color);for(auto& e:s.entities){int flag,age,px,py,radius,delta;in>>flag>>age>>px>>py>>radius>>delta;
 e={std::uint8_t(flag),std::uint8_t(age),{m::wrap(px),m::wrap(py)},m::wrap(radius),m::wrap(delta)};}
 c::System system(s);if(op=='U')system.update();else system.add({m::wrap(x),m::wrap(y)},op=='G');
 std::cout<<+system.snapshot().color;for(auto& e:system.snapshot().entities)std::cout<<' '<<+e.flag<<' '<<+e.age<<' '<<e.center.x<<' '<<e.center.y<<' '<<e.radius<<' '<<e.delta;
 std::cout<<'\n';}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rng=random.Random(20261210);rows=[]
    for op in 'GSU':
        for i in range(400):
            row=[op,rng.randrange(-32768,32768),rng.randrange(-32768,32768),rng.randrange(256)]
            for j in range(16):row +=[rng.randrange(3)if i%3 else 1,rng.choice((0,15,16,17,255)),rng.randrange(-32768,32768),rng.randrange(-32768,32768),rng.randrange(-32768,32768),rng.randrange(-32768,32768)]
            rows.append(row)
    for i in range(400):rows.append(['P',rng.choice((-32768,-128,0,32,192,320,639,640,32767)),rng.choice((-32768,-128,0,16,200,383,399,400,32767)),rng.choice((-32768,-1,0,1,4,8,16,132,160,511,32767)),rng.choice((0,32)),rng.choice((0,16)),rng.choice((415,639)),rng.choice((383,399))])
    files=[src/'circles.cpp',src/'circles.hpp']
    with tempfile.TemporaryDirectory(prefix='th04-circles-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(MAIN);exe=tmp/'oracle'
        subprocess.run(['c++','-std=c++17','-O2','-I',str(src),str(cpp),str(files[0]),str(src/'motion.cpp'),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        want=subprocess.check_output([str(exe),str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_circles.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==len(rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a==b,dict(case=i,input=rows[i],expected=a,actual=b)
    files +=[ROOT/'mod/GAME/original/pc98/th04_circles.lua',ROOT/'tools/official-six/check_th04_circles.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),state_vectors=1200,raster_vectors=400,scope='CPU圆环完整池与有序像素FNV；包含有符号WORD溢出、负数IDIV、裁剪边界，非原生渲染。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-circles.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04圆环对照通过',len(rows),'组')
if __name__=='__main__':main()
