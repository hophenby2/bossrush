#!/usr/bin/env python3
"""原作十进制计分及加残条件：直接运行固定上游score_contracts.cpp。"""
import argparse,hashlib,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rng=random.Random(20261210);rows=[]
    for op in 'UEH':
        for n in range(500):
            values=[rng.choice((0,1,31,32,6111,65535,65536,200000,4294967295)),rng.randrange(4294967296),rng.randrange(2),rng.randrange(256),rng.randrange(7),rng.choice((0,1,99,100,255)),rng.randrange(256),rng.randrange(256),rng.randrange(256),rng.randrange(256),rng.randrange(256),rng.randrange(2)]
            values +=[rng.randrange(256)for _ in range(32)];rows.append([op,*values])
    baseline=[200000,0,0,0,0,3,0,16,11,24,0,0]+[7]+[0]*31;rows.append(['U',*baseline]);rows +=[['R',0]for _ in range(1000)]
    files=[src/'score.cpp',src/'score_contracts.cpp']
    with tempfile.TemporaryDirectory(prefix='th04-score-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2',*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        want=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_score.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==len(rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a==b,dict(case=i,input=rows[i],expected=a,actual=b)
    files +=[ROOT/'mod/GAME/original/pc98/th04_score.lua',ROOT/'tools/official-six/check_th04_score.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU计分全字段、字节AAA、原作逐位加残及有序HUD/音效事件；含1000帧连续分数清算。非原生游戏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-score.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04计分对照通过',len(rows),'组')
if __name__=='__main__':main()
