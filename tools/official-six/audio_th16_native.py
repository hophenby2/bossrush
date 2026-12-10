#!/usr/bin/env python3
"""无头进程中验证TH16所有原始声音和BGM实际启动/停止。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=ap.parse_args()
    out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True)
    app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD'
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n')
    proof=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(proof,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-audio',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
    with(out/'stdout.log').open('w')as log:r=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
    path=data/'bossrush/User/official16-audio.json';report=json.loads(path.read_text())if path.exists()else{}
    result=dict(exit_code=r.returncode,wall_seconds=time.monotonic()-start,report=report);(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    assert r.returncode==0 and not render_errors(out/'stdout.log'),render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report
    assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,proof)
    assert [x['id']for x in report['sounds']]==list(range(78))and len(report['music'])==18
    assert all(c['playing']and c['time']>=0 for x in report['sounds']for c in x['channels'])and all(x['state']=='playing'for x in report['music'])
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    receipt=dict(run=str(out),scope=report['scope'],source_fingerprint=signature,frozen_app_verified=True,**result)
    (ROOT/'tools/official-six/verification-th16-native-audio.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16原生音频：78个编号、156路PCM、18首BGM实际启动/停止通过')
if __name__=='__main__':main()
