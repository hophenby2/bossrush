#!/usr/bin/env python3
"""真实Mac Metal无头练习验收；冻结资源、核心库和程序，记录完整性与清场。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
import uuid

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/official-six'))
from native import fingerprints,render_errors
from runtime_th12_batch import clone

def main():
    p=argparse.ArgumentParser()
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app')
    p.add_argument('--cases',type=int,nargs='+')
    p.add_argument('--machines',nargs='+')
    p.add_argument('--timeout',type=int,default=1200)
    p.add_argument('--steps',type=int,default=32)
    p.add_argument('--capture',action='store_true')
    a=p.parse_args();out=a.out.resolve();out.mkdir(parents=True,exist_ok=False)
    app=out/'SSG.app';shutil.copytree(a.app,app,copy_function=clone)
    data=out/'data';data.mkdir()
    signature,hashes=fingerprints(app)
    core=app/'Contents/Frameworks/libbossrush_ssg.dylib'
    core_hash=hashlib.sha256(core.read_bytes()).hexdigest()
    binary_hash=hashlib.sha256((app/'Contents/MacOS/BossRushHD').read_bytes()).hexdigest()
    (out/'frozen.json').write_text(json.dumps({'fingerprint':signature,'binary_sha256':binary_hash,'core_sha256':core_hash,'source_hashes':hashes},ensure_ascii=False))
    request={'run_id':uuid.uuid4().hex,'source_fingerprint':signature,'seed':1,'steps_per_draw':a.steps,'capture':a.capture}
    if a.cases:request['cases']=a.cases
    if a.machines:request['machines']=a.machines
    config=out/'request.json';config.write_text(json.dumps(request))
    result=data/'bossrush/User/ssg-result.json'
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='ssg',BOSSRUSH_MAC_CASE_CONFIG=str(config),BOSSRUSH_MAC_DIAGNOSTIC_SIZE='960x720')
    start=time.monotonic();last=None
    with(out/'stdout.log').open('w')as log:
        proc=subprocess.Popen([str(app/'Contents/MacOS/BossRushHD'),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT)
        while proc.poll()is None and time.monotonic()-start<a.timeout:
            if result.exists():
                try:
                    r=json.loads(result.read_text());progress=(len(r['records']),(r.get('current')or{}).get('key'))
                    if progress!=last:print('秋霜玉练习',progress,flush=True);last=progress
                except(ValueError,OSError):pass
            time.sleep(.25)
        if proc.poll()is None:proc.terminate();proc.wait(timeout=10)
    report=json.loads(result.read_text())if result.exists()else{}
    receipt={'request':request,'report':report,'exit_code':proc.returncode,'wall_seconds':time.monotonic()-start,'core_sha256':core_hash,'source_hashes':hashes,'errors':render_errors(out/'stdout.log')}
    (out/'verification.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    assert proc.returncode==0 and report.get('passed')and report.get('finished')and not receipt['errors'],report.get('errors')or receipt['errors']or(out/'stdout.log')
    assert report['run_id']==request['run_id']and report['source_fingerprint']==signature
    assert {r['key']for r in report['records']}==set(report['expected'])and len(report['records'])==len(report['expected'])
    assert all(r['ticks']>0 and r['source_renders']>0 and r['remaining']==0 for r in report['records'])
    assert hashlib.sha256(core.read_bytes()).hexdigest()==core_hash
    print('真实无头练习完成',len(report['records']),flush=True)

if __name__=='__main__':main()
