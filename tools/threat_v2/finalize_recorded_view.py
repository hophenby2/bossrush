#!/usr/bin/env python3
"""验证同次闭环保存的弹场与路线，生成本地交互图清单；不再次执行游戏。"""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import struct
import sys

import numpy as np
from score_refuge import read_card

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'native_replay'))
from region_view import load_regions


def verify_scene(path,route):
    count=0
    with gzip.open(path,'rb') as stream:
        while header:=stream.read(32):
            assert len(header)==32,'观测头部截断'
            tick,x,y,n=struct.unpack('<4d',header)
            assert count<len(route) and tick==route[count,0] and x==route[count,1] and y==route[count,2],f'观测与实际路线不一致：{count}'
            assert n==int(n) and n>=0
            size=int(n)*160
            assert len(stream.read(size))==size,'观测弹场截断'
            count+=1
    assert count==len(route),'观测没有覆盖完整路线'
    return count


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--base-run',required=True,type=Path)
    p.add_argument('--out-dir',required=True,type=Path)
    a=p.parse_args();base=a.base_run.resolve();out=a.out_dir.resolve();out.mkdir(parents=True,exist_ok=True)
    plan=json.loads((base/'plan.json').read_text());assert plan['record_view'] and plan['batch_size']==1
    kernel=base/'refuge_kernel.cpp'
    if not kernel.exists():kernel=Path(__file__).with_name('refuge_kernel.cpp')
    digest=hashlib.sha256(kernel.read_bytes()).hexdigest();assert plan['fingerprint'].rsplit(':',1)[1]==digest
    shutil.copy2(kernel,out/'view_kernel.cpp')
    rows=[]
    for spec in plan['cards']:
        key=spec['key'];folder=base/str(spec['level'])/'bossrush/User'
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        scene=folder/f'{key}.scene.f64.gz';verify_scene(scene,route)
        regions=folder/f'{key}.regions.bin.gz';masks=load_regions(regions)
        assert masks and masks['snapshots'] and 0<=masks['snapshots'][0][0]<len(route)
        assert masks['snapshots'][-1][0]<len(route)
        target=out/regions.name
        if target.exists():assert target.read_bytes()==regions.read_bytes()
        else:shutil.copy2(regions,target)
        row=read_card(base,spec,True)
        row.update(view_batch=str(base),scene_path=str(scene),grid_path=None,
                   recording_same_run=True,recording_observations_equal_to_route=True)
        rows.append(row);print('同次记录逐帧核验',key,len(route),flush=True)
    summary=dict(base_run=str(base),run_dir=str(out),base_fingerprint=plan['fingerprint'],
                 base_kernel_sha256=digest,recording_mode='same_run_observation_log',grid=None,rows=rows)
    (out/'view-summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2,allow_nan=False)+'\n')


if __name__=='__main__':main()
