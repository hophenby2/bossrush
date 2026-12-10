#!/usr/bin/env python3
"""六面幽香八动画、两条飞行路径、镜像瞬移与水平波动全向量对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_yuuka6_motion');rows=list(module.fixtures())
    files=[src/f for f in('yuuka6_contracts.cpp','yuuka6.cpp','motion.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-yuuka6-motion-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_yuuka6_motion.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==sum(r[1]for r in rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a==b,dict(frame=i,expected=a,actual=b)
    files +=[src/'verify_yuuka6_motion.py',ROOT/'mod/GAME/original/pc98/th04_yuuka6.lua',ROOT/'tools/official-six/check_th04_yuuka6_motion.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=len(want),scope='CPU八动画和四移动辅助完整35字节与返回值；含有符号时钟、BYTE溢出、完整两条飞行路径和镜像瞬移。不是完整Boss会话。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-yuuka6-motion.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04六面幽香移动对照通过',len(rows),'组',len(want),'帧')
if __name__=='__main__':main()
