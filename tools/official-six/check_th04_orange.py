#!/usr/bin/env python3
"""复用固定上游Orange全套向量，以原C++核对完整状态/池/事件；输出流式比较。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--short-only',action='store_true');args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));fixtures=importlib.import_module('verify_orange');rows=[row for row in fixtures.fixtures()if not args.short_only or row[1]==1]
    files=[src/f for f in('orange_contracts.cpp','orange.cpp','orange_render.cpp','stage_transition.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','circles.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-orange-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        oracle=subprocess.Popen([str(exe),'--vectors',str(vectors)],stdout=subprocess.PIPE,text=True)
        lua=subprocess.Popen(['luajit','tools/official-six/check_th04_orange.lua',str(vectors)],cwd=ROOT,stdout=subprocess.PIPE,text=True)
        frames=0;trace=hashlib.sha256()
        try:
            for want in oracle.stdout:
                got=lua.stdout.readline();a,b=want.strip(),got.strip()
                if a!=b:
                    aa,bb=a.split(),b.split();at=next((i for i,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                    raise AssertionError(dict(frame=frames,field=at,expected=aa[max(0,at-2):at+3],actual=bb[max(0,at-2):at+3]))
                frames+=1;trace.update((a+'\n').encode())
                if frames%1000==0:print('Orange源码帧对照',frames,flush=True)
            assert not lua.stdout.readline();assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_orange.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_orange.lua','th04_boss_common.lua','th04_transition.lua','th04_bullets.lua','th04_effects.lua')],ROOT/'tools/official-six/check_th04_orange.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=frames,trace_sha256=trace.hexdigest(),scope='CPU上游全套2805短向量、四模式×五rank完整128帧、五rank的击破及超时连续5600帧路径；完整Boss/440子弹/16聚集/96火花状态与有序事件。池更新、绘制和实际自机受弹不在本向量内。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six'/('verification-th04-orange-short.json'if args.short_only else'verification-th04-orange.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04 Orange对照通过',len(rows),'组',frames,'帧')
if __name__=='__main__':main()
