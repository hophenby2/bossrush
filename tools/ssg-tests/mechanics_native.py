#!/usr/bin/env python3
"""使用实际关卡、实际弹幕验证Bomb库存和受弹，不生成模拟弹。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/official-six'))
from native import fingerprints,render_errors
from runtime_th12_batch import clone

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True)
 p.add_argument('--machine',choices=('wide','project:reimu_player'),required=True);a=p.parse_args()
 out=a.out.resolve();out.mkdir(parents=True,exist_ok=False);app=out/'SSG.app'
 shutil.copytree(ROOT/'macos/dist/Boss Rush HD.app',app,copy_function=clone)
 signature,hashes=fingerprints(app);core=app/'Contents/Frameworks/libbossrush_ssg.dylib';core_hash=hashlib.sha256(core.read_bytes()).hexdigest()
 (out/'frozen.json').write_text(json.dumps(dict(fingerprint=signature,core_sha256=core_hash,source_hashes=hashes)))
 q=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,machine=a.machine);config=out/'request.json';config.write_text(json.dumps(q))
 data=out/'data';data.mkdir();start=time.monotonic()
 env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='ssg-mechanics',BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_CASE_CONFIG=str(config))
 with(out/'stdout.log').open('w')as log:
  proc=subprocess.run([str(app/'Contents/MacOS/BossRushHD'),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
 r=json.loads((data/'bossrush/User/ssg-mechanics.json').read_text())
 receipt=dict(request=q,report=r,exit_code=proc.returncode,wall_seconds=time.monotonic()-start,errors=render_errors(out/'stdout.log'))
 (out/'verification.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
 assert proc.returncode==0 and r['passed']and r['finished']and not r['errors']and not receipt['errors'],r.get('errors')
 assert r['run_id']==q['run_id']and r['source_fingerprint']==signature
 assert r['window']==dict(visible=False,focused=False,activation_policy=2)and r['remaining']==0
 assert r['bomb']and r['hit']and r['ticks']>0 and r['renders']>0
 assert hashlib.sha256(core.read_bytes()).hexdigest()==core_hash
 print('实际Bomb与受弹通过',a.machine,r['bomb'],r['hit'])

if __name__=='__main__':main()
