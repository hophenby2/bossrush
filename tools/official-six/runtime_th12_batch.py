#!/usr/bin/env python3
"""固定应用/源码快照的TH12逐项真实引擎联调；不替代正式入口及六作验收。"""
import argparse,ctypes,hashlib,json,os,shutil,subprocess,sys,time
from pathlib import Path
from native import ROOT,fingerprints

def clone(source,target):
    target=Path(target);source=Path(source)
    fn=ctypes.CDLL(None,use_errno=True).clonefile;fn.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_int];fn.restype=ctypes.c_int
    if fn(os.fsencode(source),os.fsencode(target),0)==0:return str(target)
    return shutil.copy2(source,target)

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',type=Path,required=True)
    ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app')
    ap.add_argument('--modes',default='timeout,defeat');ap.add_argument('--case',type=int,action='append')
    ap.add_argument('--case-timeout',type=float,default=300);ap.add_argument('--capture',action='store_true');a=ap.parse_args()
    out=a.out.resolve();assert not out.exists(),'整批必须使用新目录';modes=a.modes.split(',');assert modes and set(modes)<={'timeout','defeat'}and len(set(modes))==len(modes)
    signature,hashes=fingerprints(a.app);out.mkdir(parents=True);source=out/'source';app=out/'Boss Rush HD.app'
    from native_assets import manifest_paths
    for path in [*hashes,'android/asset_policy.py','tools/official-six/native.py','tools/official-six/native_assets.py','tools/official-six/diagnostic_png.py','tools/official-six/runtime_native.py',*manifest_paths(ROOT)]:
        target=source/path;target.parent.mkdir(parents=True,exist_ok=True);clone(ROOT/path,target)
    shutil.copytree(a.app,app,copy_function=clone,symlinks=True)
    script="for _,c in ipairs(dofile('mod/GAME/original/12/catalog.lua').cases)do print(c.id)end"
    ids=[int(line)for line in subprocess.check_output(['luajit','-e',script],cwd=source,text=True).splitlines()]
    if a.case:
        assert set(a.case)<=set(ids),'请求包含未知条目';ids=[i for i in ids if i in a.case]
    receipt=dict(diagnostic=True,source_fingerprint=signature,code_sha256=hashes,binary_sha256=hashlib.sha256((app/'Contents/MacOS/BossRushHD').read_bytes()).hexdigest(),
        expected=[dict(case_id=i,mode=m)for i in ids for m in modes],records=[],errors=[],finished=False,passed=False,
        scope='固定源码及独立应用快照，逐条调用同一TH12引擎运行时，原作六机体中selection0、练习前置推进和无敌诊断；真实窗口无头、Metal绘制、声音及条目自然结束。宿主显示边界见单项scope，不作为正式练习/顺序/随机入口、其他机体/难度或六作完整验收。')
    path=out/'batch.json'
    def save():path.write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    save();started=time.monotonic()
    for case in ids:
        for mode in modes:
            label=f'{case}-{mode}';run=out/'cases'/label;run.parent.mkdir(exist_ok=True)
            args=[sys.executable,str(source/'tools/official-six/runtime_native.py'),'--game','12','--case-id',str(case),'--machine','0',
                '--mode',mode,'--app',str(app),'--out',str(run),'--timeout',str(a.case_timeout)]
            if a.capture:args.append('--capture')
            with (out/(label+'.log')).open('w')as log:result=subprocess.run(args,cwd=source,stdout=log,stderr=subprocess.STDOUT)
            report=json.loads((run/'result.json').read_text())if(run/'result.json').exists()else{}
            item=dict(case_id=case,mode=mode,exit_code=result.returncode,result=str(run/'result.json'),report=report.get('report',{}))
            receipt['records'].append(item)
            if result.returncode:receipt['errors'].append(dict(case_id=case,mode=mode,log=str(out/(label+'.log'))))
            save();print(label,'PASS'if not result.returncode else'FAIL',flush=True)
    receipt.update(finished=True,passed=not receipt['errors'],wall_seconds=time.monotonic()-started);save()
    print('TH12真实运行时诊断',len(receipt['records']),'条，失败',len(receipt['errors']),'；非完整游戏验收',flush=True)
    if receipt['errors']:raise SystemExit(1)
if __name__=='__main__':main()
