#!/usr/bin/env python3
"""六面幽香十字与安全圈：完整共享槽、弹池、火花和绘制对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_yuuka6_entities');rows=list(module.fixtures())
    files=[src/f for f in('yuuka6_entity_contracts.cpp','yuuka6_entities.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-yuuka6-entities-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        oracle=subprocess.Popen([str(exe),'--vectors',str(vectors)],stdout=subprocess.PIPE,text=True)
        lua=subprocess.Popen(['luajit','tools/official-six/check_th04_yuuka6_entities.lua',str(vectors)],cwd=ROOT,stdout=subprocess.PIPE,text=True)
        frames=0;trace=hashlib.sha256()
        try:
            for want in oracle.stdout:
                got=lua.stdout.readline();a,b=want.strip(),got.strip()
                if a!=b:
                    aa,bb=a.split(),b.split();at=next((i for i,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                    raise AssertionError(dict(frame=frames,field=at,expected=[v[:100]for v in aa[max(0,at-1):at+2]],actual=[v[:100]for v in bb[max(0,at-1):at+2]]))
                frames+=1;trace.update((a+'\n').encode())
                if frames%1000==0:print('六面幽香专属池对照',frames,flush=True)
            assert not lua.stdout.readline();assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_yuuka6_entities.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_yuuka6_entities.lua','th04_bullets.lua','th04_effects.lua')],ROOT/'tools/official-six/check_th04_yuuka6_entities.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=frames,trace_sha256=trace.hexdigest(),scope='CPU完整32槽别名、十字/安全圈状态、440弹池/96火花/RNG/事件和有序绘制请求，含连续寿命；独立弹池更新及完整Boss未包含。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-yuuka6-entities.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04六面幽香专属池对照通过',len(rows),'组',frames,'帧')
if __name__=='__main__':main()
