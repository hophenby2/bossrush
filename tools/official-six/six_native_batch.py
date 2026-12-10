#!/usr/bin/env python3
"""冻结完整六作当前源码和应用，再执行不缩减作品/条目/流程的正式无头验收。"""
import argparse,hashlib,json,shutil,subprocess,sys
from pathlib import Path
from native import ROOT,fingerprints
from native_assets import manifest_paths
from runtime_th12_batch import clone
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',required=True,type=Path);p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args();out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True);source=out/'source';app=out/'Boss Rush HD.app'
 for name in [*hashes,'android/asset_policy.py','tools/official-six/native.py','tools/official-six/native_assets.py','tools/official-six/diagnostic_png.py',*manifest_paths(ROOT)]:
  target=source/name;target.parent.mkdir(parents=True,exist_ok=True);clone(ROOT/name,target)
 shutil.copytree(a.app,app,copy_function=clone,symlinks=True);info=dict(source_fingerprint=signature,code_sha256=hashes,binary_sha256=hashlib.sha256((app/'Contents/MacOS/BossRushHD').read_bytes()).hexdigest(),scope='不筛选作品、卡号、模式。六作全部正式练习，默认原作机体，每项超时和真实击破，原无超时攻击另观察后击破。完整冻结源码/资源/原生程序，真实无头Metal、逐项截图、结束与返回标题清场。');(out/'snapshot.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n');result=subprocess.run([sys.executable,str(source/'tools/official-six/native.py'),'--app',str(app),'--capture','--out',str(out/'run'),'--case-timeout','1200'],cwd=source);raise SystemExit(result.returncode)
if __name__=='__main__':main()
