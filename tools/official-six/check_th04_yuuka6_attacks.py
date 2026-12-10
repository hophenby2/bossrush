#!/usr/bin/env python3
"""六面幽香五聚集与十二攻击的固定上游全套原始池向量对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_yuuka6_attacks');rows=list(module.fixtures())
    files=[src/f for f in('yuuka6_attack_contracts.cpp','yuuka6.cpp','yuuka6_attacks.cpp','yuuka6_entities.cpp','thick_lasers.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-yuuka6-attacks-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        oracle=subprocess.Popen([str(exe),'--vectors',str(vectors)],stdout=subprocess.PIPE,text=True)
        lua=subprocess.Popen(['luajit','tools/official-six/check_th04_yuuka6_attacks.lua',str(vectors)],cwd=ROOT,stdout=subprocess.PIPE,text=True)
        frames=0;trace=hashlib.sha256()
        try:
            for want in oracle.stdout:
                got=lua.stdout.readline();a,b=want.strip(),got.strip()
                if a!=b:
                    aa,bb=a.split(),b.split();at=next((i for i,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                    raise AssertionError(dict(frame=frames,field=at,expected=[v[:100]for v in aa[max(0,at-1):at+2]],actual=[v[:100]for v in bb[max(0,at-1):at+2]]))
                frames+=1;trace.update((a+'\n').encode())
                if frames%1000==0:print('六面幽香攻击对照',frames,flush=True)
            assert not lua.stdout.readline();assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_yuuka6_attacks.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_yuuka6.lua','th04_yuuka6_attacks.lua','th04_yuuka6_entities.lua','th04_lasers.lua','th04_bullets.lua','th04_effects.lua')],ROOT/'tools/official-six/check_th04_yuuka6_attacks.lua',ROOT/'tools/official-six/check_th04_yuuka6_wire.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=frames,trace_sha256=trace.hexdigest(),scope='CPU五聚集及十二攻击、完整Boss35字节/追加数据/440子弹/16聚集/双激光/32专属槽、RNG与顺序事件。独立池更新和完整Boss会话不在本批内。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-yuuka6-attacks.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04六面幽香攻击对照通过',len(rows),'组',frames,'帧')
if __name__=='__main__':main()
