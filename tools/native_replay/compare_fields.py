"""在原样回放的固定弹场上运行同一份计分库。比较只在按键提交后进行。"""

import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
from typing import NamedTuple

import numpy as np
from analyze import audit, load_frames

LEVEL = {6: 30, 7: 32, 8: 29, 10: 33}


def sections(trace):
    """开关卡、换符和道中分段，接管时只取起点，不逐帧校正轨迹。"""
    last = None
    begin = 0
    for index, frame in enumerate(trace):
        label = (frame["stage"], frame["spell"] if frame["flags"] & 1 else None)
        if label != last:
            if last is not None:
                yield begin, index, last
            last, begin = label, index
    if last is not None:
        yield begin, len(trace), last


def field_index(folder, trace):
    table = np.loadtxt(folder / "native-scene-frames.tsv", skiprows=1, ndmin=2)
    if table.shape[1] != 7 or not np.isfinite(table).all() or (table[:, 2] < 0).any():
        raise ValueError("弹场帧目录列或记录数不合法")
    raw = np.memmap(folder / "native-scene.f64", mode="r", dtype="<f8")
    offset = np.r_[0, np.cumsum(4 + 20 * table[:, 2].astype("int64"))]
    if offset[-1] != len(raw):
        raise ValueError("文件长度与帧目录不一致")
    headers = raw[offset[:-1, None] + np.arange(4)]
    if not np.allclose(headers, table[:, [1, 3, 4, 2]], rtol=0, atol=1e-5):
        raise ValueError("弹场头与目录不同步")
    index = {(int(s), int(t)): i for i, (s, t) in enumerate(table[:, :2])}
    if len(table) != len(trace) or len(index) != len(table):
        raise ValueError("全程弹场存在缺帧、额外帧或重复帧")
    matched = np.array([index[f["stage"], f["counter"]] for f in trace])
    positions = np.array([(f["x"], f["y"]) for f in trace])
    if np.any(np.diff(matched) <= 0) or not np.allclose(table[matched, 3:5], positions, rtol=0, atol=5e-5):
        raise ValueError("原版弹场与按键日志位置不一致")
    return table, raw, offset, matched


class DriftWindow(NamedTuple):
    stop: int
    resume: int
    speed: float
    hidden: bool


