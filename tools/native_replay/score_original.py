"""把原版整关输入与同期弹场交给按压计分库。只复测原操作，不调用避弹规划。"""
import argparse
import ctypes as c
from itertools import groupby
import json
import math
import os
from pathlib import Path
import sys

import numpy as np

from check_motion import observed_rates
from compare_fields import LEVEL, field_index, load_frames, observations

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'threat_v2'))
from score_windows_catalogue import SCHEMAS, measure


def contact_matters(game, state):
    # 妖妖梦森罗结界碰弹会破裂。其余受保护帧保留观测，按键试验不计接触。
    return state == (1 if game == 10 else 0) or (game == 7 and state == 4)


def motion_rates(rows, level, lib):
    out = (c.c_double * 2)()
    for p, q, rate in zip(rows, rows[1:], observed_rates(rows, level, lib)):
        if rate is not None:
            yield rate
        elif math.hypot(p['x']-q['x'], p['y']-q['y']) < 1e-5:
            yield 0.
        else:
            # 关末可能仍按着低速键，实际位移却已恢复高速。只接受可核验的档位。
            key = q['input']
            lib.refuge_motion_sample(level, 1., p['x'], p['y'], key & ~4, out)
            if not key & 4 or math.hypot(out[0]-q['x'], out[1]-q['y']) > 1e-4:
                raise ValueError(f"无法复现第 {q['counter']} 帧的位移")
            yield {29: 2., 30: 2., 32: 2.5, 33: 2.25}[level]
    yield 0.  # 末帧没有下一次输入


def score_stage(lib, game, rows, field, dest):
    level = LEVEL[game]
    lib.beginStage(level)
    for t, (obs, rate) in enumerate(zip(field, motion_rates(rows, level, lib), strict=True)):
        p = rows[t]
        # t 到 t+1 的输入记在 t+1 的回放行。末帧只作终点。
        key = rows[min(t+1, len(rows)-1)]['input']
        obs = np.ascontiguousarray(obs, dtype='f8')
        lib.scoreFrame(p['x'], p['y'], key, rate, contact_matters(game, p['state']),
                       obs.ctypes.data, len(obs))
    lib.finishStage(os.fsencode(dest))
    widths = {'difficulty': 17, 'vision': 8, 'motor': 13, 'actions': 99, 'reading': 27}
    values = np.column_stack([np.fromfile(f'{dest}.{name}.f32', '<f4').reshape(len(rows), size)
                              for name, size in widths.items()])
    assert values.shape[1] == len(SCHEMAS[8])
    return values


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', type=Path)
    parser.add_argument('--library', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--stage', type=int)
    args = parser.parse_args()
    game = json.loads((args.capture/'native-run.json').read_text())['game']
    rows, _ = load_frames(args.capture/'native-replay.tsv', game)
    table, raw, offset, matched = field_index(args.capture, rows)
    lib = c.CDLL(str(args.library.resolve()))
    lib.beginStage.argtypes = [c.c_int]
    lib.scoreFrame.argtypes = [c.c_double, c.c_double, c.c_int, c.c_double, c.c_int, c.c_void_p, c.c_int]
    lib.finishStage.argtypes = [c.c_char_p]
    lib.beginStage.restype = lib.scoreFrame.restype = lib.finishStage.restype = None
    args.out.mkdir(parents=True, exist_ok=True)
    if args.stage is not None and not any(row['stage']==args.stage for row in rows):
        parser.error('录像中没有该关')
    for stage, group in groupby(range(len(rows)), key=lambda j: rows[j]['stage']):
        if args.stage is not None and stage != args.stage:
            continue
        indices = list(group)
        trace = rows[indices[0]:indices[-1]+1]
        field = observations(game, table, raw, offset, matched[indices], trace=trace)
        dest = args.out/str(stage)
        values = score_stage(lib, game, trace, field, dest)
        first = trace[0]['counter']
        np.savez_compressed(dest.with_suffix('.npz'), schema=8, first=first, values=values)
        print(stage, first, len(values), measure(values, 0, len(values))['score'], flush=True)


if __name__ == '__main__':
    main()
