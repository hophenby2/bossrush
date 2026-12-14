#!/usr/bin/env python3
"""冻结应用，实际无头播放三作PMD并保存设备队列前的完整PCM与控制轨迹。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid,wave
from pathlib import Path
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args();out=a.out.resolve();assert not out.exists()
 signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD'
 request=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,seconds=8);config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n');frozen=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(frozen,indent=2)+'\n')
 env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360',BOSSRUSH_MAC_TEST='official-pc98-audio',BOSSRUSH_PC98_AUDIO_REALTIME='1',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
 with(out/'stdout.log').open('w')as log:r=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=120)
 path=data/'bossrush/User/official-pc98-audio.json';report=json.loads(path.read_text())if path.exists()else{};(out/'result.json').write_text(json.dumps(dict(exit_code=r.returncode,report=report,wall_seconds=time.monotonic()-start),ensure_ascii=False,indent=2)+'\n')
 assert r.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==request['run_id']and report['source_fingerprint']==signature;bundled(app,frozen)
 assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2;assert[r['game']for r in report['records']]==[2,4,5]
 for row in report['records']:
  pcm=data/'bossrush'/row['pcm_path'];raw=pcm.read_bytes();assert len(raw)==row['bytes']and len(raw)//4==row['stats']['samples'];assert row['stats']['queued']>1000 and row['stats']['playing']==1
  advances=[op for op in row['trace']if op['kind']=='advance']
  assert sum(op['samples']for op in advances)==row['stats']['samples']
  assert sum(op['samples']for op in advances if op['enqueue'])==row['stats']['queued']+row['stats']['pending']
  h=1469598103934665603
  for i in range(0,len(raw),2):h=((h^int.from_bytes(raw[i:i+2],'little'))*1099511628211)&((1<<64)-1)
  assert f'{h:016x}'==row['stats']['pcm_hash'];row['pcm_sha256']=hashlib.sha256(raw).hexdigest()
  with wave.open(str(pcm.with_suffix('.wav')),'wb')as w:w.setnchannels(2);w.setsampwidth(2);w.setframerate(48000);w.writeframes(raw)
  assert row['pause_before']['ticks']==row['pause_after']['ticks']and row['pause_after']['samples']-row['pause_before']['samples']>48000
  for load in row['loads']:
   file=data/'bossrush'/load['path'];assert file.stat().st_size==load['size'];load['sha256']=hashlib.sha256(file.read_bytes()).hexdigest()
 receipt=dict(report,run=str(out),binary_sha256=frozen['binary']);(ROOT/'tools/official-six/verification-pc98-native-audio.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('三作实际PMD音频通过',[(row['game'],row['stats']['samples'],row['effects_started'])for row in report['records']])
if __name__=='__main__':main()
