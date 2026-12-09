#!/usr/bin/env python3
"""用原版位置增量核对规划器的方向键运动；减速/冻结另列，不补造正常帧。"""
import argparse
from collections import Counter
import ctypes
import json
import math
from pathlib import Path
from analyze import load_frames


def check(audit_path, library):
    a = json.loads(Path(audit_path).read_text())
    rows, _ = load_frames(Path(a['trace_folder']) / 'native-replay.tsv', a['game'])
    level = {6: 30, 7: 32, 8: 29, 10: 33}[a['game']]
    f = library.refuge_motion_sample
    f.argtypes = [ctypes.c_int, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_uint, ctypes.POINTER(ctypes.c_double)]
    counts, modes, unexplained = Counter(), Counter(), []
    out = (ctypes.c_double * 2)()
    for p, q in zip(rows, rows[1:]):
        if p['stage'] != q['stage'] or q['counter'] != p['counter'] + 1 or not (p['flags'] & q['flags'] & 1):
            continue
        if p['state'] != q['state'] or q['state'] not in ([1] if a['game'] == 10 else [0, 4]):
            continue
        distance = math.hypot(q['x'] - p['x'], q['y'] - p['y'])
        modes[('slow' if q['input'] & 4 else 'fast') + ':' + str(round(distance, 3))] += 1
        matched = False
        for rate in [1, .5, 1 / 3, .25]:
            f(level, rate, p['x'], p['y'], q['input'], out)
            if math.hypot(out[0] - q['x'], out[1] - q['y']) <= 1e-4:
                counts['base_speed' if rate == 1 else f'reduced_rate_{rate:.6f}'] += 1
                matched = True
                break
        if not matched:
            label = 'pressed_but_frozen' if distance < 1e-5 else 'other_displacement'
            counts[label] += 1
            if len(unexplained) < 12:
                unexplained.append(dict(stage=q['stage'], counter=q['counter'], spell=q['spell'],
                                        input=q['input'], previous=[p['x'], p['y']], actual=[q['x'], q['y']]))
    return dict(game=a['game'], replay_sha256=a['replay_sha256'], active_spell_motion_frames=dict(counts),
                frequent_movement_lengths=dict(modes.most_common(16)), other_examples=unexplained,
                note='倍率仅由实测增量作分类，不据此为单卡设置减速；宿主运行时只读取实际自机的已知倍率。')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--library', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('audits', nargs='+', type=Path)
    args = p.parse_args()
    lib = ctypes.CDLL(str(args.library.resolve()))
    result = [check(a, lib) for a in args.audits]
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2))
    print(json.dumps([{k: v for k, v in r.items() if k not in ['other_examples', 'frequent_movement_lengths']} for r in result], ensure_ascii=False, indent=2))
