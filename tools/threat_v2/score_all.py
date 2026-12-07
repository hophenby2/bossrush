#!/usr/bin/env python3
"""对全目录原生轨迹应用未调参的 V2；逐条保存结果并明确未覆盖的几何。"""
from concurrent.futures import ProcessPoolExecutor
from dataclasses import asdict
from pathlib import Path
import argparse
import csv
import gzip
import hashlib
import json
import subprocess
import time
import numpy as np
import accelerated
from model import Parameters, measure
from run_all import LEVELS, ROOT


def annotate(row, folder):
    row.setdefault('frames',int(row['meta']['last_frame']))
    # 雪莲华的弯曲光按原碰撞节点采样；V2会重复累加相邻节点的压力，单列为近似。
    if row['level']==36:
        with gzip.open(folder/f"{row['key']}.f32.gz",'rb') as stream:
            data=np.frombuffer(stream.read(),dtype='<f4').reshape(-1,10)
        count=int(np.count_nonzero((data[:,7]==0)&(data[:,8]==10)))
        row['curve_node_records']=count
        if count and row['status']=='ok':row['status']='sampled_curve'
    if row['status']=='no_active_geometry' and int(row['meta']['unsupported_geometry']):
        row['status']='no_supported_geometry'
    return row


def score(folder, key, spec, out, parameters=Parameters()):
    meta=dict(line.split('\t',1) for line in (folder/f'{key}.meta.tsv').read_text().splitlines())
    row={**spec,'meta':meta}
    if meta['ended'].startswith('error:') or meta['ended']=='init_timeout':row['status']='runtime_error'
    elif int(meta['unknown_radius']):row['status']='unknown_collision'
    elif int(meta['records'])==0:
        row['status']='no_supported_geometry' if int(meta['unsupported_geometry']) else 'no_active_geometry'
    else:
        row['status']='partial_geometry' if int(meta['unsupported_geometry']) else 'ok'
        result=measure(folder,key,parameters)
        if spec['level']==100:
            field=result['field']
            np.savez_compressed(out/f'{key}.npz',**field,
                **{name:values for name,values in result.items() if name.endswith('_route')})
        row.update({k:v for k,v in result.items() if k!='field' and not k.endswith('_route')})
    annotate(row,folder)
    target=out/f'{key}.json'
    target.write_text(json.dumps(row,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    return row


def save(rows, args, hashes):
    report={'method':('指定参数的 V2；原生采样；每条目一个固定种子' if args.parameters else
                      '旧威胁度 V2，不调参；原生采样；每条目一个固定种子'),
            'parameters':asdict(args.scoring_parameters),'seed_base':20260916,'max_frames':1800,
            'platform':'macOS Metal / LuaJIT 5.1','expected':1219,'completed':len(rows),
            'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
            'source_hashes':hashes,'rows':sorted(rows,key=lambda r:r['key'])}
    report['policy_metrics_sha256']=hashlib.sha256(json.dumps(
        {str(r['key']):r.get('policies') for r in report['rows']},sort_keys=True).encode()).hexdigest()
    args.output.parent.mkdir(parents=True,exist_ok=True)
    tmp=args.output.with_suffix('.json.tmp')
    tmp.write_text(json.dumps(report,ensure_ascii=False,indent=2,allow_nan=False)+'\n');tmp.replace(args.output)
    policies=('fixed_centre','centre_micro','sparse_route')
    metrics=('score','base_pressure','cadence','flow','overlap','collision_fraction','clearance_p10','gap_p10','movement_per_second','large_relocations')
    headers=['key','level','work','index','id','name','role','chapter','spell','status','frames','records','ended','unknown_radius','unsupported_geometry','curve_node_records']+[f'{p}.{m}' for p in policies for m in metrics]
    with args.output.with_suffix('.csv').open('w',newline='',encoding='utf-8-sig') as stream:
        writer=csv.DictWriter(stream,fieldnames=headers);writer.writeheader()
        for row in report['rows']:
            flat={k:row.get(k,'') for k in headers[:11]}
            flat.update({k:row['meta'].get(k,'') for k in headers[11:15]})
            flat['curve_node_records']=row.get('curve_node_records',0)
            for p in policies:
                for m in metrics:flat[f'{p}.{m}']=row.get('policies',{}).get(p,{}).get(m,'')
            writer.writerow(flat)


def main():
    raise SystemExit('旧几何评分入口已停用；完整采样已验收。指定0/2/3形状条目的校准请使用calibrate_complete.py，不能把其余新几何圆化送入旧模型。')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',required=True,type=Path)
    parser.add_argument('--output',required=True,type=Path)
    parser.add_argument('--workers',type=int,default=4)
    parser.add_argument('--parameters',type=Path,help='显式指定参数配置；不指定时保留旧V2基准')
    args=parser.parse_args();args.run_dir=args.run_dir.resolve()
    config=json.loads(args.parameters.read_text()) if args.parameters else None
    assert not config or config.get('status')!='withdrawn_pending_complete_capture','采样尚未补齐，禁止采用已撤回的参数'
    args.scoring_parameters=Parameters(**config['parameters']) if config else Parameters()
    suffix=('-'+hashlib.sha256(json.dumps(asdict(args.scoring_parameters),sort_keys=True).encode()).hexdigest()[:12]) if args.parameters else ''
    out=args.run_dir/('scores'+suffix);out.mkdir(exist_ok=True)
    lib=accelerated.build(args.run_dir/'path_dp.dylib')
    files=['tools/threat_v2/model.py','tools/threat_v2/accelerated.py','tools/threat_v2/path_dp.cpp',
           'macos/lua/threat_v2_export.lua','mod/GAME/stagetest_patterns.lua','mod/original_practice.lua','mod/content.lua']
    hashes={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest() for name in files}
    rows=[json.loads(p.read_text()) for p in out.glob('*.json')]
    for row in rows:
        folder=args.run_dir/str(row['level'])/'bossrush/User'
        annotate(row,folder)
        (out/f"{row['key']}.json").write_text(json.dumps(row,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    submitted={row['key'] for row in rows};pending={};last_save=0
    with ProcessPoolExecutor(max_workers=args.workers,initializer=accelerated.install,initargs=(str(lib),)) as pool:
        while True:
            for level in LEVELS:
                folder=args.run_dir/str(level)/'bossrush/User';manifest=folder/'threat-manifest.json'
                if not manifest.exists():continue
                for spec in json.loads(manifest.read_text()):
                    key=spec['key']
                    if key in submitted or not (folder/f'{key}.meta.tsv').exists() or not (folder/f'{key}.f32.gz').exists():continue
                    submitted.add(key)
                    pending[pool.submit(score,folder,key,spec,out,args.scoring_parameters)]=key
            for future in list(pending):
                if future.done():
                    key=pending.pop(future)
                    try:rows.append(future.result())
                    except Exception as error:raise RuntimeError(f'{key}: V2计算失败') from error
            if time.monotonic()-last_save>10:
                save(rows,args,hashes);last_save=time.monotonic()
                print(f'V2 完成 {len(rows)}/1219；已排队 {len(submitted)}',flush=True)
            complete=all((args.run_dir/str(level)/'bossrush/User/threat-complete.json').exists() for level in LEVELS)
            if complete and not pending:
                assert len(rows)==1219, f'目录未齐：{len(rows)}/1219'
                break
            time.sleep(1)
    save(rows,args,hashes)
    print('全目录 V2 完成',len(rows),flush=True)


if __name__=='__main__':main()
