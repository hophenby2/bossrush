#!/usr/bin/env python3
"""冻结当前应用与源码后，从正式练习入口逐项运行指定作品；仍不替代六作验收。"""
import argparse,hashlib,json,shutil,subprocess,sys
from pathlib import Path
from native import ROOT,fingerprints
from runtime_th12_batch import clone
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',required=True,type=Path)
    p.add_argument('--game',type=int,choices=(11,12,16,2,4,5),default=12)
    p.add_argument('--case',type=int);p.add_argument('--machine');p.add_argument('--modes',default='timeout,defeat')
    p.add_argument('--strict-manifest',action='store_true',help='单作全量分区仍核对完整原作阶段来源')
    p.add_argument('--case-timeout',type=float,default=600)
    p.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');a=p.parse_args()
    out=a.out.resolve();assert not out.exists();signature,hashes=fingerprints(a.app);out.mkdir(parents=True)
    source=out/'source';app=out/'Boss Rush HD.app'
    from native_assets import manifest_paths
    for name in [*hashes,'android/asset_policy.py','tools/official-six/native.py','tools/official-six/native_assets.py','tools/official-six/diagnostic_png.py',*manifest_paths(ROOT)]:
        target=source/name;target.parent.mkdir(parents=True,exist_ok=True);clone(ROOT/name,target)
    shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
    info=dict(diagnostic=True,source_fingerprint=signature,code_sha256=hashes,
        binary_sha256=hashlib.sha256((app/'Contents/MacOS/BossRushHD').read_bytes()).hexdigest(),
        scope=f'固定源码/应用，TH{a.game}正式练习入口，机体{a.machine or "默认原作"}，请求流程{a.modes}，卡号{a.case or "全部"}；独立数据、实际无头绘制与返回标题清场，不替代顺序/随机或六作完整验收。')
    (out/'snapshot.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n')
    command=[sys.executable,str(source/'tools/official-six/native.py'),'--app',str(app),'--probe-game',str(a.game),
        '--capture','--out',str(out/'run'),'--case-timeout',str(a.case_timeout),'--probe-modes',a.modes]
    if a.case is not None:command+=['--case',str(a.case)]
    if a.machine:command+=['--machine',a.machine]
    if a.strict_manifest:command+=['--strict-manifest']
    result=subprocess.run(command,cwd=source);raise SystemExit(result.returncode)
if __name__=='__main__':main()
