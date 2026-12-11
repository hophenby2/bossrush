#!/usr/bin/env python3
"""冻结正式Mac应用，从秋霜玉顺序/关卡入口实际射击通关。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/official-six'))
from native import fingerprints,render_errors
from runtime_th12_batch import clone

def main():
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('--out',type=Path,required=True)
 p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app')
 p.add_argument('--key',choices=['ssg_'+x for x in ('easy','normal','hard','lunatic','extra')],required=True)
 p.add_argument('--machine',default='wide')
 p.add_argument('--chapter')
 p.add_argument('--capture',action='store_true')
 p.add_argument('--timeout',type=int,default=1200)
 a=p.parse_args();out=a.out.resolve();out.mkdir(parents=True,exist_ok=False)
 app=out/'SSG.app';shutil.copytree(a.app,app,copy_function=clone)
 signature,hashes=fingerprints(app);core=app/'Contents/Frameworks/libbossrush_ssg.dylib';core_hash=hashlib.sha256(core.read_bytes()).hexdigest()
 (out/'frozen.json').write_text(json.dumps(dict(fingerprint=signature,core_sha256=core_hash,source_hashes=hashes)))
 q=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,key=a.key,machine=a.machine,steps_per_draw=32,capture=a.capture)
 if a.chapter:q['chapter']=a.chapter
 config=out/'request.json';config.write_text(json.dumps(q));data=out/'data';data.mkdir()
 env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='ssg-sequence',BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_CASE_CONFIG=str(config))
 result=data/'bossrush/User/ssg-sequence.json';start=time.monotonic();last=None
 with(out/'stdout.log').open('w')as log:
  proc=subprocess.Popen([str(app/'Contents/MacOS/BossRushHD'),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT)
  while proc.poll()is None and time.monotonic()-start<a.timeout:
   if result.exists():
    try:
     r=json.loads(result.read_text());state=(len(r['chapters']),r.get('current'))
     if state!=last:print(a.key,a.machine,state,flush=True);last=state
    except(ValueError,OSError):pass
   time.sleep(.25)
  if proc.poll()is None:proc.terminate();proc.wait(timeout=10)
 r=json.loads(result.read_text())if result.exists()else{}
 receipt=dict(request=q,report=r,exit_code=proc.returncode,wall_seconds=time.monotonic()-start,core_sha256=core_hash,errors=render_errors(out/'stdout.log'))
 (out/'verification.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
 assert proc.returncode==0 and r.get('passed')and r.get('finished')and not receipt['errors'],r.get('errors')or receipt['errors']
 assert r['run_id']==q['run_id']and r['source_fingerprint']==signature
 assert len(r['chapters'])==(1 if a.chapter or a.key=='ssg_extra'else 6)
 assert hashlib.sha256(core.read_bytes()).hexdigest()==core_hash
 print('实际顺序入口通过',a.key,a.machine,len(r['chapters']),flush=True)

if __name__=='__main__':main()
