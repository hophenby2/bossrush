#!/usr/bin/env python3
"""先验收真实判定、持续安全区、原生主参照及手写判定时点，再开放全目录运行。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import re
import gzip
from capture_audit import source_fingerprint
from run_refuge import HERE, ROOT, build
from score_refuge import read_card

REFERENCE_KEYS=[3000021,3300003,3300024,3000005,3000009,3000019,3200099,2900123,2900105]

def contact_ticks(folder,key,capture):
    lines=(folder/f'{key}.hits.tsv').read_text().splitlines()
    assert capture.get('native_collision_ticks',[])==[int(line.split()[0]) for line in lines[1:] if line.strip()],f'{key}: 原生与几何接触的逐帧时刻不同'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native-run', required=True, type=Path)
    parser.add_argument('--levels',default='29,30,32,33',help='本次验收覆盖的作品范围')
    parser.add_argument('--hands-extra-run',action='append',required=True,type=Path,
                        help='另外两个种子的九张主参照完整目录，包含手长足长大人；未通过不得全目录计分')
    args = parser.parse_args()
    levels=sorted(set(map(int,args.levels.split(','))))
    library = build(args.native_run)
    env = dict(os.environ, BOSSRUSH_REFUGE_LIBRARY=str(library))
    commands = [[sys.executable, str(HERE/'test_refuge_policy.py')],
                ['luajit', str(HERE/'test_refuge_geometry.lua')],
                ['luajit', str(HERE/'test_capture_geometry.lua')]]
    geometry_points=None
    synthetic_cases=None
    for command in commands:
        result=subprocess.run(command,cwd=ROOT,env=env,check=True,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        print(result.stdout,end='')
        print(result.stderr,end='',file=sys.stderr)
        match=re.search(r'逐点对照 (\d+) 点',result.stdout)
        if match:geometry_points=int(match.group(1))
        match=re.search(r'Ran (\d+) tests?',result.stderr)
        if match:synthetic_cases=int(match.group(1))
    assert geometry_points and synthetic_cases
    kernel = hashlib.sha256((HERE/'refuge_kernel.cpp').read_bytes()).hexdigest()
    source = source_fingerprint()
    references = []
    for key in REFERENCE_KEYS:
        folder = args.native_run/str(key//100000)/'bossrush/User'
        capture = json.loads((folder/f'{key}.capture.json').read_text())
        result = json.loads((folder/f'{key}.refuge.json').read_text())
        assert capture['fingerprint'] == source+':'+kernel, '参照运行不是当前源码'
        assert capture['complete'] and capture['lifecycle_complete'] and capture['geometry_complete']
        assert not capture['observation_only'] and capture['feedback']
        assert capture.get('native_collision_frames',0) == result['collision_frames'],f'{key}: 正式接触和几何接触不一致'
        contact_ticks(folder,key,capture)
        assert result['position_margin']==1
        assert capture['sampled_frames'] == result['frames']
        with gzip.open(folder/f'{key}.frames.f32.gz','rb') as stream:
            assert len(stream.read()) == result['frames']*48
        references.append({'key':key,**result,'native_collision_frames':capture.get('native_collision_frames',0),
                           'policy_passed':result['collision_frames']==result['late_notices']==result['margin_violation_frames']==0})
    timing=[]
    for key in [3300059,3500008,3600005,3600013,3700006,3800001,3000037,3800013,3500018,3700007,3900004,2900003,3200021,3200059,3200072,3700040]:
        if key//100000 not in levels:continue
        folder=args.native_run/str(key//100000)/'bossrush/User'
        capture=json.loads((folder/f'{key}.capture.json').read_text())
        result=json.loads((folder/f'{key}.refuge.json').read_text())
        assert capture['fingerprint']==source+':'+kernel
        assert capture['complete'] and capture['geometry_complete'] and capture['lifecycle_complete']
        assert capture['sampled_frames']==result['frames']
        assert capture.get('native_collision_frames',0)==result['collision_frames'],f'{key}: 正式接触和几何接触不一致'
        contact_ticks(folder,key,capture)
        timing.append({'key':key,**result,'native_collision_frames':capture.get('native_collision_frames',0)})
    hands=[]
    for base in [args.native_run,*args.hands_extra_run]:
        folder=base/'33/bossrush/User';key=3300024
        capture=json.loads((folder/f'{key}.capture.json').read_text());result=json.loads((folder/f'{key}.refuge.json').read_text())
        assert capture['fingerprint']==source+':'+kernel
        assert capture['complete'] and capture['geometry_complete'] and capture['lifecycle_complete']
        assert capture.get('native_collision_frames',0)==result['collision_frames']==result['margin_violation_frames']==result['late_notices']==0,'先修好手长足长大人的正常通道走法'
        contact_ticks(folder,key,capture)
        assert result['position_margin']==1 and result['following_frames']>result['frames']/2
        import numpy as np
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        assert len(route)==result['frames']==capture['sampled_frames']
        assert np.ptp(route[:,2])>64,'不能用板底安定点冒充正常上下走位'
        hands.append({'run_dir':str(base),'seed':capture['seed']+24*7919,**result})
    assert len({r['seed'] for r in hands})>=3,'手长足长大人至少需要三个独立种子'
    sampling=[]
    for spec in json.loads((args.native_run/'plan.json').read_text())['cards']:
        key=spec['key'];folder=args.native_run/str(spec['level'])/'bossrush/User'
        capture=json.loads((folder/f'{key}.capture.json').read_text());result=json.loads((folder/f'{key}.refuge.json').read_text())
        assert capture['fingerprint']==source+':'+kernel
        assert capture['complete'] and capture['geometry_complete'] and capture['lifecycle_complete']
        assert capture['sampled_frames']==result['frames']
        assert capture.get('native_collision_frames',0)==result['collision_frames']
        contact_ticks(folder,key,capture)
        sampling.append({'key':key,'frames':result['frames'],'contact_frames':result['collision_frames']})
    reference_seeds=[]
    for base in [args.native_run,*args.hands_extra_run]:
        for key in REFERENCE_KEYS:
            folder=base/str(key//100000)/'bossrush/User'
            capture=json.loads((folder/f'{key}.capture.json').read_text())
            assert capture['fingerprint']==source+':'+kernel
            row=read_card(base,capture['spec'])
            reference_seeds.append({k:row[k] for k in ['key','seed','status','host_frames','native_hit_frames',
                'geometry_hit_frames','margin_violation_frames','late_notices','player_death_frames','player_hit_state_frames']})
    assert all(len({r['seed'] for r in reference_seeds if r['key']==key})>=3 for key in REFERENCE_KEYS),'主参照每张至少需要三个独立种子'
    strategy_passed=all(r['status']=='valid' for r in reference_seeds)
    gate = {'passed':strategy_passed,'sampling_passed':True,'kernel_sha256':kernel,'source_fingerprint':source,
            'audited_levels':levels,
            'position_margin':1,'strategy_reference_passed':strategy_passed,
            'geometry_oracle_points':geometry_points,'synthetic_cases':synthetic_cases,'references':references,
            'collision_timing_audit':timing,
            'reference_seed_audit':reference_seeds,
            'additional_sampling_audit':sampling,
            'hands_normal_route_validation':hands,
            'native_run':str(args.native_run.resolve())}
    (HERE/'refuge_validation.json').write_text(json.dumps(gate,ensure_ascii=False,indent=2)+'\n')
    print('PASS 正式碰撞与采样几何一致')
    print('主参照走位通过',sum(r['policy_passed'] for r in references),'/',len(references))
    if not strategy_passed:
        raise SystemExit('主参照自动走位仍未通过；禁止继续全目录计分，先修走位')


if __name__=='__main__':main()
