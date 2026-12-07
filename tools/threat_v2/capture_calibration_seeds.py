#!/usr/bin/env python3
"""正式schema4采集器的独立种子专项；不编辑或复用旧1800帧轨迹。"""
import argparse,json,os,subprocess,time
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor,as_completed
from threading import Event
from capture_complete import APP,compact,require_completed,require_selection
from capture_audit import source_fingerprint,verify_app,audit
from calibrate_complete import REFERENCE


def capture(base,seed,level,keys,fingerprint,stop):
    data=base/str(seed)/str(level);folder=data/'bossrush/User';data.mkdir(parents=True,exist_ok=True)
    if (folder/'capture-complete.json').exists():
        require_selection(json.loads((folder/'capture-manifest.json').read_text()),keys,None)
    else:
        env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_TEST='threat-capture',BOSSRUSH_CAPTURE_LEVEL=str(level),
                 BOSSRUSH_CAPTURE_SEED=str(seed),BOSSRUSH_CAPTURE_KEYS=','.join(map(str,keys)),BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint)
        with (data/'capture.log').open('w') as log:
            process=subprocess.Popen([str(APP)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT)
            last=None;progress=time.monotonic()
            try:
                while process.poll() is None:
                    if stop.is_set():raise RuntimeError('其他专项失败，同步停止')
                    compact(folder)
                    for p in folder.glob('*.capture.json'):
                        try:meta=json.loads(p.read_text())
                        except json.JSONDecodeError:continue
                        require_completed(meta)
                    heartbeat=folder/'capture-heartbeat.json';token=heartbeat.stat().st_mtime_ns if heartbeat.exists() else None
                    if token!=last:last=token;progress=time.monotonic()
                    if time.monotonic()-progress>180:raise RuntimeError('原生专项没有推进')
                    time.sleep(1)
            except BaseException:
                stop.set();raise
            finally:
                if process.poll() is None:process.terminate();process.wait(timeout=20)
        assert (folder/'capture-complete.json').exists(),'专项未自然完成'
    compact(folder);rows=[]
    for p in folder.glob('*.capture.json'):
        meta=json.loads(p.read_text());require_completed(meta)
        assert meta['seed']==seed and meta['fingerprint']==fingerprint
        checked=audit(folder,meta,fingerprint);assert checked['integrity_passed'],checked['errors'];rows.append(checked)
    assert {r['key'] for r in rows}==set(keys)
    return {'seed_base':seed,'level':level,'rows':rows}


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run-dir',type=Path,required=True)
    p.add_argument('--seeds',default='11111,98765');args=p.parse_args();verify_app();fingerprint=source_fingerprint();stop=Event();results=[]
    with ThreadPoolExecutor(max_workers=3) as pool:
        futures={pool.submit(capture,args.run_dir.resolve(),seed,level,[k for k in REFERENCE if k//100000==level],fingerprint,stop):(seed,level)
                 for seed in map(int,args.seeds.split(',')) for level in [29,33]}
        for future in as_completed(futures):
            row=future.result();results.append(row);print('完整种子专项通过',row['seed_base'],row['level'],len(row['rows']),flush=True)
    target=args.run_dir/'integrity.json';previous=json.loads(target.read_text()) if target.exists() else {'fingerprint':fingerprint,'rows':[]}
    assert previous['fingerprint']==fingerprint,'专项原始版本不同，不能混用'
    merged={(r['seed_base'],r['level']):r for r in previous['rows']}
    merged.update({(r['seed_base'],r['level']):r for r in results})
    target.write_text(json.dumps({'fingerprint':fingerprint,'rows':list(merged.values())},ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
