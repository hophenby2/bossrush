#!/usr/bin/env python3
"""冻结正式应用，实际无头Metal上传RGBA并逐像素核对GPU读回。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args()
    out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
    data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD';config=out/'request.json';request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config.write_text(json.dumps(request,indent=2)+'\n')
    engine=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(engine,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official-pc98-pixels',BOSSRUSH_MAC_CASE_CONFIG=str(config))
    start=time.monotonic()
    with(out/'stdout.log').open('w')as log:run=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
    path=data/'bossrush/User/official-pc98-pixels.json';report=json.loads(path.read_text())if path.exists()else{}
    (out/'result.json').write_text(json.dumps(dict(exit_code=run.returncode,wall_seconds=time.monotonic()-start,report=report),ensure_ascii=False,indent=2)+'\n')
    assert run.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error')
    assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,engine)
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    assert len(report['records'])==5;total=0
    for row in report['records']:
        expected=(data/'bossrush'/row['expected']).read_bytes();actual=data/'bossrush'/row['actual']
        with Image.open(actual)as im:assert im.size==(row['width'],row['height']);assert im.convert('RGBA').tobytes()==expected,(row['index'],'GPU读回RGBA字节不一致')
        total+=len(expected);row['sha256']=hashlib.sha256(actual.read_bytes()).hexdigest()
    assert report['records'][2]['reused'];receipt=dict(report,run=str(out),source_fingerprint=signature,binary_sha256=engine['binary'],rgba_bytes=total)
    (ROOT/'tools/official-six/verification-pc98-native-pixels.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('PC-98原生RGBA上传及GPU逐字节读回通过',total,'字节')
if __name__=='__main__':main()
