#!/usr/bin/env python3
"""按 v12 闭环走位与弹场记录离线估计机控、视野和综合难度。"""
import argparse
import csv
import gzip
import json
from pathlib import Path
import struct

import numpy as np

HERE = Path(__file__).resolve().parent
KEYS = (2900048, 3000005, 3300015, 3300001, 3300013, 2900043, 3300003)
SEEDS = range(20260916, 20260923)
# 只对发弹节奏随时间提高的两张卡找平台。分块长度由发弹周期确定。
BLOCK = {3300015: 30, 3300001: 150}
MOTION = 'switch short brake need err1 err2'.split()
VISION = 'split miss12 far12 outside12 miss24 far24 outside24'.split()
FIELDS = MOTION + VISION + ['hit']
# 对应 Difficulty::Vision。旧的 14 列测量和已归档的得分仍可原样复算。
SAFETY_FIELDS = 'incoming close12 close24 wait12 wait24 initial_exits read12 read24'.split()
# 与机控早晚切键试验的 12 帧判定时段一致。
ADJUSTMENT_FRAMES = 12


def compact(run, scene, dest):
    """从独立运行的 <编号>.commands.tsv 和 BOSSRUSH_REFUGE_OBSERVATIONS 文件提取样本。"""
    cmd = np.loadtxt(run, skiprows=1)
    rows, offsets, lasers, count = [], [0], [], []
    with gzip.open(scene, 'rb') as f:
        for i, item in enumerate(cmd):
            t, x, y, n = struct.unpack('<4d', f.read(32))
            if i != t or item[0] != i or max(abs(x-item[3]), abs(y-item[4])) > .001:
                raise ValueError(f'F{i} 指令与弹场不符')
            r = np.frombuffer(f.read(int(n)*160), '<f8').reshape(int(n), 20)
            b = r[(r[:, 12] == 0) & (r[:, 11] == 1)]
            z = r[(r[:, 3] == 3) & (r[:, 11] == 1)]
            if np.any(b[:, 3] != 2) or np.any(b[:, 8]) or np.any(z[:, [6, 14]]):
                raise ValueError('只支持这七张卡使用的轴对齐普通弹与等宽直线激光')
            on = b[(abs(b[:, 4]) <= 192) & (abs(b[:, 5]) <= 224)]
            count.append([len(on)])
            c = b[(abs(b[:, 4]-x) <= 180) & (abs(b[:, 5]-y) <= 180)]
            rows.append(c[:, [1, 4, 5, 6, 7, 14, 15]].astype('f4'))
            offsets.append(offsets[-1]+len(c))
            lasers.extend(z[:, [0, 1, 4, 5, 6, 7, 8, 14, 15, 16, 17]].tolist())
        if f.read(1):
            raise ValueError('观测文件存在多余帧')
    np.savez(dest, cmd=cmd, b=np.concatenate(rows), off=offsets, ls=lasers, count=count)


