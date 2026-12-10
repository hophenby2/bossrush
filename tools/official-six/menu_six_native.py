#!/usr/bin/env python3
"""核对六作高级选项布局、预览和真实注册后生成的Boss名单。"""
import argparse,hashlib,json,os,shutil,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints,render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args();out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);app=out/'Boss Rush HD.app';shutil.copytree(a.app,app,copy_function=clone,symlinks=True);data=out/'data';data.mkdir();binary=app/'Contents/MacOS/BossRushHD';exporter=out/'export_boss_name_catalog.lua';shutil.copy2(ROOT/'tools/export_boss_name_catalog.lua',exporter);q=dict(run_id=uuid.uuid4().hex,source_fingerprint=signature,exporter=str(exporter));config=out/'request.json';config.write_text(json.dumps(q,indent=2)+'\n');frozen=dict(code=hashes,binary=hashlib.sha256(binary.read_bytes()).hexdigest());(out/'fingerprints.json').write_text(json.dumps(frozen,indent=2)+'\n');env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST='official-six-menu',BOSSRUSH_MAC_CASE_CONFIG=str(config));start=time.monotonic()
 with(out/'stdout.log').open('w')as log:r=subprocess.run([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=180)
 path=data/'bossrush/User/official-six-menu.json';report=json.loads(path.read_text())if path.exists()else{};(out/'result.json').write_text(json.dumps(dict(exit_code=r.returncode,wall_seconds=time.monotonic()-start,report=report),ensure_ascii=False,indent=2)+'\n');assert r.returncode==0 and not render_errors(out/'stdout.log');assert report.get('passed')and report.get('finished'),report.get('error');assert report['run_id']==q['run_id']and report['source_fingerprint']==signature;bundled(app,frozen);assert[len(report['records']),report['records'][0]['stages']]==[9,17]
 from PIL import Image
 shots=[]
 for row in report['records']:
  path=data/'bossrush'/row['path']
  with Image.open(path)as image:image.load();shots.append(dict(path=row['path'],sha256=hashlib.sha256(path.read_bytes()).hexdigest(),size=list(image.size)))
 receipt=dict(report,run=str(out),screenshots=shots,binary_sha256=frozen['binary'],exporter_sha256=hashlib.sha256(exporter.read_bytes()).hexdigest());(ROOT/'tools/official-six/verification-six-menu.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('六作筛选/预览和机体菜单实际绘制完成，九张截图已核验，已导出Boss名单',report['names'])
if __name__=='__main__':main()
