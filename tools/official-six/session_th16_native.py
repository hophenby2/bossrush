#!/usr/bin/env python3
"""TH16完整管理器会话的无头Metal联调，明确保留诊断边界。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',required=True,type=Path);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');p.add_argument('--chapters',default='1,2,3,4,5,6,7');p.add_argument('--frames',type=int,default=3600);p.add_argument('--full',action='store_true');p.add_argument('--no-shot',action='store_true');p.add_argument('--season',type=int,default=0);p.add_argument('--character',type=int,default=0);a=p.parse_args()
    out=a.out.resolve();assert not out.exists();chapters=list(map(int,a.chapters.split(',')));assert all(1<=c<=7 for c in chapters)and len(chapters)==len(set(chapters));assert 0<=a.character<4 and 0<=a.season<5
    signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD'
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,chapters=chapters,frames=a.frames,full=a.full,no_shot=a.no_shot,season=a.season,character=a.character,steps_per_draw=4,max_frames=120000)
    config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n');proof=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(proof,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official16-session',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
    with(out/'stdout.log').open('w')as log:r=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=1800)
    path=data/'bossrush/User/official16-session.json';report=json.loads(path.read_text())if path.exists()else{}
    result=dict(exit_code=r.returncode,wall_seconds=time.monotonic()-start,report=report);(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    assert r.returncode==0 and not render_errors(out/'stdout.log'),render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error',report)
    assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,proof);assert [x['chapter']for x in report['records']]==chapters
    pictures=[]
    for row in report['records']:
        assert row['frames']>0 and row['renders']>0 and row['submissions']>0 and row['remaining_animations']==row['remaining_items']==0
        if a.full:assert row['completed']and row['spells']and row['transitions'],row
        else:assert row['frames']>=a.frames
        for shot in row['screenshots']:
            path=data/'bossrush'/shot['path']
            with Image.open(path)as im:assert list(im.size)==[1280,720]
            pictures.append(dict(chapter=row['chapter'],**shot,sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    receipt=dict(run=str(out),scope=report['scope'],source_fingerprint=signature,frozen_app_verified=True,request=request,screenshots=pictures,**result)
    (out/'verification.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    if a.full and chapters==list(range(1,8)):
        (ROOT/'tools/official-six/verification-th16-native-session.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16原生会话：',len(chapters),'关，',report['frames'],'帧，',report['renders'],'次绘制通过；诊断边界见报告')
if __name__=='__main__':main()
