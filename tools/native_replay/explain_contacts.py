"""按连续接触的首帧核对来弹何时可见，不把连续擦到同一列弹计成多次决策。"""

import argparse
import json
from collections import Counter
from pathlib import Path

import numpy as np
from analyze import load_frames
from compare_fields import field_index, field_rows, sections


def onset_history(frames, hits):
    """F 的最后可用观测是 F-13，同一弹连续可见两帧后才能观测速度。"""
    last = -2
    for row in hits:
        t = int(row[0])
        if t <= last or t >= len(frames):
            raise ValueError("接触帧不在片段内或时间顺序异常")
        first = t != last + 1
        last = t
        if not first:
            continue
        obj, part, shape = row[5:8]
        history = []
        for u in range(t, max(t - 15, -1), -1):
            data = frames[u]
            seen = data[(data[:, 1] == obj) & (data[:, 2] == part) & (data[:, 3] == shape)]
            if not len(seen):
                break
            if len(seen) != 1:
                raise ValueError("同一对象分部有多份几何")
            history.append(seen[0])
        if (
            not history
            or not history[0][11]
            or not np.allclose(history[0][4:6], row[8:10], rtol=0, atol=1e-5)
        ):
            raise ValueError("接触物体与原弹场不符")
        kind = "bullet" if shape == 2 else "laser"
        if t < 13:
            status = "at_start"
        elif len(history) <= 13:
            status = "late"
        elif len(history) == 14:
            status = "one_frame"
        else:
            status = "tracked"
        yield dict(
            t=t,
            kind=kind,
            status=status,
            lead_capped_14=len(history) - 1,
            preview=any(not r[11] for r in history),
        )


def explain(folder, comparison):
    data = json.loads((comparison / "comparison.json").read_text())
    source = json.loads((folder / "native-run.json").read_text())
    if source["replay_sha256"] != data["replay"]:
        raise ValueError("录像指纹不一致")
    game = data["game"]
    trace, _ = load_frames(folder / "native-replay.tsv", game)
    table, raw, offset, matched = field_index(folder, trace)
    spans = {(stage, trace[b]["counter"]): (b, e) for b, e, (stage, _) in sections(trace)}
    result = []
    for item in data["sections"]:
        if not item["solver"]["contact"]:
            continue
        stage, start = item["stage"], item["first"]
        key = f"{stage}-{start}"
        b, e = spans[stage, start]
        frames, _ = field_rows(game, table, raw, offset, matched[b:e], item["spell"])
        hits = np.loadtxt(comparison / f"{key}.hit_geometry.tsv", ndmin=2)
        with np.load(comparison / f"{key}.npz") as pair:
            if not np.array_equal(hits[:, 0], pair["hits"]):
                raise ValueError(f"{key} 接触时间与对照不符")
        events = list(onset_history(frames, hits))
        if len(events) != item["solver"]["episodes"]:
            raise ValueError(f"{key} 接触段数与对照不符")
        result.extend(dict(key=key, counter=start + event["t"], **event) for event in events)
        del frames
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder", type=Path)
    p.add_argument("comparison", type=Path)
    a = p.parse_args()
    result = explain(a.folder, a.comparison)
    print(Counter((r["kind"], r["status"]) for r in result))
    (a.comparison / "contacts.json").write_text(json.dumps(result, indent=2) + "\n")
