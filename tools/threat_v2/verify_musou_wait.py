#!/usr/bin/env python3
"""隔离旧采样器的等待偏差：不修改攻击源码，单独校正 Wait，再单独改半径。"""
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor, as_completed
from pathlib import Path
import argparse
import hashlib
import json
import os
import statistics
import subprocess
import numpy as np

import accelerated
from compare_reference_pair import SEEDS, score_one


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--old-source', required=True, type=Path)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--pair-results', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    args.run_dir = args.run_dir.resolve()
    args.run_dir.mkdir(parents=True, exist_ok=True)
    source = (args.old_source / 'tools/check_stage.lua').read_text()
    needle = 'task.Wait = function(n) coroutine.yield(math.max(0, math.floor(n or 1))) end'
    assert source.count(needle) == 1
    replacement = 'task.Wait = function(n) n=math.max(0,math.floor(n or 1));if n>0 then coroutine.yield(n-1) end end'
    (args.run_dir / 'check_stage.lua').write_text(source.replace(needle, replacement))
    trace = (args.old_source / 'tools/threat_v2/trace.lua').read_text()
    assert trace.count("dofile('tools/check_stage.lua')") == 1
    (args.run_dir / 'trace.lua').write_text(trace.replace("dofile('tools/check_stage.lua')",
                                                        f'dofile({str(args.run_dir / "check_stage.lua")!r})'))

    def capture_control(seed):
        folder = args.run_dir / str(seed)
        folder.mkdir(exist_ok=True)
        if not (folder / '3607.meta.tsv').exists():
            with (folder / '3607.log').open('w') as log:
                subprocess.run(['luajit', str(args.run_dir / 'trace.lua'), 'mod/GAME/th35.lua', '1800',
                                str(folder), '3607'], cwd=args.old_source,
                               env=dict(os.environ, STAGE_SEED=str(seed)), stdout=log,
                               stderr=subprocess.STDOUT, check=True)
        # 第二组仅改尺寸列；位置、朝向、对象身份、采样时刻完全保留。
        resized = args.run_dir / 'radius2' / str(seed)
        resized.mkdir(parents=True, exist_ok=True)
        rows = np.fromfile(folder / '3607.f32', dtype='<f4').reshape(-1, 10)
        rows[rows[:, 7] == 0, 4:6] = 2
        rows.tofile(resized / '3607.f32')
        (resized / '3607.meta.tsv').write_bytes((folder / '3607.meta.tsv').read_bytes())

    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(capture_control, SEEDS))
    library = accelerated.build(args.run_dir / 'path_dp.dylib')
    rows = []
    with ProcessPoolExecutor(max_workers=3, initializer=accelerated.install, initargs=(str(library),)) as pool:
        jobs = [pool.submit(score_one, mode, seed, 3607, folder, 3607)
                for seed in SEEDS for mode, folder in [
                    ('old_wait_corrected', args.run_dir / str(seed)),
                    ('old_wait_corrected_radius2', args.run_dir / 'radius2' / str(seed))]]
        for job in as_completed(jobs):
            row = job.result()
            rows.append(row)
            print(row['mode'], row['seed_base'], row['policies']['centre_micro']['score'], flush=True)
    pair = json.loads(args.pair_results.read_text())
    rows += [r for r in pair['rows'] if r['card_id'] == 3607]
    modes = ['old', 'old_wait_corrected', 'old_wait_corrected_radius2', 'native']
    result = {
        'card_id': 3607, 'policy': 'centre_micro', 'seeds': SEEDS,
        'parameters': pair['parameters'], 'old_commit': pair['old_commit'],
        'native_attack_commit': pair['native_attack_commit'],
        'old_sampler_sha256': hashlib.sha256((args.old_source / 'tools/check_stage.lua').read_bytes()).hexdigest(),
        'timing_control': {'before': needle, 'after': replacement,
                           'meaning': '旧调度器 yield(n) 后先等 n 次循环，下一次才继续，Wait(n) 实际 n+1 帧；校正为 n 帧'},
        'size_control': '只将 kind=0 的 a,b 从4.5改2；仍沿用圆近似；未改正式攻击或 V2 参数',
        'summary': [{'mode': mode, 'count': 5,
                     'median': statistics.median(r['policies']['centre_micro']['score'] for r in rows if r['mode'] == mode),
                     'min': min(r['policies']['centre_micro']['score'] for r in rows if r['mode'] == mode),
                     'max': max(r['policies']['centre_micro']['score'] for r in rows if r['mode'] == mode)} for mode in modes],
        'rows': sorted(rows, key=lambda r: (modes.index(r['mode']), SEEDS.index(r['seed_base']))),
    }
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
    print(json.dumps(result['summary'], ensure_ascii=False, indent=2), flush=True)


if __name__ == '__main__':
    main()
