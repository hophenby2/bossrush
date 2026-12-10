#!/usr/bin/env python3
"""TH04擦弹火花、聚集池及图元与固定上游完整C++对照。"""
import argparse,hashlib,json,random,struct,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def fixtures():
    rng=random.Random(20261210);rows=[]
    for op in 'IRCSD':
        for index in range(240):
            e=list(struct.pack('<BB6hH',rng.randrange(3),rng.choice((0,1,40,255)),rng.choice((-32768,-128,0,3072,6144)),rng.choice((-128,0,1024,5888)),0,0,rng.choice((-32768,0,42,32767)),rng.choice((-32768,0,42,32767)),rng.randrange(65536)))
            count=rng.choice((1,2,8,96,256,257,65535)if op=='C'else(0,1,2,8,96,256,65535))
            rows.append([op,rng.randrange(4294967296),rng.choice((0,16,1520)),rng.randrange(3),rng.randrange(96),*e,rng.choice((-1,0,3072,6144,6145)),rng.choice((-1,0,1024,5888,5889)),rng.choice((-32768,-1,0,32,32767)),count])
    for op in 'GOUP':
        for index in range(300):
            template=list(struct.pack('<BB4h8B',1,52,2048,1024,0,0,27,129,42,6,6,0,0,0))
            e=list(struct.pack('<BB6h2h2B',rng.randrange(3),9,rng.choice((-32768,-64,0,2048,6208)),rng.choice((-64,0,1024,5952)),0,0,rng.choice((-32768,0,42,32767)),rng.choice((-32768,0,42,32767)),rng.choice((-32768,-1,0,31,32,1024,32767)),rng.choice((-32768,-1,0,1,8,128,256,257)),rng.randrange(256),rng.randrange(256)))+template+list(struct.pack('<hh',1024,rng.choice((-32768,-1,0,1,32,32767))))
            shape=list(struct.pack('<6h2B',2048,1024,17,-9,rng.choice((-32768,-1,0,31,32,1024,32767)),rng.choice((-1,0,1,8,128,257)),rng.randrange(256),rng.randrange(256)))
            rows.append([op,rng.randrange(3),rng.randrange(16),*e,*shape,*template])
    return rows
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repo',required=True,type=Path);args=parser.parse_args();upstream=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rows=fixtures();files=[upstream/name for name in('effect_contracts.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-effects-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        subprocess.run([str(exe)],check=True)
        path=tmp/'vectors.txt';path.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        expected=subprocess.check_output([str(exe),'--vectors',str(path)],text=True).splitlines()
        actual=subprocess.check_output(['luajit','tools/official-six/check_th04_effects.lua',str(path)],cwd=ROOT,text=True).splitlines()
        assert len(expected)==len(actual)==len(rows)
        for index,(want,got)in enumerate(zip(expected,actual)):
            assert want.split()==got.split(),dict(case=index,input=rows[index],expected=want,actual=got)
        pixels=subprocess.check_output(['luajit','-e','local F=dofile("mod/GAME/original/pc98/th04_effects.lua");for c=0,7 do for y=0,7 do for x=0,7 do io.write(F.spark.pixel(c,x,y)and 1 or 0," ")end end end;for y=0,7 do for x=0,7 do io.write(F.gather.pixel(x,y)and 1 or 0," ")end end'],cwd=ROOT,text=True)
        assert subprocess.check_output([str(exe),'--pixels'],text=True).split()==pixels.split()
    files+=[ROOT/'mod/GAME/original/pc98/th04_effects.lua',ROOT/'mod/GAME/original/pc98/th04_vm.lua',ROOT/'mod/GAME/original/4/motion_tables.lua',ROOT/'tools/official-six/check_th04_effects.lua',Path(__file__)]
    result=dict(upstream_commit=head,cases=len(rows),spark_slots=96,gather_slots=16,pixels=576,scope='CPU完整池字节、随机状态、释放顺序、绘制点与原始图元；非原生游戏实测。',sha256={str(p):hashlib.sha256(p.read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th04-effects.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print('TH04火花/聚集池对照通过',len(rows),'组及576像素')
if __name__=='__main__':main()
