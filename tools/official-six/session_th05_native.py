#!/usr/bin/env python3
"""实际无头Metal的TH05四条连续MAIN/对话/显示流程，保留冻结应用和逐帧提交证据。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from PIL import Image
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args()
    out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
    data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD';request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature);config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n')
    frozen=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(frozen,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official05-session',BOSSRUSH_MAC_CASE_CONFIG=str(config))
    start=time.monotonic()
    with(out/'stdout.log').open('w')as log:run=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=1200)
    path=data/'bossrush/User/official05-session.json';report=json.loads(path.read_text())if path.exists()else{}
    result=dict(exit_code=run.returncode,wall_seconds=time.monotonic()-start,report=report);(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    assert run.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,frozen)
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    assert[(r['character'],r['rank'])for r in report['records']]==[(c,r)for r in(1,4)for c in range(4)]
    total_bytes=0;pictures=[]
    for row in report['records']:
        assert row['completed']and row['result']==('end_extra'if row['rank']==4 else'end_game')and row['game_frames']>10000 and row['renders']>10 and row['audio_requests']>0
        bosses={phase['boss']for phase in row['phases']if phase['active']}
        assert 'exalice' in bosses if row['rank']==4 else {'sara','louise','alice','mai_yuki','yumeko','shinki'}<=bosses,bosses
        assert row['bombs'],'TH05没有实际原作雷窗口'
        assert any(phase['dialog']for phase in row['phases'])
        for phase in row['phases']:
            image=data/'bossrush'/phase['screenshot'];expected=(data/'bossrush'/phase['expected']).read_bytes()
            with Image.open(image)as im:assert im.size==(640,400);assert im.convert('RGBA').tobytes()==expected,(row['index'],phase['key'],'GPU画面与提交字节不一致')
            total_bytes+=len(expected);pictures.append(dict(route=row['index'],key=phase['key'],path=str(image),sha256=hashlib.sha256(image.read_bytes()).hexdigest()))
    receipt=dict(report,run=str(out),binary_sha256=frozen['binary'],rgba_bytes=total_bytes,screenshots=pictures,wall_seconds=result['wall_seconds'])
    (ROOT/'tools/official-six/verification-th05-native-session.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH05实际无头连续MAIN通过8条',report['game_frames'],'逻辑帧',report['renders'],'次绘制',len(pictures),'张GPU读回')
if __name__=='__main__':main()
