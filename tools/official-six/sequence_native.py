#!/usr/bin/env python3
"""冻结当前应用，在真实无头引擎中从正式顺序入口射击通关。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app')
    p.add_argument('--source-root',type=Path,help='已有冻结源码快照；仍逐文件和逐纹理核对冻结应用')
    p.add_argument('--key',choices=('th11_lunatic','th11_extra','th12_lunatic','th12_extra','th16_lunatic','th16_extra'),required=True)
    p.add_argument('--machine',default='pl00a')
    p.add_argument('--chapter',help='仅从正式关卡练习入口运行指定章节；项目机体使用project:前缀')
    p.add_argument('--capture',action='store_true')
    p.add_argument('--timeout',type=float,default=1800)
    a=p.parse_args();out=a.out.resolve()
    assert not out.exists(),'使用新的输出目录'
    signature,hashes=fingerprints(a.app,a.source_root);out.mkdir(parents=True)
    app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
    binary=app/'Contents/MacOS/BossRushHD'
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,key=a.key,machine=a.machine,
                 capture=a.capture,steps_per_draw=8,max_frames=600000)
    if a.chapter:request['chapter']=a.chapter
    config=out/'request.json';config.write_text(json.dumps(request,ensure_ascii=False,indent=2)+'\n')
    (out/'fingerprints.json').write_text(json.dumps(dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest()),indent=2)+'\n')
    data=out/'data';data.mkdir()
    env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='official-six-sequence',
             BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_CASE_CONFIG=str(config))
    start=time.monotonic();last=None;error=None;result=data/'bossrush/User/official-six-sequence.json'
    with (out/'stdout.log').open('w')as log:
        process=subprocess.Popen([str(binary),'-ApplePersistenceIgnoreState','YES'],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT)
        while process.poll()is None and time.monotonic()-start<a.timeout:
            if result.exists():
                try:
                    r=json.loads(result.read_text());state=(len(r['chapters']),r.get('current',{}).get('chapter'))
                    if state!=last:print('完成章节',state[0],'当前',state[1],flush=True);last=state
                except (ValueError,OSError):pass
            time.sleep(.25)
        if process.poll()is None:
            process.terminate()
            try:process.wait(timeout=10)
            except subprocess.TimeoutExpired:process.kill();process.wait()
            error='顺序流程超过墙钟时间上限'
    failures=render_errors(out/'stdout.log')
    if failures:error=error or '原生引擎或Metal着色器报错：'+'\n'.join(failures)
    report=json.loads(result.read_text())if result.exists()else{}
    (out/'result.json').write_text(json.dumps(dict(exit_code=process.returncode,wall_seconds=time.monotonic()-start,error=error,report=report),ensure_ascii=False,indent=2)+'\n')
    assert not error,error
    assert process.returncode==0,process.returncode
    assert report.get('run_id')==request['run_id']and report.get('source_fingerprint')==signature,'结果来源不同'
    assert report.get('passed')and report.get('finished')and not report.get('errors'),report.get('errors')
    window=report['window'];assert window['visible']is False and window['focused']is False and window['activation_policy']==2
    assert report['chapters']and all(c['stopped']and c['ticks']>0 and c['draws']>0 for c in report['chapters'])
    print('真实顺序入口通过：',len(report['chapters']),'章；仅本次作品/机体/路线范围',flush=True)

if __name__=='__main__':main()
