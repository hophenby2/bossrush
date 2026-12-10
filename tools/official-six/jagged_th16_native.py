#!/usr/bin/env python3
"""真实Metal蓝/灰折线、三倍率、跟踪槽回收和截图诊断。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image,ImageChops
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--summarize-only',action='store_true');a=ap.parse_args();out=a.out.resolve();app=out/'Boss Rush HD.app';data=out/'data';binary=app/'Contents/MacOS/BossRushHD';config=out/'request.json'
    if a.summarize_only:
        request=json.loads(config.read_text());previous=json.loads((out/'result.json').read_text());exit_code=previous['exit_code'];seconds=previous['wall_seconds']
    else:
        assert not out.exists();assert shutil.disk_usage(out.parent).free>=256*1024**2,'六张截图的短诊断需要256MiB余量'
        signature,hashes=fingerprints(a.app);out.mkdir(parents=True);shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data.mkdir();request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config.write_text(json.dumps(request,indent=2)+'\n');(out/'fingerprints.json').write_text(json.dumps(dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest()),indent=2)+'\n')
        env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-jagged',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
        with(out/'stdout.log').open('w')as log:result=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=240)
        exit_code=result.returncode;seconds=time.monotonic()-start
    report_path=data/'bossrush/User/official16-jagged.json';report=json.loads(report_path.read_text())if report_path.exists()else{};(out/'result.json').write_text(json.dumps(dict(exit_code=exit_code,wall_seconds=seconds,report=report),ensure_ascii=False,indent=2)+'\n')
    assert exit_code==0 and not render_errors(out/'stdout.log'),render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==request['source_fingerprint'];bundled(app,json.loads((out/'fingerprints.json').read_text()));assert[row['index']for row in report['records']]==list(range(6));assert[(row['kind'],row['scale'])for row in report['records']]==[(k,s)for k in(2,3)for s in(.5,1,1.5)]
    pictures=[]
    for row in report['records']:
        assert row['frames']==160 and row['line_submissions']>0 and row['remaining']==0 and row['renders']>0
        path=data/'bossrush'/row['screenshot']
        with Image.open(path)as im:
            assert list(im.size)==[1280,720];rgb=im.convert('RGB');left,top,right,bottom=map(int,row['viewport']);field=rgb.crop((left+2,top+2,right-2,bottom-2));difference=ImageChops.difference(field,Image.new('RGB',field.size,(12,16,24)));assert difference.getbbox(),('场内未画出折线',row['index'])
            pixels=sum(max(pixel)>4 for pixel in difference.getdata());assert pixels>=8,('折线像素不足',row['index'],pixels)
        pictures.append(dict(index=row['index'],path=str(path),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),foreground_pixels=pixels))
    receipt=dict(run=str(out),scope=report['scope'],source_fingerprint=request['source_fingerprint'],frozen_app_verified=True,wall_seconds=seconds,frames=report['frames'],renders=report['renders'],records=report['records'],screenshots=pictures,window=report['window'],native_source_sha256=hashlib.sha256((ROOT/'android/native/compat.cpp').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-native-jagged.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16原生LINE_STRIP折线：6组、',report['frames'],'帧、',report['renders'],'次绘制通过；非Bomb或整游戏验收')
if __name__=='__main__':main()
