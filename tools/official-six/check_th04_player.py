#!/usr/bin/env python3
"""TH04移动、8帧死亡Bomb边界、72帧复活和227帧Bomb状态的固定上游对照。"""
import argparse,hashlib,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
int main(int argc,char** argv){std::ifstream input(argv[1]);Fixture f;char op;while(input>>op){
 if(op=='N'){unsigned keys,shift;input>>keys>>shift;f.keys=keys;f.shift=shift;op='U';}
 else if(op=='T')op='R';else f=parse(input);std::cout<<execute(op,f)<<'\n';}}
'''
def fixtures():
    rng=random.Random(20261210);rows=[]
    def state():
        return [rng.choice((0,1,2,64,192,255)),rng.randrange(2),rng.choice((0,1,3,4,31,32,33,39,40)),rng.choice((0,1,32,72)),rng.randrange(65536),rng.randrange(256),rng.randrange(256),rng.randrange(256),rng.randrange(2),
            rng.randrange(2),rng.choice((0,31,32,47,48,175,176,177,225,226,255)),rng.randrange(2),rng.randrange(256),rng.randrange(2),rng.randrange(2),rng.randrange(3),rng.randrange(16),rng.choice((0,100,150,65535)),rng.randrange(2),
            *[rng.randrange(256)for _ in range(6)],3072,5120,17,-9,
            rng.choice((0,1,3,16,64,128,255)),rng.randrange(2),rng.randrange(8),1280,rng.choice((0,1,2,3,8)),rng.randrange(4),rng.choice((0,4,11,16,21,22,255)),rng.choice((0,11,16)),rng.randrange(4),rng.randrange(400),
            rng.choice((-32768,0,128,3072,6016,32767)),rng.choice((-32768,0,128,5120,5632,32767)),3072,5120,rng.choice((-64,0,64)),rng.choice((-64,0,64)),rng.choice((0,1,5,13,0x100,0xffff)),rng.choice((0,1,6,12,18,255)),rng.choice((0,32,33,64,65535)),rng.choice((0,1,2,4,8,5,6,9,10,13,15,0x100,0x200,0x400,0x800,0x10,0x20,0x31)),rng.randrange(2),rng.randrange(2)]
    for op in 'UMBR':
        for index in range(600):
            values=state()
            if op=='M'and values[2]==0:values[2]=1
            rows.append([op,*values])
    # 真实连续状态路径：一次命中、丢失、复活；独立的同帧死亡Bomb及完整Bomb收尾。
    baseline=[0,1,0,0,0,0,0,0,0,0,0,0,0,0,1,0,13,100,0,0,0,0,0,0,0,3072,5120,3072,5120,
        128,0,7,1280,3,2,16,11,2,0,3072,5120,3072,5120,0,0,0,0,64,0,0,1]
    assert len(baseline)==51,len(baseline)
    rows.append(['U',*baseline]);rows.extend([['N',0,0]for _ in range(80)])
    baseline[48]=0x10;rows.append(['U',*baseline]);rows.extend([['T']for _ in range(227)])
    # 冲突方向及独立斜方向键的方向锁存。
    baseline[0:4]=64,0,0,0;baseline[48]=0;rows.append(['U',*baseline])
    for keys in(4,12,12,8,9,13,13,9,0,0x100,0x500,0x100,0,0x800,10,15,8,0):rows.append(['N',keys,0])
    return rows
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repo',type=Path,required=True);args=parser.parse_args();upstream=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    source=upstream/'player_lifecycle_contracts.cpp';prefix=source.read_text().split('int main(')[0];rows=fixtures()
    files=[upstream/name for name in('player_lifecycle.cpp','player_motion.cpp','player_shots.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-player-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(prefix+MAIN);exe=tmp/'oracle'
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),str(cpp),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        expected=subprocess.check_output([str(exe),str(vectors)],text=True).splitlines()
        actual=subprocess.check_output(['luajit','tools/official-six/check_th04_player.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(expected)==len(actual)==len(rows)
        for index,(want,got)in enumerate(zip(expected,actual)):
            assert want==got,dict(case=index,input=rows[index],expected=want,actual=got)
    files+=[source,*[ROOT/p for p in('mod/GAME/original/pc98/th04_player.lua','mod/GAME/original/pc98/th04_shots.lua','mod/GAME/original/pc98/th04_vm.lua','mod/GAME/original/4/motion_tables.lua','tools/official-six/check_th04_player.lua')],Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU完整移动/生命/资源状态和顺序事件；含连续死亡/复活、死亡Bomb与完整227帧Bomb；角色Bomb回调及显示为明确边界，非原生游戏实测。',sha256={str(p):hashlib.sha256(p.read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th04-player.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04移动/生命对照通过',len(rows),'组状态与事件')
if __name__=='__main__':main()