def stable_start(counts, block):
    # 不用走位、碰撞或分数选择起点。舍去宿主多出的三个结束帧。
    counts = np.mean(counts, axis=0)[:-3]
    reference = counts[2*len(counts)//3:].mean()
    levels = counts.reshape(-1, block).mean(axis=1)
    steady = abs(levels/reference - 1) <= .01
    return int(np.flatnonzero(steady[:-1] & steady[1:])[0]) * block


def gap(a, ticks, pos):
    """按原弹场复核同一组控制误差，形状取自 refuge_kernel.cpp。"""
    out = np.full(pos.shape[:-1], 500.)
    b, off, ls = a['b'], a['off'], a['ls']
    for i, t in enumerate(ticks):
        z = b[off[t]:off[t+1]]
        if len(z):
            x = abs(pos[i, :, 0, None]-z[:, 1])-z[:, 3]
            y = abs(pos[i, :, 1, None]-z[:, 2])-z[:, 4]
            out[i] = np.maximum(x, y).min(axis=1)
    if len(ls):
        first = np.searchsorted(ls[:, 0], ticks)
        last = np.searchsorted(ls[:, 0], ticks, side='right')
        for i in np.flatnonzero(last > first):
            z = ls[first[i]:last[i]]
            c, s = np.cos(np.deg2rad(z[:, 6])), np.sin(np.deg2rad(z[:, 6]))
            dx, dy = pos[i, :, 0, None]-z[:, 2], pos[i, :, 1, None]-z[:, 3]
            u, v = dx*c+dy*s, dy*c-dx*s
            d = np.maximum(abs(v)-z[:, 8]/2, np.maximum(-u, u-z[:, 5]))
            out[i] = np.minimum(out[i], d.min(axis=1))
    return out


def motor(a, top):
    cmd = a['cmd']
    p = cmd[:, 3:5]
    key = cmd[:, 7].astype(int)
    key = np.where(key & 240, key & 244, 0)
    fast = (key != 0) & ((key & 4) == 0)
    direction = np.column_stack([((key & 128)>0)*1-((key & 64)>0),
                                 ((key & 16)>0)*1-((key & 32)>0)])
    rate = np.where(key & 4, 2., 4.5 if top == 192 else 4.)
    speed = rate / np.maximum(1, np.linalg.norm(direction, axis=1))
    if top == 192:
        speed = np.trunc(speed*100)/100
    v = direction*speed[:, None]

    def limit(z):
        return np.clip(z, [-184, -208], [184, top])

    if np.max(abs(limit(p+v)-cmd[:, 5:7])) > .001:
        raise ValueError('自机位移与指令不符')
    idx = np.flatnonzero(key[1:] != key[:-1])+1
    n = len(p)
    pre, post = idx-np.r_[0, idx[:-1]], np.r_[idx[1:], n]-idx
    result = np.zeros((n, len(MOTION)))
    if not len(idx):
        return result
    result[idx, 0] = 1
    result[idx, 1] = (key[idx] != 0) & (post <= 3)
    result[idx, 2] = fast[idx-1] & ~fast[idx]
    # 四条早晚切键轨迹、沿用旧键、停下、基准。保持其余按键和本局弹场不变。
    ns = np.arange(-2, 18)
    ticks = np.clip(idx[:, None]+ns, 0, n-1)
    moves = np.repeat(v[ticks, None, :], 7, axis=2)
    for j, delta in enumerate((-1, 1, -2, 2)):
        if delta > 0:
            use = (ns >= 0) & (ns < np.minimum(delta, post)[:, None])
            source = idx-1
        else:
            use = (ns < 0) & (ns >= -np.minimum(-delta, pre)[:, None])
            source = idx
        moves[:, :, j] = np.where(use[:, :, None], v[source, None], moves[:, :, j])
    moves[:, 2:, 4] = v[idx-1, None]
    moves[:, 2:, 5] = 0
    outside = (idx[:, None]+ns < 0) | (idx[:, None]+ns >= n-1)
    moves[outside] = 0
    pos = np.repeat(p[ticks[:, 0], None], 7, axis=1)
    trial = []
    for step in moves[:, :-1].transpose(1, 0, 2, 3):
        pos = limit(pos+step)
        trial.append(pos)
    test = np.stack(trial, axis=1).reshape(-1, 7, 2)
    q = gap(a, ticks[:, 1:].ravel(), test).reshape(len(idx), -1, 7)
    # 不把基准轨迹本身的贴弹或碰撞，重复记在所有扰动名下。
    risky = (q[:, :, :6] <= 2) & (q[:, :, :6] < q[:, :, 6, None]-.001)
    result[idx, 3] = risky[:, 2:, 4:6].any(axis=1).mean(axis=1)
    result[idx, 4:6] = risky[:, :14, :4].any(axis=1).reshape(-1, 2, 2).mean(axis=2)
    return result


def vision(a, top):
    """以实际落点为中心，离线比较两个时距的旧判断和当前安全区。"""
    p = a['cmd'][:, 3:5]
    b, off, ls = a['b'], a['off'], a['ls']
    axis = np.arange(-24, 25, 6)
    grid = np.array(np.meshgrid(axis, axis)).reshape(2, -1)
    weights = 1 / (1 + (np.linalg.norm(grid, axis=0)/16)**2)

    def frame(t):
        return b[off[t]:off[t+1]]

    def lasers(t):
        return ls[np.searchsorted(ls[:, 0], t):np.searchsorted(ls[:, 0], t+1)]

    def marks(z, x, y):
        return ((abs(x-z[:, 1, None]) <= z[:, 3, None]+3) &
                (abs(y-z[:, 2, None]) <= z[:, 4, None]+3))

    def beam(z, x, y):
        theta = np.deg2rad(z[:, 6, None])
        c, s = np.cos(theta), np.sin(theta)
        dx, dy = x-z[:, 2, None], y-z[:, 3, None]
        u, v = dx*c+dy*s, dy*c-dx*s
        return ((u >= -3) & (u <= z[:, 5, None]+3) & (abs(v) <= z[:, 8, None]/2+3)).any(axis=0)

    result = []
    for t in range(0, len(p), 3):
        x, y = p[t, :, None]+grid
        w = weights*((abs(x) <= 184) & (y >= -208) & (y <= top))
        w /= w.sum()
        now = frame(t)
        now = now[np.max(abs(now[:, 1:3]-p[t])-now[:, 3:5], axis=1) <= 28]
        blocked = marks(now, x, y)
        hazard = blocked.any(axis=0)
        if len(ls):
            hazard |= beam(lasers(t), x, y)
        # 每格只分配一次权重。平行弹群不因颗数多而增加方向分歧。
        shares = blocked @ (w / np.maximum(1, blocked.sum(axis=0)))
        vel = now[:, 5:7]
        speed = np.linalg.norm(vel, axis=1)
        unit = np.column_stack((vel/np.maximum(.001, speed[:, None]), speed < .001))
        split = 0.
        if shares.sum() > 0:
            split = np.sqrt(max(0., 1-np.linalg.norm(shares @ unit)/shares.sum()))
        row = [min(split, np.sqrt(1-np.cos(np.pi/6)))]
        for lead in (12, 24):
            first = max(0, t-lead)
            old = frame(first)
            forecast = old.copy()
            forecast[:, 1:3] += old[:, 5:7]*(t-first)
            local = np.max(abs(forecast[:, 1:3]-p[t])-forecast[:, 3:5], axis=1) <= 28
            predicted = marks(forecast[local], x, y).any(axis=0)
            if len(ls):
                z, before = lasers(first).copy(), lasers(max(0, first-1))
                for line in z:
                    prev = before[before[:, 1] == line[1]]
                    if len(prev):
                        line[2:4] += (line[2:4]-prev[0, 2:4])*(t-first)
                        line[6] += (line[6]-prev[0, 6])*(t-first)
                predicted |= beam(z, x, y)
            # 同一枚弹在旧时刻距自机超过 40 像素才算远处来弹。未激活时不猜其来源。
            outside = np.zeros(len(now), bool)
            if len(now) and len(old):
                match = now[:, 0, None] == old[:, 0]
                past = old[np.argmax(match, axis=1)]
                dist = np.linalg.norm(np.maximum(0, abs(past[:, 1:3]-p[first])-past[:, 3:5]), axis=1)
                outside = match.any(axis=1) & (dist > 40)
            far = blocked[outside].any(axis=0) & ~blocked[~outside].any(axis=0)
            row.extend([w @ (hazard & ~predicted), w @ far, w @ (far & ~predicted)])
        result.append(row)
    return np.repeat(result, 3, axis=0)[:len(p)]


def extract(source, dest):
    """输入每组的 <种子>-<编号>.npz。只保存相对小的逐帧测量值。"""
    samples = {}
    for key in KEYS:
        paths = [source / f'{seed}-{key}.npz' for seed in SEEDS]
        counts = []
        for path in paths:
            with np.load(path) as data:
                counts.append(data['count'][:, 0])
        start = stable_start(counts, BLOCK[key]) if key in BLOCK else 0
        samples[f'start_{key}'] = start
        samples[f'count_{key}'] = np.array(counts, dtype='i2')
        for seed, path in zip(SEEDS, paths):
            with np.load(path) as data:
                a = {name: data[name] for name in ('cmd', 'b', 'off', 'ls')}
            off = a['off'][start:]
            a['b'] = a['b'][off[0]:]
            a['off'] = off-off[0]
            a['cmd'] = a['cmd'][start:]
            if len(a['ls']):
                a['ls'] = a['ls'][a['ls'][:, 0] >= start]
                a['ls'][:, 0] -= start
            top = 192 if key//100000 == 33 else 208
            hits = gap(a, np.arange(len(a['cmd'])), a['cmd'][:, None, 3:5])[:, 0] <= 0
            samples[f'{seed}_{key}'] = np.column_stack((motor(a, top), vision(a, top), hits)).astype('f4')
            print(key, seed, start, int(hits.sum()), flush=True)
            del a
    np.savez_compressed(dest, **samples)


NAMES = {2900048: '妹红八非', 3000005: '红色的幻想乡', 3300015: '无双风神',
         3300001: '风神之神德', 3300013: '二百十日', 2900043: '正直者之死', 3300003: '河童一非'}
SUFFIX = dict(zip(KEYS, ('Mokou8', 'Scarlet', 'Musou', 'Shintoku', 'Typhoon210', 'HonestMan', 'Nitori')))
AXES = ('机控', '视野', '综合')


def safety_sight(series, safety, *, previous=False):
    """按已走路线复核，统计截止当前帧的出口消失和判断修正。"""
    if safety.shape != (len(series), len(SAFETY_FIELDS)):
        raise ValueError('安全区测量与原始帧未对齐')
    incoming, near, later, early_stop, late_stop, _, read12, read24 = safety.astype('f8').T
    m12, f12, d12, m24, f24, d24 = series[:, 7:13].astype('f8').T
    # 漏判和远来漏判保留原权重。read 只含匀速外推漏掉、实测趋势已预见的格。
    # 同一片规律弯弹会同时覆盖许多格，读出趋势的代价按原 2% 标尺饱和。
    if previous:
        revise = (m12 + d12 + read12 + m24 + d24 + read24) / 2
    else:
        miss = (m12 + d12 + m24 + d24) / 2
        read = (read12 + read24) / 2
        revise = miss + .20 * read / (1 + read/.02)
    remote = np.minimum(1., (f12 + f24) / .10)
    deadline = early_stop + .5*late_stop
    closure = .6*near + .4*later
    # 方向分歧仅是附加读图负担。出口没有收缩且原地可停时不计，
    # 已经离开的弹仍能挡住出口，但不再按迎面来弹统计方向。
    split = incoming * np.minimum(1., closure/.25 + deadline)
    return (.60*revise/.02 + .05*remote + .20*deadline/.10 +
            .10*closure/.25 + .05*split/.06)


def adjustment_cost(switch, optional, width):
    """每窗内，未测出风险的切键至多计半次，相邻操作在 12 帧内共享这笔费用。"""
    ticks = np.flatnonzero(switch)
    starts = np.arange(len(switch) - width + 1)
    if not len(ticks):
        return np.zeros(len(starts))
    # 以前一次切键为界，按新增的反应时间计费。松开和连续点移也使用同一规则。
    gap = np.diff(ticks, prepend=ticks[0]-ADJUSTMENT_FRAMES)
    cost = .5 * optional[ticks] * np.minimum(1., gap/ADJUSTMENT_FRAMES)
    prefix = np.r_[0., np.cumsum(cost)]
    first = np.searchsorted(ticks, starts)
    end = np.searchsorted(ticks, starts + width)
    result = prefix[end] - prefix[first]
    # 窗口外的按键不能给窗内首个动作打折。保证单独复算该时段也得到相同值。
    valid = first < end
    idx = first[valid]
    result[valid] += .5 * optional[ticks[idx]] - cost[idx]
    return result


def windows(series, width=120, motor_weight=.5, revision=.6, safety=None, *, previous_safety=False):
    """先合成同一时段的两类负担，再对三条曲线分别求全段平均和峰值。"""
    switch, short, brake, need, e1, e2, split, m12, f12, d12, m24, f24, d24, _ = series.astype('f8').T
    action = switch + .5*(short+brake)
    optional = None
    if safety is None:
        revise = (m12+m24+d12+d24)/2
        remote = np.minimum(1., (f12+f24)/.10)
        sight = revision*revise/.02 + (.90-revision)*split/.06 + .10*remote
    else:
        sight = safety_sight(series, safety, previous=previous_safety)
        if not previous_safety:
            # 继续旧输入或停下只能证明稍后需要调整。只有早晚 1/2 帧就损失
            # 安全余量时才收完整操作费，其他切键按间隔计费。保留原始 need 供审计。
            optional = (e1 == 0) & (e2 == 0)
            action[optional] = 0.
            need = np.where(optional, 0., need)
    control = (action + .5*need + e1+e2) * 60/8
    sums = np.cumsum(np.vstack((np.zeros(2), np.column_stack((control, sight)))), axis=0)
    x, y = ((sums[width:]-sums[:-width])/width).T
    if optional is not None:
        x += adjustment_cost(switch, optional, width) * (60/8/width)
    power = np.vstack((x*x, y*y, motor_weight*x*x + (1-motor_weight)*y*y))
    return 100*power/(1+power)


def describe(series, start, width=120, **params):
    curve = windows(series, width, **params)
    avg = curve.mean(axis=1)
    peak = curve.max(axis=1)
    score = avg*.6 + peak*.4
    pos = curve.argmax(axis=1)
    hit = np.flatnonzero(series[:, -1])
    touch = hit[np.r_[True, np.diff(hit)>1]]+start if len(hit) else hit
    v = series.mean(axis=0, dtype='f8')
    # 每 6 帧保留一个绘图点，另保留三个最高点与最末窗口。所有统计均用逐帧窗口。
    idx = np.unique(np.r_[np.arange(0, curve.shape[1], 6), pos, curve.shape[1]-1])
    return dict(avg=avg.tolist(), peak=peak.tolist(), score=score.tolist(), pos=(pos+start).tolist(),
                onset=touch.tolist(), frames=len(hit), curve=np.column_stack((idx+start, curve[:, idx].T.round(2))).tolist(),
                rate=v[0]*60, short=v[1]*60, brake=v[2]*60, need=v[3]*60,
                precision=100*(v[4]+v[5])/(2*v[0]) if v[0] else 0,
                scatter=v[6], miss12=100*v[7], miss24=100*v[10], distant=50*(v[9]+v[12]))


def report(path):
    def median(records, field):
        return np.median(np.array([x[field] for x in records]), axis=0).tolist()

    rows = []
    with np.load(path) as samples:
        for k in KEYS:
            start = int(samples[f'start_{k}'])
            count = samples[f'count_{k}']
            batch = [samples[f'{s}_{k}'] for s in SEEDS]
            records = [describe(a, start) for a in batch]
            for a, r in zip(batch, records):
                for width in (60, 180):
                    other = describe(a, start, width)
                    r[str(width)] = {f: other[f] for f in ('avg', 'peak', 'pos', 'curve')}
            summary = {f: median(records, f) for f in ['avg', 'peak', 'score']}
            summary['q'] = np.percentile([r['score'][2] for r in records], [25, 75]).tolist()
            checks = {}
            for name, args in [('one', dict(width=60)), ('three', dict(width=180)),
                               ('motor', dict(motor_weight=.6)), ('vision', dict(motor_weight=.4)),
                               ('less', dict(revision=.5)), ('more', dict(revision=.7))]:
                values = [windows(a, **args)[2] for a in batch]
                checks[name] = float(np.median([.6*v.mean()+.4*v.max() for v in values]))
            clean = [r['score'][2] for r in records if not r['frames']]
            checks['clean'] = float(np.median(clean)) if clean else None
            if k in BLOCK:
                later = [windows(a[BLOCK[k]:])[2] for a in batch]
                checks['later'] = float(np.median([.6*v.mean()+.4*v.max() for v in later]))
            rows.append(dict(name=NAMES[k], key=k, start=start, n=len(batch[0]),
                             file=f'{k}-{SUFFIX[k]}.html', records=records, checks=checks,
                             density=count[:, :-3].mean(axis=0).reshape(-1, 30).mean(axis=1).round(2).tolist(),
                             **summary))
    return sorted(rows, key=lambda row: -row['score'][2])


def export(folder):
    rows = report(folder/'measurements.npz')
    with (folder/'seeds.csv').open('w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f, lineterminator='\n')
        writer.writerow(['编号','卡名','采集种子','起帧','末帧','接触段数','接触帧数','接触起帧',
                         '每秒换键','每秒短按','每秒高速转慢或停','每秒保留旧键或停留的风险权重',
                         '精度敏感占比%','方向分歧','12帧漏判%','24帧漏判%','远处漏判均值%'] +
                        [axis+field for field in ('平均','峰值','峰值起帧','得分') for axis in AXES])
        for row in rows:
            for seed, r in zip(SEEDS, row['records']):
                metrics = [r[f] for f in ('rate','short','brake','need','precision','scatter','miss12','miss24','distant')]
                metrics += [v for f in ('avg','peak','pos','score') for v in r[f]]
                writer.writerow([row['key'],row['name'],seed,row['start'],row['start']+row['n']-1,
                                 len(r['onset']),r['frames'],' '.join(map(str, r['onset']))] +
                                [round(v, 5) for v in metrics])
    template = (HERE/'difficulty.template.html').read_text(encoding='utf8')
    data = json.dumps(dict(rows=rows, seeds=list(SEEDS)), separators=(',', ':'), ensure_ascii=False, allow_nan=False)
    (folder/'index.html').write_text(template.replace('__DATA__', data), encoding='utf8', newline='\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, help='从逐组原始观测的精简副本重算底层测量值')
    parser.add_argument('--output', type=Path, default=HERE/'difficulty-v12')
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    if args.source:
        extract(args.source, args.output/'measurements.npz')
    export(args.output)
