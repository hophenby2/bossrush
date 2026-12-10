#!/usr/bin/env python3
"""无头Metal的四主Bomb与五季节六等级释放检查。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image,ImageChops
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--summarize-only',action='store_true');ap.add_argument('--items',action='store_true');a=ap.parse_args();out=a.out.resolve();app=out/'Boss Rush HD.app';data=out/'data';binary=app/'Contents/MacOS/BossRushHD';config=out/'request.json'
    if a.summarize_only:
        request=json.loads(config.read_text());previous=json.loads((out/'result.json').read_text());exit_code=previous['exit_code'];seconds=previous['wall_seconds']
    else:
        assert not out.exists();assert shutil.disk_usage(out.parent).free>=384*1024**2,'34张截图的Bomb诊断需要384MiB余量'
        signature,hashes=fingerprints(a.app);out.mkdir(parents=True);shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data.mkdir();request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,real_items=a.items);config.write_text(json.dumps(request,indent=2)+'\n');(out/'fingerprints.json').write_text(json.dumps(dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest()),indent=2)+'\n')
        env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-bombs',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
        with(out/'stdout.log').open('w')as log:result=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=360)
        exit_code=result.returncode;seconds=time.monotonic()-start
    report_path=data/'bossrush/User/official16-bombs.json';report=json.loads(report_path.read_text())if report_path.exists()else{};(out/'result.json').write_text(json.dumps(dict(exit_code=exit_code,wall_seconds=seconds,report=report),ensure_ascii=False,indent=2)+'\n')
    assert exit_code==0 and not render_errors(out/'stdout.log'),render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==request['source_fingerprint'];bundled(app,json.loads((out/'fingerprints.json').read_text()));assert[row['index']for row in report['records']]==list(range(34))
    assert [(r['season'],r['level'])for r in report['records'][4:]]==[(s,n)for s in range(5)for n in range(1,7)]
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    pictures=[]
    for row in report['records']:
        assert row['ended_at']<420 and row['damage']>0 and row['cancelled']>0 and row['bomb_submissions']>0 and row['remaining_bullets']==row['remaining_animations']==0 and row['renders']>0
        if request.get('real_items'):assert row['items_created']>=16 and row['items_picked']>=16 and row['remaining_items']==0 and row['item_submissions']>0
        if row['release']:
            assert row['release_text_frames']>0 and row['release_text_submissions']>0
            if request.get('real_items'):assert row['release_text_positive']
            text_path=data/'bossrush'/row['release_text_screenshot'];assert text_path.is_file()
        path=data/'bossrush'/row['screenshot']
        with Image.open(path)as im:
            assert list(im.size)==[1280,720];rgb=im.convert('RGB');left,top,right,bottom=map(int,row['viewport']);field=rgb.crop((left+2,top+2,right-2,bottom-2));difference=ImageChops.difference(field,Image.new('RGB',field.size,(12,16,24)));assert difference.getbbox(),('场内没有Bomb/自机像素',row['index'])
            pixels=sum(max(pixel)>4 for pixel in difference.getdata());assert pixels>=16,('场内像素不足',row['index'],pixels)
        picture=dict(index=row['index'],path=str(path),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),foreground_pixels=pixels)
        if row['release']:picture.update(release_text_path=str(text_path),release_text_sha256=hashlib.sha256(text_path.read_bytes()).hexdigest())
        pictures.append(picture)
    receipt=dict(run=str(out),scope=report['scope'],source_fingerprint=request['source_fingerprint'],frozen_app_verified=True,wall_seconds=seconds,frames=report['frames'],renders=report['renders'],records=report['records'],screenshots=pictures,window=report['window'])
    (ROOT/('tools/official-six/verification-th16-native-items.json'if request.get('real_items')else'tools/official-six/verification-th16-native-bombs.json')).write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16原生Bomb/释放'+('/实际物品'if request.get('real_items')else'')+'：34组、',report['frames'],'帧、',report['renders'],'次绘制通过')
if __name__=='__main__':main()
