#!/usr/bin/env python3
"""在原生实测轨迹上核对加速前后的三条路线和全部 V2 分量逐值一致。"""
from pathlib import Path
import argparse
import json
import numpy as np
import accelerated
import model


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',required=True,type=Path)
    parser.add_argument('--cases',default='100:10000001,100:10000022,29:2900131')
    parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args();reference_route,reference_dp=model.route,model.path_dp
    library=args.run_dir/'path_dp.dylib'
    accelerated.install(library);fast_route,fast_dp=model.route,model.path_dp
    for seed in range(20):
        rng=np.random.default_rng(seed);cost=rng.random((60,185))
        cost[rng.random(cost.shape)<.1]+=model.BARRIER
        np.testing.assert_array_equal(reference_dp(cost,92,4),fast_dp(cost,92,4))
    rows=[]
    for case in args.cases.split(','):
        level,key=map(int,case.split(':'));folder=args.run_dir/str(level)/'bossrush/User'
        model.route,model.path_dp=reference_route,reference_dp
        reference=model.measure(folder,key)
        model.route,model.path_dp=fast_route,fast_dp
        fast=model.measure(folder,key)
        for policy in reference['policies']:
            np.testing.assert_array_equal(reference[policy+'_route'],fast[policy+'_route'])
            assert reference['policies'][policy]==fast['policies'][policy],(key,policy)
        rows.append({'key':key,'name':reference['name'],'exact_policy_metrics':True,'exact_routes':True})
        print('一致',key,flush=True)
    args.output.write_text(json.dumps({'random_dp_fields':20,'native_cases':rows},ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':main()
