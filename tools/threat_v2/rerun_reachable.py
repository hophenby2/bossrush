#!/usr/bin/env python3
"""固定旧参数和统计窗，重算剔除全程不可达分部后的21组完整实验。"""
import argparse,hashlib,json,subprocess,sys
from pathlib import Path
from calibrate_complete import HERE,REFERENCE,HOLDOUT

MODEL_FILES=['complete_model.py','complete_kernel.cpp','complete_motion.cpp','relative_motion.py',
             'reachability.py','reachability.cpp','path_dp.cpp','calibrate_complete.py','rerun_reachable.py']


def model_hash():
    return hashlib.sha256(b''.join((HERE/name).read_bytes() for name in MODEL_FILES)).hexdigest()


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--run-dir',type=Path,required=True)
    p.add_argument('--seed-run-dir',type=Path,required=True)
    p.add_argument('--previous-experiment-dir',type=Path,required=True)
    p.add_argument('--output-dir',type=Path,required=True)
    p.add_argument('--workers',type=int,default=3)
    a=p.parse_args();a.output_dir.mkdir(parents=True,exist_ok=True)
    config=HERE/'parameters_host_reimu_20261207.json';parameter_sha=hashlib.sha256(config.read_bytes()).hexdigest()
    stamp=model_hash();config_data=json.loads(config.read_text())
    groups=[(20260916,a.run_dir,'host-final',REFERENCE+HOLDOUT),
            (11111,a.seed_run_dir/'11111','host-final11111',REFERENCE),
            (424242,a.seed_run_dir/'424242','host-final424242',REFERENCE)]
    completed=[]
    for seed,raw,old,keys in groups:
        scores=a.output_dir/f'seed{seed}';relative=a.output_dir/f'seed{seed}-relative'
        subprocess.run([sys.executable,str(HERE/'calibrate_complete.py'),'--run-dir',str(raw),'--output-dir',str(scores),
            '--keys',','.join(map(str,keys)),'--parameters',str(config),'--workers',str(a.workers),
            '--window-baseline',str(a.previous_experiment_dir/old)],check=True)
        subprocess.run([sys.executable,str(HERE/'relative_motion.py'),'--run-dir',str(raw),'--scores',str(scores),
            '--output-dir',str(relative),'--parameters',str(config),'--workers',str(a.workers)],check=True)
        rows=json.loads((relative/'summary.json').read_text())['rows'];assert {r['key'] for r in rows}==set(keys)
        for row in rows:
            previous=json.loads((a.previous_experiment_dir/old/f"{row['key']}.json").read_text())
            assert row['parameters']==previous['parameters']==config_data['parameters']
            assert row['active_from']==previous['active_from'] and row['frames']==previous['frames']
            if row['key']==3300015:
                laser=row['reachability']['by_shape']['3']
                assert laser['parts']>0 and laser['removed_parts']==laser['parts'],'无双风神不能留有不可达激光'
        completed.append({'seed':seed,'keys':keys,'relative_directory':relative.name,'baseline_directory':old.replace('host-final','host-final-relative')})
        print('已完成完整复算',seed,len(keys),'项；参数、统计窗不变',flush=True)
    assert stamp==model_hash() and parameter_sha==hashlib.sha256(config.read_bytes()).hexdigest()
    protocol={'kind':'unchanged-parameters-full-reachability-rerun','model_files':MODEL_FILES,
        'model_sha256_before':stamp,'model_sha256_after':model_hash(),'parameters_sha256_before':parameter_sha,
        'parameters_sha256_after':parameter_sha,'groups':completed,'experiment_count':21,
        'same_raw_data':True,'same_time_windows':True,'routes_replanned':True,'new_independent_holdout':False,
        'scope':'既有三个种子的11张卡/21组完整实验；非全目录评分','parameters':config_data['parameters']}
    (a.output_dir/'protocol.json').write_text(json.dumps(protocol,ensure_ascii=False,indent=2)+'\n')
    print('21组完整复算通过；无双风神三种子的全部激光均不可达，已全部剔除',flush=True)

if __name__=='__main__':main()
