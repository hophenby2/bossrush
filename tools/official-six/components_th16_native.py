#!/usr/bin/env python3
"""冻结应用，实际无头运行TH16全部弹型；不计作原始关卡整体验收。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image,ImageStat,ImageChops
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def texture_fingerprints(app):
    manifest=json.loads((ROOT/'tools/official-six/th16-textures-manifest.json').read_text());hashes={}
    for archive,info in manifest['archives'].items():
        for row in info['textures']:
            relative=f'Resources/Original/16/{archive}_{row["index"]}.png';source=ROOT/relative;packed=app/'Contents/Resources/game'/relative
            assert hashlib.sha256(source.read_bytes()).hexdigest()==row['png_sha256'],('TH16源纹理身份变化',relative)
            with Image.open(packed)as im:
                assert list(im.size)==row['size'],('TH16包内纹理尺寸不同',relative)
                assert hashlib.sha256(im.convert('RGBA').tobytes()).hexdigest()==row['rgba_sha256'],('TH16包内纹理像素不同',relative)
            hashes[relative]=hashlib.sha256(packed.read_bytes()).hexdigest()
    return hashes
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',type=Path,required=True)
    ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--timeout',type=float,default=300);ap.add_argument('--capture',action='store_true')
    ap.add_argument('--component',choices=('bullets','lasers','infinite','curve','players','shots','states'),default='bullets')
    ap.add_argument('--summarize-only',action='store_true',help='重新核对已冻结运行与截图，不重跑客户端');a=ap.parse_args()
    out=a.out.resolve();app=out/'Boss Rush HD.app';binary=app/'Contents/MacOS/BossRushHD';data=out/'data';config=out/'request.json'
    if a.summarize_only:
        request=json.loads(config.read_text());signature=request['source_fingerprint'];saved=json.loads((out/'result.json').read_text());exit_code=saved['exit_code'];wall_seconds=saved['wall_seconds']
    else:
        assert not out.exists();signature,hashes=fingerprints(a.app);textures=texture_fingerprints(a.app);out.mkdir(parents=True);shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
        (out/'textures.json').write_text(json.dumps(textures,indent=2)+'\n')
        data.mkdir();request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,capture=a.capture,steps_per_draw=4,component=a.component)
        config.write_text(json.dumps(request,indent=2)+'\n');(out/'fingerprints.json').write_text(json.dumps(dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest()),indent=2)+'\n')
        env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-components',BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
        with(out/'stdout.log').open('w')as log:
            result=subprocess.run([str(binary),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=a.timeout)
        exit_code=result.returncode;wall_seconds=time.monotonic()-start
    path=data/'bossrush/User/official16-components.json';report=json.loads(path.read_text())if path.exists()else{}
    (out/'result.json').write_text(json.dumps(dict(exit_code=exit_code,wall_seconds=wall_seconds,report=report),ensure_ascii=False,indent=2)+'\n')
    assert exit_code==0,exit_code;assert report.get('run_id')==request['run_id']and report.get('source_fingerprint')==signature
    assert not render_errors(out/'stdout.log'),render_errors(out/'stdout.log')
    bundled(app,json.loads((out/'fingerprints.json').read_text()))
    textures=json.loads((out/'textures.json').read_text())
    for relative,digest in textures.items():assert hashlib.sha256((app/'Contents/Resources/game'/relative).read_bytes()).hexdigest()==digest,('冻结纹理发生变化',relative)
    assert report.get('diagnostic')is True and report.get('passed')and report.get('finished'),report.get('error')
    count=20 if request.get('component')in('players','shots','states')else 16 if request.get('component')=='curve'else 44
    assert [r['kind']for r in report['records']]==list(range(count));assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    if request.get('component')=='curve':
        assert [(r['bullet_kind'],r['color'])for r in report['records']]==[(i//8,i%8)for i in range(16)]
        assert all(r.get('cancelled_segments',0)>0 and r['max_bullets']>3 for r in report['records'])
    if request.get('component')in('players','shots','states'):assert [(r['character'],r['season'])for r in report['records']]==[(i//5,i%5)for i in range(20)]
    if request.get('component')in('shots','states'):assert all(r['shots_created']>0 and r['hits']>0 and r['damage']>0 for r in report['records'])
    if request.get('component')=='states':assert all(r['misses']>0 and r['items']==7*r['misses'] and r['primitive_submissions']>0 and(r['kind']%2!=0 or r['bombs_used']==2)for r in report['records'])
    assert all(r['draws']>0 and r['sprite_submissions']>0 and r['emitted']>0 and r['remaining']==0 and r['remaining_animations']==0 for r in report['records'])
    pictures=[]
    if request['capture']:
        for r in report['records']:
            p=data/'bossrush'/r['screenshot']
            with Image.open(p)as im:
                rgb=im.convert('RGB');assert max(ImageStat.Stat(rgb).stddev)>1
                left,top,right,bottom=r['viewport'];box=(int(left)+2,int(top)+2,int(right)-2,int(bottom)-2)
                field=rgb.crop(box);difference=ImageChops.difference(field,Image.new('RGB',field.size,(12,16,24)));assert difference.getbbox(),('场内没有弹幕像素',r['kind'],box)
                pictures.append(dict(kind=r['kind'],path=str(p),sha256=hashlib.sha256(p.read_bytes()).hexdigest(),size=list(im.size),field_box=list(box),foreground_box=list(difference.getbbox())))
            if request.get('component')=='curve':
                cut=data/'bossrush'/r['cut_screenshot']
                with Image.open(cut)as im:
                    field=im.convert('RGB').crop(box);difference=ImageChops.difference(field,Image.new('RGB',field.size,(12,16,24)));assert difference.getbbox(),('曲线切分后场内没有像素',r['kind'])
                pictures[-1]['cut_screenshot']=dict(path=str(cut),sha256=hashlib.sha256(cut.read_bytes()).hexdigest(),foreground_box=list(difference.getbbox()))
            if request.get('component')=='states':
                assert len(r['state_images'])==2
                pictures[-1]['state_images']=[]
                for snapshot in r['state_images']:
                    path=data/'bossrush'/snapshot['path']
                    with Image.open(path)as im:im.load();assert list(im.size)==pictures[-1]['size']
                    pictures[-1]['state_images'].append(dict(path=str(path),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),frame=snapshot['frame'],state=snapshot['state']))
        assert len(pictures)==count
    receipt=dict(scope=report['scope'],run=str(out),source_fingerprint=signature,frozen_app_verified=True,texture_count=len(textures),texture_fingerprint=hashlib.sha256(json.dumps(textures,sort_keys=True).encode()).hexdigest(),binary_sha256=hashlib.sha256(binary.read_bytes()).hexdigest(),wall_seconds=wall_seconds,records=report['records'],screenshots=pictures,frames=report['frames'],renders=report['renders'],window=report['window'])
    target={'lasers':'verification-th16-native-lasers.json','infinite':'verification-th16-native-infinite.json','curve':'verification-th16-native-curve.json','players':'verification-th16-native-players.json','shots':'verification-th16-native-shots.json','states':'verification-th16-native-states.json'}.get(request.get('component'),'verification-th16-native-components.json')
    (ROOT/'tools/official-six'/target).write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 无头原生组件联调通过'+str(count)+'项：'+request.get('component','bullets')+'；非整关卡验收')
if __name__=='__main__':main()
