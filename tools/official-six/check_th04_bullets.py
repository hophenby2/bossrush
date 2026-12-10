#!/usr/bin/env python3
"""TH04子弹池与固定上游C++逐字节/事件对照；不把CPU对照当作原生游戏验收。"""
import argparse,hashlib,itertools,json,random,struct,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
GROUPS=(0,1,26,27,28,29,38,44,45,46,47,48,64,65,255)
def encode_entity(flag=0,age=0,x=3072,y=1024,vx=0,vy=0,group=0,unused=0,speed=42,angle=64,phase=0,movement=2,special=0,final_speed=42,timer=32,delta=30,pattern=0):
    return list(struct.pack('<BB6h10BH',flag,age,x,y,0,0,vx,vy,group,unused,speed,angle,phase,movement,special,final_speed,timer,delta,pattern))
def fixtures():
    rows=[];context=[1,16,3072,5120,0,0,0,250]
    template=[1,0,2048,1024,17,-9,0,31,42,5,6,13,128,71]
    for group,rank,performance in itertools.product(GROUPS,range(5),(0,4,6,10,16,20,24,255)):
        c=context.copy();c[:2]=rank,performance;t=template.copy();t[6]=group;rows.append(['T',*c,*t])
    rng=random.Random(20261210)
    for index in range(1600):
        c=context.copy();c[:2]=rng.randrange(5),rng.choice((4,6,16,24,255));t=template.copy()
        t[0],t[1],t[6],t[7],t[8],t[9],t[10]=rng.randint(1,5),rng.choice((0,75,76,255)),rng.choice(GROUPS),rng.randrange(256),rng.choice((0,1,42,127,255)),rng.choice((0,1,2,5,48,255)),rng.choice((0,1,6,255))
        if index%31==0:t[2:4]=3072,5120
        if index%37==0:t[2:4]=-128,1024
        rows.append(['A',*c,*t,rng.choice((0,0,1,17,18,20)),rng.choice((0,0,0,1)),rng.randrange(256),rng.randrange(256),0,1,rng.choice((0,1,3)),rng.randrange(440),*encode_entity(),rng.randrange(2),rng.randrange(2)])
    for index in range(2400):
        c=context.copy();c[:2]=rng.randrange(5),rng.choice((0,4,16,24,255));c[4:]=rng.randrange(2),rng.choice((0,0,1,255)),rng.randrange(2),rng.choice((0,250,65535))
        state=encode_entity(flag=rng.choice((0,1,1,1,2,3)),age=rng.choice((0,1,255)),x=rng.choice((-32768,-128,0,3072,6144,6272,32767)),y=rng.choice((-128,0,1024,5120,5888,6016)),vx=rng.choice((-32768,-128,0,17,32767)),vy=rng.choice((-128,0,17,32767)),
            speed=rng.choice((0,1,2,31,32,255)),angle=rng.randrange(256),phase=rng.choice((0,1,2,3,4,5,19,20,255)),movement=rng.choice((0,1,1,2,3,4,19,20,255)),special=rng.randrange(128,138),timer=rng.choice((0,1,2,32,255)),delta=rng.randrange(256),pattern=rng.choice((0,65535)))
        rows.append(['U',*c,*template,rng.choice((0,0,1,17,20)),rng.choice((0,0,0,1,15,16,255)),rng.randrange(256),rng.randrange(256),rng.choice((0,998,999)),1,rng.choice((0,1,3)),rng.randrange(440),*state])
    return rows
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repo',required=True,type=Path);args=parser.parse_args()
    upstream=args.repo/'port64';head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('8468c6ff'),head
    source=upstream/'bullet_contracts.cpp';prefix=source.read_text().split('std::uint32_t entity_hash')[0]
    rows=fixtures()
    with tempfile.TemporaryDirectory(prefix='th04-bullets-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(prefix+'}\nint main(int argc,char** argv){vectors(argv[1]);}\n')
        binary=tmp/'oracle';files=[upstream/name for name in('enemy_bullets.cpp','bullet_geometry.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),str(cpp),*map(str,files),'-o',str(binary)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        expected=subprocess.check_output([str(binary),str(vectors)],cwd=ROOT,text=True).splitlines()
        actual=subprocess.check_output(['luajit','tools/official-six/check_th04_bullets.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(actual)==len(expected)==len(rows)
        for index,(want,got)in enumerate(zip(expected,actual)):
            assert want.split()==got.split(),dict(case=index,input=rows[index],expected=want,actual=got)
        pixels=subprocess.check_output(['luajit','-e','local B=dofile("mod/GAME/original/pc98/th04_bullets.lua");for y=0,7 do for x=0,7 do io.write(B.pellet_pixel(x,y)," ")end end'],cwd=ROOT,text=True)
        # 原始函数也纳入同一固定源码构建，避免只对照手写预期。
        pixel_cpp=tmp/'pixels.cpp';pixel_cpp.write_text('#include "enemy_bullets.hpp"\n#include <iostream>\nint main(){for(unsigned y=0;y<8;++y)for(unsigned x=0;x<8;++x)std::cout<<+th04::portable::bullet::pellet_pixel(x,y)<<" ";}\n')
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),str(pixel_cpp),*map(str,files),'-o',str(tmp/'pixels')],check=True)
        assert subprocess.check_output([str(tmp/'pixels')],text=True).split()==pixels.split()
    sources=[source,*files,ROOT/'mod/GAME/original/pc98/th04_bullets.lua',ROOT/'mod/GAME/original/pc98/th04_vm.lua',ROOT/'mod/GAME/original/4/motion_tables.lua',Path(__file__),ROOT/'tools/official-six/check_th04_bullets.lua']
    result=dict(upstream_commit=head,cases=len(rows),tune=sum(row[0]=='T'for row in rows),spawn=1600,update=2400,pool_size=440,entity_bytes=26,pellet_pixels=64,scope='固定上游C++与Lua的完整440槽状态散列、随机游标、得分/擦弹/碰撞/慢速标志及顺序事件；CPU对照，不是原生游戏实测。',sha256={str(p):hashlib.sha256(p.read_bytes()).hexdigest()for p in sources})
    (ROOT/'tools/official-six/verification-th04-bullets.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    print('TH04子弹池对照通过',len(rows),'组、440槽×26字节及64像素小玉')
if __name__=='__main__':main()
