#!/usr/bin/env python3
"""完整schema4轨迹的多卡物理分量与参数敏感性；不读取卡名来改变公式。"""
import argparse
from concurrent.futures import ProcessPoolExecutor,as_completed
from dataclasses import asdict,replace
import hashlib,json,time
from pathlib import Path
from complete_model import CompleteParameters,build,measure
from capture_audit import source_fingerprint
from capture_reuse import approved_fingerprint,load_certificate

HERE=Path(__file__).resolve().parent
REFERENCE=[2900048,3300015,3300002,3300013,3300001]
HOLDOUT=[2900023,2900080,3000003,3200053,3200062,3200081]


def code_hash():
    return hashlib.sha256(b''.join((HERE/name).read_bytes() for name in ['complete_model.py','complete_kernel.cpp','reachability.py','reachability.cpp','path_dp.cpp'])).hexdigest()


def score_one(base,key,library,parameters,out,stamp,active_from=None):
    start=time.monotonic();result=measure(base,key,library,CompleteParameters(**parameters),out,active_from)
    result['calibration_code_sha256']=stamp;result['elapsed_seconds']=time.monotonic()-start
    result['capture_meta_sha256']=hashlib.sha256((Path(base)/str(key//100000)/'bossrush/User'/f'{key}.capture.json').read_bytes()).hexdigest()
    (Path(out)/f'{key}.json').write_text(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',type=Path,required=True)
    parser.add_argument('--output-dir',type=Path,required=True)
    parser.add_argument('--keys',default=','.join(map(str,REFERENCE+HOLDOUT)))
    parser.add_argument('--workers',type=int,default=3)
    parser.add_argument('--x-step',type=float,help='仅作离散度对照，显式提供时覆盖配置网格')
    parser.add_argument('--parameters',type=Path,default=HERE/'parameters_host_reimu_20261207.json',help='默认使用现用灵梦的冻结参数')
    parser.add_argument('--reference-controller',action='store_true',help='仅复现旧0.75半径/4移速参考控制器')
    parser.add_argument('--window-baseline',type=Path,help='前后比较时沿用同卡旧统计起帧，不因剔除无威胁弹改变时间窗')
    args=parser.parse_args();args.output_dir.mkdir(parents=True,exist_ok=True)
    fingerprint=source_fingerprint();certificate=load_certificate(HERE/'capture_compatibility_20261207.json',fingerprint)
    for key in map(int,args.keys.split(',')):
        folder=args.run_dir/str(key//100000)/'bossrush/User'
        approved_fingerprint(folder,json.loads((folder/f'{key}.capture.json').read_text()),fingerprint,certificate)
    p=CompleteParameters() if args.reference_controller else CompleteParameters(**json.loads(args.parameters.read_text())['parameters'])
    if args.x_step is not None:p=replace(p,x_step=args.x_step)
    stamp=code_hash();library=build(args.output_dir/'complete_kernel.dylib')
    rows=[]
    with ProcessPoolExecutor(max_workers=args.workers) as pool:
        pending={}
        for key in map(int,args.keys.split(',')):
            start=json.loads((args.window_baseline/f'{key}.json').read_text())['active_from'] if args.window_baseline else None
            target=args.output_dir/f'{key}.json'
            if target.exists():
                previous=json.loads(target.read_text())
                raw=args.run_dir/str(key//100000)/'bossrush/User'/f'{key}.capture.json'
                if previous.get('calibration_code_sha256')==stamp and previous['parameters']==asdict(p) and previous.get('capture_meta_sha256')==hashlib.sha256(raw.read_bytes()).hexdigest() and (start is None or previous['active_from']==start):
                    rows.append(previous);continue
            pending[pool.submit(score_one,args.run_dir,key,library,asdict(p),args.output_dir,stamp,start)]=key
        for job in as_completed(pending):
            row=job.result();rows.append(row)
            print('完成',row['key'],round(row['elapsed_seconds'],2),'秒',
                {k:round(v['sustained_p90'],2) for k,v in row['policies'].items()},flush=True)
    (args.output_dir/'summary.json').write_text(json.dumps({'schema':1,'parameters':asdict(p),'calibration_code_sha256':stamp,
        'reference_keys':REFERENCE,'holdout_keys':HOLDOUT,'full_lifecycle':True,'rows':sorted(rows,key=lambda r:r['key'])},ensure_ascii=False,indent=2,allow_nan=False)+'\n')

if __name__=='__main__':main()
