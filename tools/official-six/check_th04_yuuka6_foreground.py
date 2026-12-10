#!/usr/bin/env python3
"""六面幽香前景、红闪、爆炸、激光与十字/安全圈有序绘制对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_yuuka6_render');rows=list(module.fixtures())
    files=[src/f for f in('yuuka6_render_contracts.cpp','yuuka6_foreground.cpp','yuuka6_pixels.cpp','yuuka5_render.cpp','grcg_raster.cpp','yuuka6_entities.cpp','thick_lasers.cpp','orange_render.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','sprite_sheet.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-yuuka6-foreground-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(args.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_yuuka6_foreground.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==sum(r[0]for r in rows)
        for i,(a,b)in enumerate(zip(want,got)):
            if a.strip()!=b.strip():
                aa,bb=a.split(),b.split();at=next((j for j,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                raise AssertionError(dict(frame=i,field=at,expected=[v[:100]for v in aa[max(0,at-1):at+2]],actual=[v[:100]for v in bb[max(0,at-1):at+2]]))
    files +=[src/'verify_yuuka6_render.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_yuuka6_foreground.lua','th04_yuuka6_entities.lua','th04_lasers.lua','th04_boss_common.lua')],ROOT/'tools/official-six/check_th04_yuuka6_foreground.lua',ROOT/'tools/official-six/check_th04_yuuka6_wire.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=len(want),scope='CPU前景可见损伤/红闪周期、大小爆炸/双激光/十字与安全圈及顺序绘制请求，含缓存重绘边界；非原生索引图形合成。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-yuuka6-foreground.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04六面幽香前景对照通过',len(rows),'组',len(want),'帧')
if __name__=='__main__':main()
