#!/usr/bin/env python3
"""用原版位置增量核对规划器的方向键运动；减速/冻结另列，不补造正常帧。"""
import argparse
from collections import Counter
import ctypes
import json
import math
from pathlib import Path
from analyze import load_frames


def observed_rates(rows, level, library):
    """旧录像未记录倍率。对每一对相邻帧按原输入核对，无法复现时返回 None。"""
    f = library.refuge_motion_sample
    f.restype = None
    f.argtypes = [ctypes.c_int, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_uint, ctypes.POINTER(ctypes.c_double)]
    out = (ctypes.c_double * 2)()
    rates = (1., .5, 1 / 3, .25)
    previous = 1.
    for p, q in zip(rows, rows[1:]):
        if p['stage'] != q['stage'] or q['counter'] != p['counter'] + 1:
            previous = 1.
            yield None
            continue
        # 静止、顶在版边或被版边截断时，多个倍率可能复现同一位移。
        # 仅在上次倍率仍符合实测位置时沿用，避免每次松键都恢复全速。
        for rate in dict.fromkeys((previous, *rates)):
            f(level, rate, p['x'], p['y'], q['input'], out)
            if math.hypot(out[0] - q['x'], out[1] - q['y']) <= 1e-4:
                previous = rate
                yield rate
                break
        else:
            previous = 1.
            yield None


def check(audit_path, library):
    a = json.loads(Path(audit_path).read_text())
    rows, _ = load_frames(Path(a['trace_folder']) / 'native-replay.tsv', a['game'])
    level = {6: 30, 7: 32, 8: 29, 10: 33}[a['game']]
    counts, modes, unexplained = Counter(), Counter(), []
    for p, q, rate in zip(rows, rows[1:], observed_rates(rows, level, library)):
        if p['stage'] != q['stage'] or q['counter'] != p['counter'] + 1 or not (p['flags'] & q['flags'] & 1):
            continue
        if p['state'] != q['state'] or q['state'] not in ([1] if a['game'] == 10 else [0, 4]):
            continue
        distance = math.hypot(q['x'] - p['x'], q['y'] - p['y'])
        modes[('slow' if q['input'] & 4 else 'fast') + ':' + str(round(distance, 3))] += 1
        if rate is not None:
            counts['base_speed' if rate == 1 else f'reduced_rate_{rate:.6f}'] += 1
        else:
            label = 'pressed_but_frozen' if distance < 1e-5 else 'other_displacement'
            counts[label] += 1
            if len(unexplained) < 12:
                unexplained.append(dict(stage=q['stage'], counter=q['counter'], spell=q['spell'],
                                        input=q['input'], previous=[p['x'], p['y']], actual=[q['x'], q['y']]))
    return dict(game=a['game'], replay_sha256=a['replay_sha256'], active_spell_motion_frames=dict(counts),
                frequent_movement_lengths=dict(modes.most_common(16)), other_examples=unexplained,
                note='倍率由实测增量分类，多档位移相同时沿用上次匹配的倍率。宿主运行时只读取实际自机的已知倍率。')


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
