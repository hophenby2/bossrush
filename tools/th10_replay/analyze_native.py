#!/usr/bin/env python3
"""核对原版进程的自机轨迹与录像输入；不以输入积分替代原版坐标。"""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import struct

from replay_file import read


def analyze(replay, trace, executable, out):
    info = read(replay)
    stages = {s['index']: s for s in info['stages']}
    with Path(trace).open() as f:
        records = [{k: int(v) for k, v in row.items()} for row in csv.DictReader(f, delimiter='\t')]
    rows = []
    for row in records:
        if rows and row['stage'] < rows[-1]['stage']:
            break  # 只保留第一次连续播放，不能把再次开始的录像混入。
        rows.append(row)
    if not rows:
        raise ValueError('没有原版自机记录')
    stage_audits = []
    for index in sorted({r['stage'] for r in rows}):
        s = stages[index]
        group = [r for r in rows if r['stage'] == index]
        counters = [r['counter'] for r in group]
        if counters != list(range(counters[0], counters[-1] + 1)):
            raise ValueError(f'第 {index} 面存在观测缺帧')
        mismatches = sum(r['input'] != s['inputs'][r['counter'] - 1][0] for r in group)
        if mismatches:
            raise ValueError(f'第 {index} 面的 {mismatches} 帧输入与录像不一致')
        expected = list(struct.unpack_from('<ii', s['header'], 0x24))
        actual = [group[0]['x100'], group[0]['y100']]
        if counters[0] == 1 and expected != actual:
            raise ValueError(f'第 {index} 面起点与录像头不一致')
        stage_audits.append(dict(stage=index, first_counter=counters[0], last_counter=counters[-1],
            observed_frames=len(group), declared_frames=s['frames'], input_mismatches=mismatches,
            native_start_xy100=actual, header_start_xy100=expected,
            native_player_states=sorted({r['state'] for r in group})))
    segments = []
    for stage, sid, name in [(4, 52, '无双风神'), (6, 96, '神德')]:
        g = [r for r in rows if r['stage'] == stage and r['spell'] == sid and r['spell_flags'] & 1]
        if not g:
            continue
        x = [r['x100'] / 100 for r in g]
        y = [224 - r['y100'] / 100 for r in g]
        stationary = sum(a['x100'] == b['x100'] and a['y100'] == b['y100'] for a, b in zip(g, g[1:]))
        segments.append(dict(name=name, stage=stage, native_spell_id=sid,
            first_counter=g[0]['counter'], last_counter=g[-1]['counter'], frames=len(g),
            seconds=len(g)/60, x_range=[min(x), max(x)], y_range=[min(y), max(y)],
            stationary_fraction=stationary/(len(g)-1),
            focus_fraction=sum(bool(r['input'] & 4) for r in g)/len(g),
            native_player_states=sorted({r['state'] for r in g}),
            # 保留原版百分之一单位的整数；展示时才换成游戏内坐标。
            points=[[r['counter'], r['x100'], r['y100'], r['input']] for r in g]))
    digest = hashlib.sha256(Path(executable).read_bytes()).hexdigest()
    if digest != '2f14760b6fbbf57549541583283badb9a19a4222b90f0a146d5aa17f01dc9040':
        raise ValueError('地址表只适用于已校验的日文 TH10 1.00a')
    result = dict(replay_sha256=info['sha256'], executable_sha256=digest,
        observed_frames=len(rows), stages=stage_audits, segments=segments,
        capture_method='original process / keyboard poll observer',
        time_origin='first native active spell flag; not BossCard init',
        coordinate_conversion='x=x100/100; y=224-y100/100',
        coverage_note='仅报告实际观测帧；转场及回放末尾未观测帧不补值。')
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':')) + '\n')
    return result


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('replay', type=Path)
    p.add_argument('trace', type=Path)
    p.add_argument('executable', type=Path)
    p.add_argument('--out', required=True, type=Path)
    args = p.parse_args()
    result = analyze(args.replay, args.trace, args.executable, args.out)
    print(json.dumps({**result, 'segments': [{k:v for k,v in s.items() if k != 'points'} for s in result['segments']]}, ensure_ascii=False, indent=2))
