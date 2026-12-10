#!/usr/bin/env python3
"""TH04各难度结算、初始残机/续关倍率、全通与原SJIS绘制请求对照。"""
import argparse,hashlib,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rng=random.Random(20261210);rows=[]
    for mode in 'CA':
        for rank in range(5):
            for n in range(200):
                rows.append([mode,rng.choice((0,1,5,6,255)),rng.choice((0,5,255)),rank,rng.choice((0,3,4,5,6,255)),rng.randrange(5),rng.choice((0,1,127,128,255)),rng.choice((0,1,255)),rng.choice((0,1,3,99,255)),rng.choice((0,1,5,255)),rng.choice((0,1,10,255)),rng.randrange(2),rng.choice((0,1280,65535)),rng.choice((0,250,13107,13108,65535)),rng.choice((0,4294967295)),rng.choice((0,2,255)),rng.randrange(256),rng.randrange(256),rng.randrange(256),rng.randrange(256)])
    files=[src/'stage_bonus.cpp',src/'bonus_contracts.cpp',src/'bonus_text.hpp']
    with tempfile.TemporaryDirectory(prefix='th04-bonus-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2',*map(str,files[:2]),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_bonus.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==len(rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a==b,dict(case=i,input=rows[i],expected=a,actual=b)
    files +=[ROOT/f for f in('mod/GAME/original/pc98/th04_bonus.lua','mod/GAME/original/4/bonus_text.lua','tools/official-six/export_th04_ui.py','tools/official-six/check_th04_bonus.lua')]+[Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU结算全资源/倍率与顺序SJIS/外字/音效/HUD请求，含四普通难度及Extra、超时和全通。非原生显示。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-bonus.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04结算对照通过',len(rows),'组')
if __name__=='__main__':main()
