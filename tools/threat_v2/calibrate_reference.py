#!/usr/bin/env python3
"""五卡原生采样与独立种子复核；调整共享参数，不按卡号加减分。"""
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor, as_completed
from dataclasses import asdict
from pathlib import Path
import argparse
import hashlib
import json
import statistics

import accelerated
from compare_reference_pair import score_one
from model import Parameters
from run_all import ROOT, capture

HERE = Path(__file__).resolve().parent
CONFIG = HERE / 'parameters_calibrated_20261207.json'
CARDS = [(391, 29, 2900048, '妹红八非'), (3607, 33, 3300015, '无双风神'),
         (3601, 33, 3300002, '光学·水迷彩'), (3606, 33, 3300013, '二百十日'),
         (3600, 33, 3300001, '风神之神德')]
CANDIDATES = [28, 40, 56, 80, 112, 160, 224, 320]


def policy(card):
    return 'sparse_route' if card == 3600 else 'centre_micro'


def rescore(row, parameters):
    # 这两个参数只参与最终合分，不参与F/O/P场、择路与统计窗。
    metric = row['policies'][policy(row['card_id'])]
    reading = 1 + min(row['scatter'] / parameters.reading_span, 3)
    return 100 * (reading * metric['base_pressure'] + parameters.kinetic_weight * metric['cadence'])


def summarize(rows, parameters):
    result = []
    for card, _, _, name in CARDS:
        selected = [r for r in rows if r['card_id'] == card]
        values = [rescore(r, parameters) for r in selected]
        result.append({'card_id': card, 'name': name, 'policy': policy(card), 'count': len(values),
                       'median': statistics.median(values), 'min': min(values), 'max': max(values)})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--phase', required=True, choices=['training', 'validation'])
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    config = json.loads(CONFIG.read_text())
    assert config.get('status') != 'withdrawn_pending_complete_capture', '采样尚未补齐，暂停参数校准'
    frozen_hash = hashlib.sha256(CONFIG.read_bytes()).hexdigest()
    parameters = Parameters(**config['parameters'])
    seeds = config[args.phase + '_seeds']
    args.run_dir = args.run_dir.resolve()
    args.run_dir.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        jobs = {pool.submit(capture, level, args.run_dir / str(seed), seed, cards): (seed, level)
                for seed in seeds for level, cards in [(29, [391]), (33, [3600, 3601, 3606, 3607])]}
        for job in as_completed(jobs):
            print('采样', jobs[job], job.result(), flush=True)
    library = accelerated.build(args.run_dir / 'path_dp.dylib')
    out = args.run_dir / 'scores'
    out.mkdir(exist_ok=True)
    rows = []
    with ProcessPoolExecutor(max_workers=3, initializer=accelerated.install, initargs=(str(library),)) as pool:
        jobs = {}
        for seed in seeds:
            for card, level, key, _ in CARDS:
                target = out / f'{seed}-{card}.json'
                if target.exists():
                    rows.append(json.loads(target.read_text()))
                else:
                    folder = args.run_dir / str(seed) / str(level) / 'bossrush/User'
                    jobs[pool.submit(score_one, 'native', seed, card, folder, key)] = target
        for job in as_completed(jobs):
            row = job.result()
            jobs[job].write_text(json.dumps(row, ensure_ascii=False, indent=2) + '\n')
            rows.append(row)
            print('计分', row['seed_base'], row['card_id'], rescore(row, parameters), flush=True)
    assert frozen_hash == hashlib.sha256(CONFIG.read_bytes()).hexdigest(), '验证过程中参数被改动'
    old, new = summarize(rows, Parameters()), summarize(rows, parameters)
    candidates = []
    if args.phase == 'training':
        for span in CANDIDATES:
            trial = Parameters(**{**config['parameters'], 'reading_span': span})
            summary = summarize(rows, trial)
            ratios = [a['median'] / b['median'] for a, b in zip(summary, summary[1:])]
            candidates.append({'reading_span': span, 'medians': [r['median'] for r in summary],
                               'adjacent_ratios': ratios, 'separated': min(ratios) >= 1.15})
        chosen = next(r['reading_span'] for r in candidates if r['separated'])
        assert chosen == parameters.reading_span, '候选选择结果与冻结参数不一致'
    per_seed = []
    for seed in seeds:
        selected = [next(r for r in rows if r['seed_base'] == seed and r['card_id'] == card) for card, *_ in CARDS]
        values = [rescore(r, parameters) for r in selected]
        per_seed.append({'seed_base': seed, 'scores': values,
                         'ordered': all(a > b for a, b in zip(values, values[1:]))})
    # 保留原始分量和三种策略；不会把不同策略中最低的一条事后挑出来。
    details = []
    for row in rows:
        r = dict(row)
        r['calibrated_policy'] = policy(row['card_id'])
        r['calibrated_reading_factor'] = 1 + min(row['scatter'] / parameters.reading_span, 3)
        r['calibrated_score'] = rescore(row, parameters)
        details.append(r)
    report = {'version': config['version'], 'phase': args.phase, 'seeds': seeds,
              'legacy_parameters': asdict(Parameters()), 'parameters': asdict(parameters),
              'config_sha256': frozen_hash, 'selection': config['selection'],
              'baseline_summary': old, 'calibrated_summary': new, 'candidates': candidates,
              'median_ordered': all(a['median'] > b['median'] for a, b in zip(new, new[1:])),
              'each_seed': per_seed, 'rows': details,
              'source_hashes': {f: hashlib.sha256((ROOT / f).read_bytes()).hexdigest() for f in [
                  'tools/check_stage.lua', 'THlib/lib/Ltask.lua', 'tools/threat_v2/model.py',
                  'macos/lua/threat_v2_export.lua', 'mod/GAME/th31.lua', 'mod/GAME/th35.lua']}}
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
    print(json.dumps(new, ensure_ascii=False, indent=2), flush=True)


if __name__ == '__main__':
    main()
