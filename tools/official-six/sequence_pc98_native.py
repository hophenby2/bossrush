#!/usr/bin/env python3
"""冻结当前应用，实际无头运行PC-98正式连续顺序/单章及释放检查。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');p.add_argument('--key',choices=('th02_lunatic','th02_extra','th04_lunatic','th04_extra','th05_lunatic','th05_extra'),required=True);p.add_argument('--machine',required=True);p.add_argument('--chapter');p.add_argument('--timeout',type=float,default=1800);a=p.parse_args()
    out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);binary=app/'Contents/MacOS/BossRushHD';data=out/'data';data.mkdir()
    request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,key=a.key,machine=a.machine,capture=True,steps_per_draw=8)
    if a.chapter:request['chapter']=a.chapter
    config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n');frozen=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(frozen,indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_TEST='official-pc98-sequence',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
    with(out/'stdout.log').open('w')as log:process=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=a.timeout)
    path=data/'bossrush/User/official-pc98-sequence.json';report=json.loads(path.read_text())if path.exists()else{}
    result=dict(exit_code=process.returncode,wall_seconds=time.monotonic()-start,report=report);(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    assert process.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished')and not report.get('errors'),report.get('errors');assert report['source_fingerprint']==signature and report['run_id']==request['run_id'];bundled(app,frozen)
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    chapters=report['chapters'];assert chapters and all(c['ticks']>0 and c['draws']>0 and(c['held']or c['stopped'])for c in chapters)
    if not a.chapter and a.key.endswith('lunatic'):
        assert len(chapters)==(5 if a.key.startswith('th02')else 6);assert len({c['root_name']for c in chapters})==1;assert all(c['held']for c in chapters[:-1])and chapters[-1]['stopped']
    print('PC-98实际正式顺序入口通过',a.key,a.machine,len(chapters),'章',report['frames'],'宿主帧')
if __name__=='__main__':main()
