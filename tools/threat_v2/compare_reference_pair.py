#!/usr/bin/env python3
"""无双风神与妹红八非：复现旧五种子，再以同一 V2 计算原生五种子。"""
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor, as_completed
from dataclasses import asdict
from pathlib import Path
import argparse
import csv
import hashlib
import json
import statistics
import subprocess

import accelerated
from model import Parameters, measure
from run_all import ROOT, capture

SEEDS = [20260916, 11111, 98765, 31415, 777]
CARDS = [(391, 29, 2900048, '妹红八非'), (3607, 33, 3300015, '无双风神')]
POLICIES = ['fixed_centre', 'centre_micro', 'sparse_route']


def score_one(mode, seed, card, folder, key):
    result = measure(folder, key)
    result = {k: v for k, v in result.items() if k != 'field' and not k.endswith('_route')}
    result['card'] = card
    meta = dict(line.split('\t', 1) for line in (folder / f'{key}.meta.tsv').read_text().splitlines())
    return {'mode': mode, 'seed_base': seed, 'card_id': card, 'meta': meta, **result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--old-traces', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--workers', type=int, default=3)
    args = parser.parse_args()
    args.run_dir = args.run_dir.resolve()
    args.run_dir.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs = {pool.submit(capture, level, args.run_dir / str(seed), seed, [card]): (seed, card)
                for seed in SEEDS for card, level, _, _ in CARDS}
        for job in as_completed(jobs):
            print('原生采样完成', jobs[job], job.result(), flush=True)
    library = accelerated.build(args.run_dir / 'path_dp.dylib')
    results_dir = args.run_dir / 'scores'
    results_dir.mkdir(exist_ok=True)
    rows = []
    with ProcessPoolExecutor(max_workers=args.workers, initializer=accelerated.install,
                             initargs=(str(library),)) as pool:
        jobs = {}
        for seed in SEEDS:
            for card, level, key, _ in CARDS:
                for mode, folder, input_key in [
                    ('old', args.old_traces / str(seed), card),
                    ('native', args.run_dir / str(seed) / str(level) / 'bossrush/User', key),
                ]:
                    target = results_dir / f'{mode}-{seed}-{card}.json'
                    if target.exists():
                        rows.append(json.loads(target.read_text()))
                    else:
                        jobs[pool.submit(score_one, mode, seed, card, folder, input_key)] = target
        for job in as_completed(jobs):
            row = job.result()
            jobs[job].write_text(json.dumps(row, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
            rows.append(row)
            print('计分完成', row['mode'], row['seed_base'], row['card_id'],
                  row['policies']['centre_micro']['score'], flush=True)
    old = json.loads((ROOT / 'tools/threat_v2/results.json').read_text())
    # 逐值复现旧报告所有策略分量，不能仅比较四舍五入后的总分。
    expected = {(seed, r['card']): r for seed, run in zip(old['seeds'], old['runs']) for r in run}
    for row in rows:
        if row['mode'] == 'old':
            prior = expected[(row['seed_base'], row['card_id'])]
            assert row['policies'] == prior['policies'], (row['seed_base'], row['card_id'])
    summaries = []
    for card, _, _, name in CARDS:
        for mode in ['old', 'native']:
            chosen = [r for r in rows if r['card_id'] == card and r['mode'] == mode]
            summaries.append({'card_id': card, 'name': name, 'mode': mode, 'count': len(chosen),
                              'policies': {p: {'median': statistics.median(r['policies'][p]['score'] for r in chosen),
                                               'min': min(r['policies'][p]['score'] for r in chosen),
                                               'max': max(r['policies'][p]['score'] for r in chosen)} for p in POLICIES}})
    files = ['tools/threat_v2/model.py', 'tools/threat_v2/accelerated.py', 'tools/threat_v2/path_dp.cpp',
             'macos/lua/threat_v2_export.lua', 'mod/GAME/th31.lua', 'mod/GAME/th35.lua',
             'THlib/bullet/original_collision.lua', 'THlib/bullet/visual_match.lua']
    report = {'method': '旧 V2 参数、公式不变；两套实际输入各取相同的五个种子基数；不代表相同随机流',
              'seeds': SEEDS, 'parameters': asdict(Parameters()), 'old_commit': 'c02cb6d7',
              'native_attack_commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip(),
              'old_all_policy_values_reproduced_exactly': True,
              'source_hashes': {f: hashlib.sha256((ROOT / f).read_bytes()).hexdigest() for f in files},
              'geometry_note': '普通弹沿用旧 V2 的 max(a,b) 圆近似；矩形弹未覆盖方角，未在本次比较中更改几何或权重',
              'summary': summaries, 'rows': sorted(rows, key=lambda r: (r['card_id'], r['mode'], SEEDS.index(r['seed_base'])))}
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
    with args.output.with_suffix('.csv').open('w', encoding='utf-8-sig', newline='') as stream:
        columns = ['card_id', 'mode', 'seed_base', 'registry_index', 'frames', 'active_from', 'scatter', 'reading_factor']
        columns += [p + '.' + m for p in POLICIES for m in ['score', 'base_pressure', 'cadence', 'flow', 'overlap']]
        writer = csv.DictWriter(stream, fieldnames=columns)
        writer.writeheader()
        for row in report['rows']:
            values = {k: row[k] for k in columns[:8] if k in row}
            values['registry_index'] = row['meta']['index']
            values.update({p + '.' + m: v for p in POLICIES for m, v in row['policies'][p].items() if p + '.' + m in columns})
            writer.writerow(values)
    print(json.dumps(summaries, ensure_ascii=False, indent=2), flush=True)


if __name__ == '__main__':
    main()
