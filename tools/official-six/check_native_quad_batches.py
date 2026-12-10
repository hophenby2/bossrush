#!/usr/bin/env python3
"""实际Metal原始四角的固定像素回归；独立数据目录。"""
import argparse,json,os,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints
from PIL import Image
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path)
    ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--timeout',type=float,default=180)
    ap.add_argument('--render-target',action='store_true');ap.add_argument('--sampler-each',action='store_true');ap.add_argument('--fresh-color',action='store_true')
    ap.add_argument('--view-each',action='store_true',help='每次四角前切换world/ui并交替贴图')
    a=ap.parse_args()
    assert not a.out.exists();signature,hashes=fingerprints(a.app);a.out.mkdir(parents=True);data=a.out/'data';data.mkdir()
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,render_target=a.render_target,sampler_each=a.sampler_each,fresh_color=a.fresh_color,view_each=a.view_each)
    config=a.out/'request.json';config.write_text(json.dumps(request))
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='quad-batches',BOSSRUSH_MAC_CASE_CONFIG=str(config.resolve()))
    with(a.out/'stdout.log').open('w')as log:r=subprocess.run([str((a.app/'Contents/MacOS/BossRushHD').resolve())],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=a.timeout)
    report=json.loads((data/'bossrush/User/quad-batches.json').read_text());assert r.returncode==0 and report['passed']and report['finished'],report.get('error')
    assert report['run_id']==request['run_id']and report['source_fingerprint']==signature
    failures=[]
    for row in report['records']:
        with Image.open(data/'bossrush'/row['path'])as im:
            im=im.convert('RGB');samples=[im.getpixel((int(x),im.height-1-int(y)))for x,y in row['points']]
        bad=[i for i,c in enumerate(samples)if max(abs(x-y)for x,y in zip(c,(231,53,29)))>1]
        row['missing_prefix_rectangles']=bad
        if bad:failures.append(dict(index=row['index'],quads=row['quads'],z=row['z'],bad=bad))
    (a.out/'result.json').write_text(json.dumps(dict(report=report,failures=failures,code_sha256=hashes),ensure_ascii=False,indent=2)+'\n')
    assert not failures,failures
    print('Metal四角固定像素：8组、256个前置矩形通过')
if __name__=='__main__':main()
