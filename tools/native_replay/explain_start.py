"""在人类实测轨迹上查询安全区。只读与完整对照相同的弹场，丢弃模拟按键。"""

import argparse
import ctypes
import json
import os
from pathlib import Path

import numpy as np
from analyze import digest, load_frames
from compare_fields import LEVEL, field_index, field_rows, library, movement, sections


def measure(game, trace, folder, probe, comparison, keys):
    os.environ["BOSSRUSH_REFUGE_MARGIN"] = "1"
    lib, ptr = library(probe)
    lib.replay_stay_limit.argtypes = [ctypes.c_double, ctypes.c_double]
    lib.replay_reference_step.argtypes = [ctypes.c_double, ctypes.c_double, ptr, ctypes.c_int]
    lib.replay_stay_limit.restype = lib.replay_reference_step.restype = ctypes.c_int
    table, raw, offset, matched = field_index(folder, trace)
    output = []
    for begin, end, (stage, spell) in sections(trace):
        points = trace[begin:end]
        key = f"{stage}-{points[0]['counter']}"
        if key not in keys:
            continue
        with np.load(comparison / (key + ".npz")) as pair:
            rep, ai, ok, actual = (pair[k] for k in ("ref", "ai", "ok", "pressure"))
        if len(rep) != len(points) or not np.allclose(
            rep, table[matched[begin:end], 3:5], rtol=0, atol=0.00005
        ):
            raise ValueError(f"{key} 原版轨迹与对照不一致")
        frames, _ = field_rows(game, table, raw, offset, matched[begin:end], spell)
        lib.refuge_reset(LEVEL[game])
        lib.refuge_host_float_storage(0)
        lib.refuge_configure_capture(0, 208)
        _, starts = movement(rep)
        _, other = movement(ai)
        onset = set(starts)
        threats = set(actual)
        idle = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rep, axis=0), axis=1) > 0.01)]
        unsafe = np.r_[0, np.cumsum(~ok)]
        stream = 0
        groups = {
            k: dict(n=0, predicted=0, aimed=0, matched=0, short=0)
            for k in ("would_hit", "other_start", "held")
        }
        for t, rows in enumerate(frames):
            aimed = lib.replay_reference_step(*rep[t], rows.ctypes.data_as(ptr), len(rows))
            stream += aimed
            if t < 14 or t + 30 >= len(rep) or unsafe[t + 31] != unsafe[t]:
                continue
            if t in onset:
                group = groups["would_hit" if t in threats else "other_start"]
            elif t % 30 == 0 and idle[t + 30] == idle[t]:
                group = groups["held"]
            else:
                continue
            limit = lib.replay_stay_limit(*rep[t])
            if limit < 0:
                raise RuntimeError("未找到锁定前观测")
            group["n"] += 1
            group["aimed"] += aimed
            group["predicted"] += int(limit < 30)
            group["short"] += int(limit < 12)
            group["matched"] += int(np.any(np.abs(other - t) <= 12))
        output.append(dict(key=key, stage=stage, spell=spell, frames=len(frames), stream=stream, **groups))
        print(key, spell, stream, groups["would_hit"]["n"], flush=True)
        del frames
    return output


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder", type=Path)
    p.add_argument("comparison", type=Path)
    p.add_argument("probe", type=Path)
    a = p.parse_args()
    manifest = json.loads((a.comparison / "comparison.json").read_text())
    recorded = json.loads((a.folder / "native-run.json").read_text())
    if recorded["replay_sha256"] != manifest["replay"]:
        raise ValueError("录像指纹不一致")
    game = manifest["game"]
    trace, _ = load_frames(a.folder / "native-replay.tsv", game)
    keys = {f"{r['stage']}-{r['first']}" for r in manifest["sections"]}
    values = measure(game, trace, a.folder, a.probe, a.comparison, keys)
    if len(values) != len(manifest["sections"]):
        raise ValueError("对照分段与原版录像不一致")
    (a.comparison / "start.json").write_text(
        json.dumps(
            dict(replay=manifest["replay"], probe=digest(a.probe), sections=values),
            ensure_ascii=False,
            indent=2,
        )
        + "\n"
    )
