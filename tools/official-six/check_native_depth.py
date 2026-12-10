#!/usr/bin/env python3
"""实际Metal深度状态顺序回归；以近/远重叠图元的固定像素判定。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=ap.parse_args();out=a.out.resolve();assert not out.exists()
    signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD'
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n');saved=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(saved,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='depth-state',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
    with(out/'stdout.log').open('w')as log:result=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
    report_path=data/'bossrush/User/depth-state.json';report=json.loads(report_path.read_text())if report_path.exists()else{}
    receipt=dict(exit_code=result.returncode,wall_seconds=time.monotonic()-start,report=report)
    (out/'result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    assert result.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,saved)
    expected=((231,53,29),(37,91,211),(37,91,211),(37,211,91));assert[row['index']for row in report['records']]==[1,2,3,4];pictures=[]
    for row,color in zip(report['records'],expected):
        path=data/'bossrush'/row['path']
        with Image.open(path)as im:
            assert list(im.size)==[1280,720];im=im.convert('RGB');x,y=map(int,row['point']);y=im.height-1-y
            pixels=[im.getpixel((x+dx,y+dy))for dx in(-3,0,3)for dy in(-3,0,3)]
            assert all(max(abs(a-b)for a,b in zip(pixel,color))<=1 for pixel in pixels),(row['index'],color,pixels)
        pictures.append(dict(index=row['index'],expected_rgb=color,pixels=pixels,path=str(path),sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    receipt.update(scope='实际arm64/Metal固定像素：近物先画且写深度、只读深度、关闭深度，以及在同帧恢复二维状态；不含Android/Windows实测或完整游戏验收。',source_fingerprint=signature,frozen_app_verified=True,screenshots=pictures,run=str(out),native_source_sha256=hashlib.sha256((ROOT/'android/native/compat.cpp').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-native-depth.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('Metal深度状态顺序：4组、36个固定像素通过')
if __name__=='__main__':main()