def pause_window(game, stage, spell, elapsed):
    """旧版原作采集缺少停判时钟，按来源脚本补回可知的两个事件，不读后续弹场。"""
    if (game, stage) != (8, 5):
        return None
    if spell == 107:
        # Sub66 的两组 ex12 共用同一时钟，t=540 回卷并在同帧执行 t=340。
        stop, resume, period = 340, 440, 200
    elif spell == 115:
        # Sub75 的 ex14 在 t=140 停判、220 显形、240 恢复。t=300 回卷到 90。
        stop, resume, period = 140, 240, 210
    else:
        return None
    cycle = max(0, 1 + (elapsed - resume) // period)
    left = max(0, stop + cycle * period - elapsed)
    wait = resume + cycle * period - elapsed
    if spell == 115:
        return DriftWindow(left, wait, .3, not left and wait > 20)
    return left, wait


def drift_rows(r, previous, half, window):
    """Sub75 只有主环参与 ex14。使魔弹半宽为 3，保持自己的判定与运动。"""
    ring = ((r[:, 3] == 2) & (r[:, 12] == 0) &
            np.all(r[:, 6:8] == np.asarray(half) + 2, axis=1))
    if window.stop:
        r[ring & (r[:, 11] == 1) & (r[:, 16] == 1), 16] = -window.speed
    elif len(previous):
        # 透明时原版不输出对象。只从停判前已经看见的同向速度逐帧推移。
        saved = previous[(previous[:, 17] == 20) & (previous[:, 16] == -window.speed) &
                         (previous[:, 19] == window.resume + 1)]
        speed = np.linalg.norm(saved[:, 14:16], axis=1)
        saved = saved[speed > 0]
        saved[:, 4:6] += saved[:, 14:16] * (window.speed / speed[speed > 0])[:, None]
        # full_field.hpp 每次从透明恢复会增加一代编号。只在同槽、同位置且仍
        # 无判定时接回速度，显形后的坐标一律采用本帧实测值。
        idx = np.flatnonzero(ring & (r[:, 11] == 0))
        stride = 1536 + 256
        _, i, j = np.intersect1d(r[idx, 1] % stride, saved[:, 1] % stride, return_indices=True)
        same = ((np.linalg.norm(r[idx[i], 4:6] - saved[j, 4:6], axis=1) < .05) &
                np.isin(r[idx[i], 1] - saved[j, 1], [0, stride]))
        r[idx, 14:17] = 0
        r[idx[i[same]], 14:17] = saved[j[same], 14:17]
        if window.hidden:
            # 已有实测对象或原槽被复用时，不再补行。
            saved = saved[~np.isin(saved[:, 1] % stride, r[:, 1] % stride)]
            saved[:, 11] = 0
            saved[:, 18:20] = window[:2]
    affected = ring & (r[:, 11] == int(window.stop > 0))
    r[affected, 17] = 20
    r[affected, 18:20] = window[:2]
    if window.hidden and len(previous):
        return np.vstack((r, saved))
    return r


def observe(raw, previous, game, half, pause=None):
    """移植求解器使用合并判定。删去未提供给求解器的调试字段及对象内部速度。"""
    attack = raw[(raw[:, 12] == 0) | (raw[:, 12] == 1) | (raw[:, 12] == 3)]
    if game == 10:
        # 风神录普通弹状态 2 为可见发射动画，状态 3 为消弹动画。
        # 消弹残影不能作为下一波的预警。
        attack = attack[(attack[:, 3] != 2) | (attack[:, 11] == 1) | (attack[:, 9] == 2)]
    if not np.all(np.isin(attack[:, 3], [2, 3])) or not np.isfinite(attack).all():
        raise ValueError("未适配的攻击几何")
    r = attack.copy()
    bullet = r[:, 3] == 2
    # 已落位的光源给出最大半长与每帧增加的半长。转换为点亮帧的
    # 判定半长和中心偏移，只有判定尺寸叠加自机框，发射点保持原位。
    emitter = (~bullet) & (r[:, 12] == 3) & (r[:, 17] == 13)
    r[emitter, 6] = r[emitter, 15] = r[emitter, 14]
    r[:, 6:8] += half
    r[~bullet, 3] = 11
    r[bullet, 17] = 4
    if game == 10:
        # 风神录的光束行旧版保留原方向，未登记预警或收束倒计时。
        r[~bullet, 17] = 0
    r[bullet, 14:17] = 0
    if len(previous) and len(r):
        # 同一弹跨两帧连续出现才可获得速度。每个编号在同一帧至多出现一次。
        idx = np.flatnonzero(bullet)
        now = r[idx, 1].astype(np.int64)
        old = previous[:, 1].astype(np.int64)
        _, a, b = np.intersect1d(now, old, assume_unique=True, return_indices=True)
        rows = idx[a]
        v = r[rows, 4:6] - previous[b, 4:6]
        valid = np.max(np.abs(v), axis=1) <= 32
        r[rows[valid], 14:16] = v[valid]
        r[rows[valid], 16] = 1
        if pause and pause[0] == 0 and not isinstance(pause, DriftWindow):
            # 只继承同一弹连续可见的实测速度。横移从相邻位置算，不能拿它当解停速度。
            r[bullet & (r[:, 11] == 0), 14:17] = 0
            prior = previous[b]
            normal = (prior[:, 11] == 1) & (prior[:, 16] == 1)
            remembered = (prior[:, 17] == 20) & (prior[:, 16] == 2)
            known = valid & (r[rows, 11] == 0) & (normal | remembered)
            r[rows[known], 14:16] = prior[known, 14:16]
            r[rows[known], 16] = 2
    if isinstance(pause, DriftWindow):
        return drift_rows(r, previous, half, pause)
    if pause:
        affected = bullet & (r[:, 11] == int(pause[0] > 0))
        r[affected, 17] += 16
        r[affected, 18:20] = pause
    return r


def overlap(r, xy):
    """实测时刻的轴对齐弹框或已转向光束。返回逐点是否重叠。"""
    result = np.zeros(len(xy), dtype=bool)
    for row in r:
        x, y = (xy - row[4:6]).T
        if row[3] == 11:
            angle = np.deg2rad(row[8])
            c, s = np.cos(angle), np.sin(angle)
            x, y = c * x + s * y, c * y - s * x
        result |= (abs(x) <= row[6]) & (abs(y) <= row[7])
    return result


def movement(xy):
    step = np.diff(xy, axis=0)
    moving = np.linalg.norm(step, axis=1) > 0.01
    starts = np.flatnonzero(moving & ~np.r_[False, moving[:-1]]) if len(moving) else np.array([], int)
    sign = np.sign(step[abs(step[:, 0]) > 0.01, 0])
    return dict(
        distance=round(float(np.linalg.norm(step, axis=1).sum()), 3),
        dx=round(float(abs(step[:, 0]).sum()), 3),
        dy=round(float(abs(step[:, 1]).sum()), 3),
        moving=int(moving.sum()),
        turns=int((np.diff(sign) != 0).sum()),
        starts=len(starts),
        near_edge=int((abs(xy[:, 0]) > 164).sum()),
    ), starts


def evaluate(geometry, xy, vulnerable):
    """反事实仅用于事后归因。保持起步前位置，在原录像后续弹场是否会触弹。"""
    info, starts = movement(xy)
    ok = np.r_[0, np.cumsum(~vulnerable)]
    starts = starts[starts + 30 < len(xy)]
    starts = starts[ok[starts + 31] == ok[starts]]
    threatened = np.zeros(len(starts), bool)
    contact = np.zeros(len(xy), bool)
    for t, r in enumerate(geometry):
        if not len(r):
            continue
        i, j = np.searchsorted(starts, [t - 30, t])
        ix = np.r_[t, starts[i:j]]
        points = xy[ix]
        mid = (points.max(0) + points.min(0)) * 0.5
        bounds = np.max(abs(points - mid), axis=0)
        radius = r[:, 6] + r[:, 7]
        close = (abs(r[:, 4] - mid[0]) <= radius + bounds[0]) & (abs(r[:, 5] - mid[1]) <= radius + bounds[1])
        if close.any():
            hits = overlap(r[close], points)
            contact[t] = hits[0]
            threatened[i:j] |= hits[1:]
    contact &= vulnerable
    info.update(
        contact=int(contact.sum()),
        episodes=int((contact & ~np.r_[False, contact[:-1]]).sum()),
        tested=len(starts),
        pressure=int(threatened.sum()),
    )
    return info, np.flatnonzero(contact), starts[threatened]


def library(path):
    lib = ctypes.CDLL(str(path.resolve()))
    ptr = ctypes.POINTER(ctypes.c_double)
    for api in (
        lib.refuge_reset,
        lib.refuge_host_float_storage,
        lib.refuge_configure_capture,
        lib.refuge_observe,
        lib.refuge_step,
        lib.refuge_finish,
    ):
        api.restype = None
    lib.refuge_reset.argtypes = [ctypes.c_int]
    lib.refuge_host_float_storage.argtypes = [ctypes.c_int]
    lib.refuge_configure_capture.argtypes = [ctypes.c_int, ctypes.c_double]
    lib.refuge_observe.argtypes = [ptr, ctypes.c_int]
    lib.refuge_step.argtypes = [ctypes.c_double, ctypes.c_double, ptr]
    lib.refuge_finish.argtypes = [ctypes.c_char_p]
    return lib, ptr


def solve(lib, ptr, level, start, frames, dest):
    lib.refuge_reset(level)
    lib.refuge_host_float_storage(0)
    lib.refuge_configure_capture(0, 208)
    pos = np.empty((len(frames) + 1, 2))
    pos[0] = start
    out = (ctypes.c_double * 2)()
    for t, r in enumerate(frames):
        lib.refuge_observe(r.ctypes.data_as(ptr), len(r))
        lib.refuge_step(*pos[t], out)
        pos[t + 1] = out
    lib.refuge_finish(os.fsencode(dest))
    meta = json.loads(dest.with_suffix(".refuge.json").read_text())
    if meta["frames"] != len(frames) or meta["illegal_motion_frames"]:
        raise ValueError(f"{dest} 输入没有逐帧对齐")
    return pos[:-1], meta


def observations(game, table, raw, offset, indices, spell=None, *, trace=None):
    """按一关或一个连续片段顺序输出观测。整关计分时换卡只重置事件时钟。"""
    previous, beams, first = [], {}, 0
    for t, ix in enumerate(indices):
        part = raw[offset[ix] + 4 : offset[ix + 1]].reshape(-1, 20)
        half = table[ix, 5:7]
        if np.any(half < 0) or np.any(half > 6):
            raise ValueError((int(table[ix, 0]), ix, half))
        if trace is not None:
            row = trace[t]
            current = row["spell"] if row["flags"] & 1 else None
            if current != spell:
                first, spell = t, current
        obs = observe(part, previous, game, half, pause_window(game, table[ix, 0], spell, t-first))
        obs[:, 0] = t
        if game == 10:
            for a in obs[obs[:, 3] == 11, 1]:
                beams.setdefault(a, -len(beams) - 1)
            for row in np.flatnonzero(obs[:, 3] == 11):
                obs[row, 1] = beams[obs[row, 1]]
        # 显形但未激活的普通弹也有可见位移，只影响未来安全区。
        previous = obs[obs[:, 3] == 2]
        yield obs


def field_rows(game, table, raw, offset, indices, spell=None):
    frames = list(observations(game, table, raw, offset, indices, spell))
    return frames, [obs[obs[:, 11] == 1] for obs in frames]


def bench(game, folder, trace, libpath, out, stages=None):
    os.environ["BOSSRUSH_REFUGE_MARGIN"] = "1"
    lib, ptr = library(libpath)
    table, raw, offset, matched = field_index(folder, trace)
    out.mkdir(parents=True, exist_ok=True)
    result = []
    for begin, end, (stage, spell) in sections(trace):
        if stages and stage not in stages:
            continue
        points = trace[begin:end]
        rep = np.array([[f["x"], f["y"]] for f in points])
        ok = np.array([f["state"] == (1 if game == 10 else 0) for f in points])
        frames, geometry = field_rows(game, table, raw, offset, matched[begin:end], spell)
        dest = out / f"{stage}-{points[0]['counter']}"
        ai, meta = solve(lib, ptr, LEVEL[game], rep[0], frames, dest)
        ref, rep_hits, pressure = evaluate(geometry, rep, ok)
        actual, hits, forced = evaluate(geometry, ai, np.ones(end - begin, bool))
        physical = np.fromfile(dest.with_suffix(".difficulty.f32"), "<f4").reshape(-1, 17)
        if not np.array_equal(hits, np.flatnonzero(physical[:, 13])) or len(hits) != meta["collision_frames"]:
            raise ValueError((dest, len(hits), meta["collision_frames"]))
        # 在原版起步的前后 12 帧中，统计求解器是否也在移动，不要求同向。
        run = np.flatnonzero(np.linalg.norm(np.diff(ai, axis=0), axis=1) > 0.01)
        ref["matched"] = int(sum(np.any(abs(run - t) <= 12) for t in pressure))
        result.append(
            dict(
                stage=stage,
                spell=spell,
                first=points[0]["counter"],
                last=points[-1]["counter"],
                frames=end - begin,
                immune=int((~ok).sum()),
                rep=ref,
                solver=actual,
                streams=meta["stream_updates"],
                incomplete=meta["incomplete_plans"],
                planner=meta["route_planner"],
            )
        )
        np.savez_compressed(
            dest.with_suffix(".npz"),
            ref=rep,
            ai=ai,
            hits=hits,
            ref_hits=rep_hits,
            pressure=pressure,
            forced=forced,
            ok=ok,
        )
        print(
            stage,
            spell,
            points[0]["counter"],
            end - begin,
            ref["contact"],
            actual["contact"],
            meta["stream_updates"],
            flush=True,
        )
        del geometry, frames
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("replay", type=Path)
    p.add_argument("folder", type=Path)
    p.add_argument("library", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--names", type=Path)
    p.add_argument("--stages", nargs="+", type=int)
    a = p.parse_args()
    provenance = json.loads((a.folder / "native-run.json").read_text())
    if not provenance.get("full_scene") or "control_range" in provenance:
        p.error("仅接受从开头原样播放的全程弹场")
    checked = audit(a.replay, a.folder, a.names)
    if checked["replay_sha256"] != provenance["replay_sha256"]:
        p.error("原版录像指纹与采集清单不一致")
    game = checked["game"]
    trace, _ = load_frames(a.folder / "native-replay.tsv", game)
    if a.stages and not set(a.stages).issubset({r["stage"] for r in trace}):
        p.error("录像中没有指定关卡")
    data = bench(game, a.folder, trace, a.library, a.out, a.stages)
    result = dict(
        game=game,
        replay=checked["replay_sha256"],
        library=hashlib.sha256(a.library.read_bytes()).hexdigest(),
        sections=data,
    )
    (a.out / "comparison.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
