#!/usr/bin/env python3
"""九张参照的技术核验与三个独立种子的难度参照验收。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

import numpy as np
from capture_audit import source_fingerprint
from run_refuge import HERE, ROOT, build
from score_refuge import read_card

REFERENCE_KEYS=[3300003,3000005,3300013,3000021,3300024,3300015,2900043,3300001,2900048]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def audit_runs(bases, expected_fingerprint, acceptance, technical_only=False):
    rows=[];failures=[];hands=[]
    for base in bases:
        plan=json.loads((base/'plan.json').read_text())
        assert plan['headless'] and plan['fingerprint']==expected_fingerprint,'混用版本或可见窗口'
        specs={s['key']:s for s in plan['cards']}
        assert set(REFERENCE_KEYS)<=set(specs),'九张样例未齐'
        for key in REFERENCE_KEYS:
            spec=specs[key];folder=base/str(spec['level'])/'bossrush/User'
            capture=json.loads((folder/f'{key}.capture.json').read_text())
            assert capture['fingerprint']==expected_fingerprint
            for field in ['window_state','final_window_state']:
                state=capture[field]
                assert state['visible'] is False and state['focused'] is False and state['activation_policy']==2
            row=read_card(base,spec)
            route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
            row.update(run_dir=str(base),final_x=float(route[-1,1]),
                       max_y=float(route[:,2].max()),y_range=float(np.ptp(route[:,2])))
            rows.append(row)
            if not row['score_eligible']:failures.append(f'{key} / {row["seed"]}: 真实路线或动作覆盖失败')
            if key==3300024:
                good=row['following_frames']>row['host_frames']/2 and row['y_range']>64
                hands.append(dict(run_dir=str(base),seed=row['seed'],normal_route=good,**{
                    k:row[k] for k in ['native_hit_frames','geometry_hit_frames','margin_violation_frames','late_notices','following_frames','host_frames','y_range']}))
                if not good and not technical_only:failures.append(f'手长足长 / {row["seed"]}: 未形成正常上下跟随')
    n=1 if technical_only else acceptance['technical']['seeds_per_card']
    for key in REFERENCE_KEYS:
        assert len({r['seed'] for r in rows if r['key']==key})>=n,f'{key}: 独立种子不足'
    medians={k:float(np.median([r['observed_action_load'] for r in rows if r['key']==k])) for k in REFERENCE_KEYS}
    if technical_only:return rows,hands,medians,{},failures
    rule=acceptance['operational_interpretation_not_user_supplied_exact_numbers']
    red=medians[3000005];typhoon=medians[3300013]
    checks={
      '荷取接近零':medians[3300003]<=rule['nitori_median_relative_to_scarlet_max']*red,
      '彩虹风铃较低':medians[3000021]<=rule['rainbow_median_relative_to_scarlet_max']*red,
      '手长足长较低':medians[3300024]<=rule['hands_median_relative_to_scarlet_max']*red,
      '红色幻想乡与二百十日相近':typhoon>0 and rule['scarlet_typhoon_median_ratio_range'][0]<=red/typhoon<=rule['scarlet_typhoon_median_ratio_range'][1],
      '妹红八非和神德没有消失':min(medians[2900048],medians[3300001])>max(medians[3300003],medians[3000021]),
      '无双自然达到两侧':all(abs(r['final_x'])>=rule['musou_three_seed_final_abs_x_min'] for r in rows if r['key']==3300015),
      '正直者没有向上逃跑':all(r['max_y']<rule['honest_max_y'] for r in rows if r['key']==2900043),
    }
    failures.extend(name for name,passed in checks.items() if not passed)
    return rows,hands,medians,checks,failures


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native-run',required=True,type=Path)
    parser.add_argument('--extra-run','--hands-extra-run',dest='extra',action='append',default=[],type=Path)
    parser.add_argument('--technical-only',action='store_true',help='核验当前版本的采样、判定、指令及反应约束；不宣称难度参照通过')
    parser.add_argument('--out',type=Path,default=HERE/'refuge_validation.json')
    args=parser.parse_args()
    if not args.technical_only:assert len(args.extra)>=2,'完整难度验收需要三个独立种子'
    bases=[p.resolve() for p in [args.native_run,*args.extra]]
    acceptance=json.loads((HERE/'refuge_acceptance.json').read_text())
    library=build(bases[0]);env=dict(os.environ,BOSSRUSH_REFUGE_LIBRARY=str(library))
    region=bases[0]/'test_refuge_region'
    commands=[['clang++','-O2','-std=c++17','-ffp-contract=off',str(HERE/'test_refuge_region.cpp'),'-lz','-o',str(region)],
              [str(region)],
              [sys.executable,str(HERE/'test_refuge_policy.py')],
              [sys.executable,str(HERE/'test_refuge_score.py')],
              [sys.executable,str(HERE/'test_refuge_resume.py')],
              ['luajit',str(HERE/'test_refuge_geometry.lua')],
              ['luajit',str(HERE/'test_capture_geometry.lua')]]
    records=[];geometry_points=None
    for command in commands:
        result=subprocess.run(command,cwd=ROOT,env=env,check=True,text=True,capture_output=True)
        print(result.stdout,end='');print(result.stderr,end='',file=sys.stderr)
        records.append(dict(command=command,stdout=result.stdout,stderr=result.stderr,exit_code=result.returncode))
        match=re.search(r'逐点对照 (\d+) 点',result.stdout)
        if match:geometry_points=int(match.group(1))
    assert geometry_points>=acceptance['technical']['geometry_oracle_points_minimum']
    kernel=digest(HERE/'refuge_kernel.cpp');source=source_fingerprint()
    rows,hands,medians,checks,failures=audit_runs(bases,source+':'+kernel,acceptance,args.technical_only)
    gate=dict(passed=not failures and not args.technical_only,sampling_passed=True,
              technical_passed=all(r['score_eligible'] for r in rows),
              validation_mode='technical' if args.technical_only else 'difficulty_reference',
              sample_reference_passed=not failures and not args.technical_only,
              audited_levels=sorted({r['level'] for r in rows}),
              scope='nine specified boss attacks; technical checks only, no difficulty acceptance' if args.technical_only else 'nine specified boss attacks, three independent seeds each; not a proof for unsampled attacks',
              kernel_sha256=kernel,source_fingerprint=source,
              scorer_sha256=digest(HERE/'score_refuge.py'),acceptance_sha256=digest(HERE/'refuge_acceptance.json'),
              validator_sha256=digest(Path(__file__)),
              check_files_sha256={name:digest(HERE/name) for name in ['test_refuge_region.cpp','test_refuge_policy.py',
                  'test_refuge_score.py','test_refuge_resume.py','test_refuge_geometry.lua','test_capture_geometry.lua']},
              position_margin=1,reaction_frames=12,geometry_oracle_points=geometry_points,
              native_run=str(bases[0]),additional_runs=list(map(str,bases[1:])),
              reference_seed_audit=rows,hands_normal_route_validation=hands,
              medians=medians,qualitative_checks=checks,failures=failures,checks=records)
    args.out.write_text(json.dumps(gate,ensure_ascii=False,indent=2)+'\n')
    for name,passed in checks.items():print('PASS' if passed else 'FAIL',name)
    if failures:raise SystemExit('验收未通过：'+'；'.join(failures))
    print('PASS 九张参照当前版本技术核验；完整采样、真实动作及物理约束通过，难度参照未标记通过' if args.technical_only else
          'PASS 九张参照三个种子；完整采样、真实动作、物理约束和预登记参照条件均通过')


if __name__=='__main__':main()
