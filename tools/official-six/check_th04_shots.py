#!/usr/bin/env python3
"""TH04四机体、十火力等级、68槽及同帧重复命中缓存的固定上游C++对照。"""
import argparse,hashlib,itertools,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def fixtures():
    rng=random.Random(20261210);rows=[]
    def case(op,character,shot_type,level,density):
        entities=[]
        for index in range(68):
            flag=0 if density==0 else 1 if density==1 else index%2 if density==2 else int(index!=67)if density==3 else int(index!=0)if density==4 else int(index<62)
            if op!='F':flag=rng.choice((0,1,1,2,17,18,255))
            entities.extend([flag,rng.choice((0,1,255)),rng.choice((-32768,-128,0,3072,6272,32767)),rng.choice((-128,0,1024,5120,6016)),17,-9,rng.choice((-32768,-192,0,192,32767)),rng.choice((-32768,-192,0,192,32767)),rng.choice((0,34,40,65535)),rng.randrange(256),rng.randrange(256)])
        context=[rng.randrange(2),rng.randrange(2),rng.randrange(2),rng.randrange(4)]
        state=[rng.choice((0,1,6,12,18,255)),rng.choice((0,1,2,255)),rng.choice((0,1,254,255)),rng.choice((0,32,33,40,48,56,192,65535)),rng.randrange(5),rng.choice((0,4,7,8,255)),2048,5120,-32768,17,17,-9,2048,5120,rng.choice((0,4294967295))]
        cache_count=0 if op=='F'else rng.choice((0,1,2,34,68));cache=[]
        for index in range(cache_count):cache.extend([rng.choice((0,2048,3072,-32768)),rng.choice((1024,5120,32767)),rng.randrange(68)])
        return[op,character,shot_type,level,rng.randrange(2),3072,1024,3072,5120,2048,5120,rng.choice((0,2048,3072,-32768)),rng.choice((1024,5120,32767)),rng.choice((-32768,-1,0,256,32767)),rng.choice((-32768,-1,0,192,32767)),*context,*state,*entities,cache_count,*cache]
    for character,shot_type,level,density in itertools.product(range(2),range(2),range(10),range(6)):
        for repeat in range(4):rows.append(case('F',character,shot_type,level,density))
    for op in 'UHDT':
        for index in range(320):rows.append(case(op,rng.randrange(2),rng.randrange(2),rng.randrange(10),rng.randrange(6)))
    return rows
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repo',type=Path,required=True);args=parser.parse_args();upstream=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rows=fixtures();files=[upstream/name for name in('shot_contracts.cpp','player_shots.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-shots-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        subprocess.run([str(exe)],check=True);vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        expected=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines()
        actual=subprocess.check_output(['luajit','tools/official-six/check_th04_shots.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(expected)==len(actual)==len(rows)
        for index,(want,got)in enumerate(zip(expected,actual)):
            if want.split()!=got.split():
                a,b=want.split(),got.split();first=next((j for j,(x,y)in enumerate(zip(a,b))if x!=y),None)
                raise AssertionError(dict(case=index,op=rows[index][0],character=rows[index][1],shot_type=rows[index][2],level=rows[index][3],field=first,expected=a[first]if first is not None else len(a),actual=b[first]if first is not None else len(b)))
    files+=[ROOT/p for p in('mod/GAME/original/pc98/th04_shots.lua','mod/GAME/original/pc98/th04_vm.lua','mod/GAME/original/4/motion_tables.lua','tools/official-six/check_th04_shots.lua')];files.append(Path(__file__))
    report=dict(upstream_commit=head,cases=len(rows),routes=4,power_levels=10,shot_slots=68,scope='CPU全槽、命中缓存/重复命中、激光、循环和共享随机游标；不是原生游戏实测。',sha256={str(p):hashlib.sha256(p.read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th04-shots.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04自机弹对照通过',len(rows),'组，4路线×10等级、68槽与命中缓存')
if __name__=='__main__':main()
