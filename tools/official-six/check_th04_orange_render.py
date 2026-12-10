#!/usr/bin/env python3
"""对照固定上游Orange前景、大小爆炸状态和有序绘制命令。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_orange_render');rows=list(module.renders())
    files=[src/f for f in('orange_contracts.cpp','orange.cpp','orange_render.cpp','stage_transition.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','circles.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-orange-render-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--render-vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_orange_render.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==len(rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a.strip()==b.strip(),dict(case=i,input=rows[i],expected=a,actual=b)
    files +=[src/'verify_orange_render.py',ROOT/'mod/GAME/original/pc98/th04_orange.lua',ROOT/'mod/GAME/original/pc98/th04_boss_common.lua',ROOT/'tools/official-six/check_th04_orange_render.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU全部上游前景/爆炸状态与有序绘制请求；未包含原生贴图合成。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-orange-render.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04 Orange绘制请求对照通过',len(rows),'组')
if __name__=='__main__':main()
