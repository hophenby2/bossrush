#!/usr/bin/env python3
"""十种TH16混合的实际Metal固定像素，覆盖两种源alpha。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def expected(mode,alpha):
    source=(40/255,220/255,100/255);dest=(130/255,70/255,190/255);a=alpha/255;da=96/255
    result=[]
    for s,d in zip(source,dest):
        value=(s*a+d*(1-a),s*a+d,d-s*a,s,s*(1-d)+d*(1-s),s*d,s*(1-s)+d*(1-a),s*da+d*(1-da),min(s,d),max(s,d))[mode]
        result.append(round(max(0,min(1,value))*255))
    return result
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--summarize-only',action='store_true');a=ap.parse_args();out=a.out.resolve();app=out/'Boss Rush HD.app';data=out/'data';binary=app/'Contents/MacOS/BossRushHD';config=out/'request.json'
    if a.summarize_only:
        request=json.loads(config.read_text());signature=request['source_fingerprint'];saved=json.loads((out/'fingerprints.json').read_text());receipt=json.loads((out/'result.json').read_text())
    else:
        assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data.mkdir()
        request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config.write_text(json.dumps(request,indent=2)+'\n');saved=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(saved,indent=2)+'\n')
        env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='blend-state',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
        with(out/'stdout.log').open('w')as log:result=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
        path=data/'bossrush/User/blend-state.json';report=json.loads(path.read_text())if path.exists()else{};receipt=dict(exit_code=result.returncode,wall_seconds=time.monotonic()-start,report=report);(out/'result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    report=receipt['report'];assert receipt['exit_code']==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,saved)
    assert[(r['mode'],r['alpha'])for r in report['records']]==[(m,a)for a in(48,192)for m in range(10)];picture=data/'bossrush'/report['path'];records=[]
    with Image.open(picture)as im:
        assert list(im.size)==[1280,720];im=im.convert('RGB')
        for row in report['records']:
            x,y=map(int,row['point']);pixels=[im.getpixel((x+dx,y+dy))for dx in(-3,0,3)for dy in(-3,0,3)];want=expected(row['mode'],row['alpha'])
            assert all(max(abs(a-b)for a,b in zip(p,want))<=1 for p in pixels),(row,want,pixels)
            records.append(dict(row,expected_rgb=want,pixels=pixels))
    receipt.update(run=str(out),source_fingerprint=signature,frozen_app_verified=True,scope='实际arm64/Metal，TH16十种混合运算、两种源alpha、180个固定RGB像素；包含目标alpha因子及MIN/MAX独立于因子，不含D3D实跑、Android/Windows或完整游戏。',pixels=records,screenshot=dict(path=str(picture),sha256=hashlib.sha256(picture.read_bytes()).hexdigest()))
    (ROOT/'tools/official-six/verification-native-blend.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('Metal混合运算：20组、180个固定像素通过')
if __name__=='__main__':main()
