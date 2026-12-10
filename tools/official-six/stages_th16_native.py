#!/usr/bin/env python3
"""冻结应用，实际无头绘制TH16七面STD；不是完整游戏验收。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image,ImageStat
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
from th16_black_surface import verify as verify_black_surface
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',type=Path,required=True);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--timeout',type=float,default=600);ap.add_argument('--capture',action='store_true');ap.add_argument('--summarize-only',action='store_true');a=ap.parse_args()
    out=a.out.resolve();app=out/'Boss Rush HD.app';data=out/'data';binary=app/'Contents/MacOS/BossRushHD';config=out/'request.json'
    if a.summarize_only:
        request=json.loads(config.read_text());previous=json.loads((out/'result.json').read_text());exit_code=previous['exit_code'];seconds=previous['wall_seconds']
    else:
        assert not out.exists();assert shutil.disk_usage(out.parent).free>=384*1024**2,'剩余空间不足384MiB'
        signature,hashes=fingerprints(a.app);out.mkdir(parents=True);shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data.mkdir()
        request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,capture=a.capture,steps_per_draw=4);config.write_text(json.dumps(request,indent=2)+'\n');(out/'fingerprints.json').write_text(json.dumps(dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest()),indent=2)+'\n')
        env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-stages',BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
        with(out/'stdout.log').open('w')as log:result=subprocess.run([str(binary),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=a.timeout)
        exit_code=result.returncode;seconds=time.monotonic()-start
    path=data/'bossrush/User/official16-stages.json';report=json.loads(path.read_text())if path.exists()else{}
    (out/'result.json').write_text(json.dumps(dict(exit_code=exit_code,wall_seconds=seconds,report=report),ensure_ascii=False,indent=2)+'\n')
    assert exit_code==0;assert report.get('run_id')==request['run_id']and report.get('source_fingerprint')==request['source_fingerprint'];assert not render_errors(out/'stdout.log'),render_errors(out/'stdout.log')
    bundled(app,json.loads((out/'fingerprints.json').read_text()));assert report.get('diagnostic')and report.get('passed')and report.get('finished'),report.get('error')
    assert[record['chapter']for record in report['records']]==list(range(1,8));assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    pictures=[]
    for record in report['records']:
        assert record['frames']==3604 and record['quads']>0 and record['renders']>0 and record['sprite_submissions']>0 and record['remaining_animations']==0
        if request['capture']:
            assert len(record['screenshots'])==4
            for shot,frame in zip(record['screenshots'],(48,600,1800,3600)):
                assert frame<=shot['frame']<=frame+3;path=data/'bossrush'/shot['path']
                with Image.open(path)as im:
                    assert list(im.size)==[1280,720];im.load();left,top,right,bottom=shot['viewport'];rgb=im.convert('RGB');field=rgb.crop((int(left)+2,int(top)+2,int(right)-2,int(bottom)-2))
                    black_reference=verify_black_surface(app,record['chapter'],shot,rgb)if max(ImageStat.Stat(field).stddev)<=1 else None
                pictures.append(dict(chapter=record['chapter'],frame=shot['frame'],path=str(path),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),black_surface_reference=black_reference))
    receipt=dict(scope=report['scope'],run=str(out),source_fingerprint=request['source_fingerprint'],frozen_app_verified=True,wall_seconds=seconds,frames=report['frames'],renders=report['renders'],records=report['records'],screenshots=pictures,window=report['window'])
    (ROOT/'tools/official-six/verification-th16-native-stages.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16七面STD原生无头场景诊断通过：',report['frames'],'帧、',report['renders'],'次实际绘制；非整游戏验收')
if __name__=='__main__':main()
