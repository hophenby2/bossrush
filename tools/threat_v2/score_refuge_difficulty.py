#!/usr/bin/env python3
"""按 v12 闭环走位与弹场记录离线估计机控、视野和综合难度。"""
import argparse
import csv
import gzip
import json
from pathlib import Path
import struct
from typing import NamedTuple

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
MAX_SHIFT = 5
SHIFTS = tuple(s for d in range(1,MAX_SHIFT+1) for s in (-d,d))
MOTOR_RISK_FIELDS = [('early' if s<0 else 'late')+str(abs(s)) for s in SHIFTS]+['keep','stop','omit']
MOTOR_RISK_V1 = MOTOR_RISK_FIELDS[:4]+['keep','stop']
MOTOR_SCHEMAS = {1:MOTOR_RISK_V1, 2:MOTOR_RISK_FIELDS}
BASE_SWITCH_COST = 4.
ORDINARY_FACTOR = .25
MOTOR_SCORE_FACTOR = 100.
VISION_SCORE_FACTOR = 50.
KEY_NAMES = ('up','down','left','right')
EDGE_FIELDS = ['edge','pre','post']+MOTOR_RISK_FIELDS[:len(SHIFTS)]+['omit']
ACTION_FIELDS = ['stand_urgency','heading_urgency']+[
    f'{key}_{field}' for key in KEY_NAMES for field in EDGE_FIELDS]
PAIRED_FIELDS = ACTION_FIELDS + [
    f'{key}_{kind}{k}' for key in KEY_NAMES for k in range(1,MAX_SHIFT+1)
    for kind in ('extend','shorten')]
RATE_FIELDS = PAIRED_FIELDS + ['move_rate']
# 对应 FieldReading::Sample，前 3 列为负担或速度，其他列均为比例。
READING_FIELDS = ('threat_load distinct_load velocity_spread direction_spread '
                  'layer_motion layer_area_delta layer_deformation danger_inside safe_inside '
                  'map_error6 map_error12 map_error24 track_error6 track_error12 track_error24 '
                  'recurrence false_open missed_open layer_overlap open_area layer_error '
                  'room_error6 room_error12 room_error24 size_spread shared_boundary '
                  'tracked_threats').split()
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


def frame_margins(cmd, top):
    """七卡轨迹均为常速。松开方向键时也保留低速键状态。"""
    return np.where(cmd[:, 7].astype(int) & 4, 2., 4.5 if top == 192 else 4.)


def motor(a, top, *, with_risk=False):
    cmd = a['cmd']
    p = cmd[:, 3:5]
    key = cmd[:, 7].astype(int)
    key = np.where(key & 240, key & 244, 0)
    fast = (key != 0) & ((key & 4) == 0)
    direction = np.column_stack([((key & 128)>0)*1-((key & 64)>0),
                                 ((key & 16)>0)*1-((key & 32)>0)])
    rate = frame_margins(cmd, top)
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
    risk = np.zeros((n, len(MOTOR_RISK_FIELDS))) if with_risk else None
    if not len(idx):
        return (result, risk) if with_risk else result
    result[idx, 0] = 1
    result[idx, 1] = (key[idx] != 0) & (post <= 3)
    result[idx, 2] = fast[idx-1] & ~fast[idx]
    # 按 MOTOR_RISK_FIELDS 的顺序重放各条轨迹，最后一条为基准。
    ns = np.arange(-MAX_SHIFT, 18)
    ticks = np.clip(idx[:, None]+ns, 0, n-1)
    trials = len(MOTOR_RISK_FIELDS)+1
    moves = np.repeat(v[ticks, None, :], trials, axis=2)
    for j, delta in enumerate(SHIFTS):
        if delta > 0:
            use = (ns >= 0) & (ns < np.minimum(delta, post)[:, None])
            source = idx-1
        else:
            use = (ns < 0) & (ns >= -np.minimum(-delta, pre)[:, None])
            source = idx
        moves[:, :, j] = np.where(use[:, :, None], v[source, None], moves[:, :, j])
    moves[:, MAX_SHIFT:, -4] = v[idx-1, None]
    moves[:, MAX_SHIFT:, -3] = 0
    # 只用旧键替代这次切键对应的一段。下次切键恢复原输入，不重置坐标。
    omit = (ns >= 0) & (ns < post[:,None])
    moves[:, :, -2] = np.where(omit[:,:,None],v[idx-1,None],moves[:, :, -2])
    outside = (idx[:, None]+ns < 0) | (idx[:, None]+ns >= n-1)
    moves[outside] = 0
    pos = np.repeat(p[ticks[:, 0], None], trials, axis=1)
    trial = []
    for step in moves[:, :-1].transpose(1, 0, 2, 3):
        pos = limit(pos+step)
        trial.append(pos)
    test = np.stack(trial, axis=1).reshape(-1, trials, 2)
    q = gap(a, ticks[:, 1:].ravel(), test).reshape(len(idx), -1, trials)
    # 不把基准轨迹本身的贴弹或碰撞，重复记在所有扰动名下。
    margin = rate[ticks[:, :-1], None]
    risky = (q[:, :, :-1] <= margin) & (q[:, :, :-1] < q[:, :, -1, None]-.001)
    risky[outside[:, :-1]] = False
    end = MAX_SHIFT+12
    # 旧统计列继续只记录 1、2 帧命中率。五档连续风险单独保存。
    result[idx, 3] = risky[:, MAX_SHIFT:, -3:-1].any(axis=1).mean(axis=1)
    result[idx, 4:6] = risky[:, :end, :4].any(axis=1).reshape(-1, 2, 2).mean(axis=2)
    if with_risk:
        depth = np.where(risky, np.clip(1-q[:, :, :-1]/margin, 0, 1), 0)
        risk[idx, :len(SHIFTS)] = depth[:, :end, :len(SHIFTS)].max(axis=1)
        risk[idx, len(SHIFTS):] = depth[:, MAX_SHIFT:, len(SHIFTS):].max(axis=1)
        return result, risk
    return result


def vision(a, top):
    """以实际落点为中心，离线比较两个时距的旧判断和当前安全区。"""
    p = a['cmd'][:, 3:5]
    margins = frame_margins(a['cmd'], top)
    b, off, ls = a['b'], a['off'], a['ls']
    axis = np.arange(-24, 25, 6)
    grid = np.array(np.meshgrid(axis, axis)).reshape(2, -1)
    weights = 1 / (1 + (np.linalg.norm(grid, axis=0)/16)**2)

    def frame(t):
        return b[off[t]:off[t+1]]

    def lasers(t):
        return ls[np.searchsorted(ls[:, 0], t):np.searchsorted(ls[:, 0], t+1)]

    def marks(z, x, y, pad):
        return ((abs(x-z[:, 1, None]) <= z[:, 3, None]+pad) &
                (abs(y-z[:, 2, None]) <= z[:, 4, None]+pad))

    def beam(z, x, y, pad):
        theta = np.deg2rad(z[:, 6, None])
        c, s = np.cos(theta), np.sin(theta)
        dx, dy = x-z[:, 2, None], y-z[:, 3, None]
        u, v = dx*c+dy*s, dy*c-dx*s
        return ((u >= -pad) & (u <= z[:, 5, None]+pad) & (abs(v) <= z[:, 8, None]/2+pad)).any(axis=0)

    result = []
    for t in range(0, len(p), 3):
        pad = 1.5*margins[t]
        x, y = p[t, :, None]+grid
        w = weights*((abs(x) <= 184) & (y >= -208) & (y <= top))
        w /= w.sum()
        now = frame(t)
        now = now[np.max(abs(now[:, 1:3]-p[t])-now[:, 3:5], axis=1) <= 24+pad]
        blocked = marks(now, x, y, pad)
        hazard = blocked.any(axis=0)
        if len(ls):
            hazard |= beam(lasers(t), x, y, pad)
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
            local = np.max(abs(forecast[:, 1:3]-p[t])-forecast[:, 3:5], axis=1) <= 24+pad
            predicted = marks(forecast[local], x, y, pad).any(axis=0)
            if len(ls):
                z, before = lasers(first).copy(), lasers(max(0, first-1))
                for line in z:
                    prev = before[before[:, 1] == line[1]]
                    if len(prev):
                        line[2:4] += (line[2:4]-prev[0, 2:4])*(t-first)
                        line[6] += (line[6]-prev[0, 6])*(t-first)
                predicted |= beam(z, x, y, pad)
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
            actions, risk = motor(a, top, with_risk=True)
            samples[f'{seed}_{key}'] = np.column_stack((actions, vision(a, top), hits, risk)).astype('f4')
            print(key, seed, start, int(hits.sum()), flush=True)
            del a
    np.savez_compressed(dest, **samples)


NAMES = {2900048: '妹红八非', 3000005: '红色的幻想乡', 3300015: '无双风神',
         3300001: '风神之神德', 3300013: '二百十日', 2900043: '正直者之死', 3300003: '河童一非'}
SUFFIX = dict(zip(KEYS, ('Mokou8', 'Scarlet', 'Musou', 'Shintoku', 'Typhoon210', 'HonestMan', 'Nitori')))
AXES = ('机控', '视野', '综合')


def reading_layers(reading):
    """前两行分别是大空区与局部细节。其余三行是两层共用的倍率。"""
    if reading.ndim!=2 or reading.shape[1]!=len(READING_FIELDS):
        raise ValueError('视野分层测量列不完整')
    if (not np.isfinite(reading).all() or np.any(reading<0)
            or np.any(reading[:,1]>reading[:,0]) or np.any(reading[:,3:]>1.00001)):
        raise ValueError('视野分层测量超出范围')
    z = reading.astype('f8').T
    raw, distinct, velocity, direction, shift, area, shape, danger, safe = z[:9]
    repeat, opened, residual = z[15], z[19], z[20]
    # 两类空场都没有大空区可选。小块消失时不能把相对面积的剧变套给整片视野。
    extent = np.minimum(1.,4*opened)*np.clip(9*(1-opened),0.,1.)
    # 交集可以随两条规则弹链的相对运动任意开合。只测各层自身的变化。
    layout = .30 + .55*shift + .60*area + .45*shape
    ratio = np.divide(distinct,raw,out=np.ones_like(raw),where=raw>0)
    pattern = (.22+.78*np.sqrt(ratio))*(1-.45*repeat)
    # 弹群与空区只共享一条边界。已由整体运动解释的部分保留少量跟踪成本。
    boundary,tracked = z[25:27]
    rooms = extent * layout * (.68+1.25*residual) * pattern * (1-.94*boundary)
    # 近处单独测归属，不能用周围墙面的可预测性抵消独立穿入的散弹。
    local = np.sqrt(distinct)*(.16+1.2*danger+.45*safe) * (1-.94*tracked)
    motion = .80 + .30*np.minimum(velocity,1.5) + 1.1*direction
    scales = 1 + 1.7*z[24]*(1-np.minimum(boundary,tracked))
    # 每档中空区交集的预测误差占一半，局部轮廓与来弹各占四分之一。
    lead = 1 + sum(w*(.50*z[21+i]+.25*z[9+i]+.25*z[12+i])
                   for i,w in enumerate((.60,.25,.15)))
    return np.vstack((rooms,local,motion,scales,lead))


def reading_factors(reading):
    rooms,local,motion,scales,lead = reading_layers(reading)
    return np.vstack((rooms+local,motion,scales,lead))


def reading_contributions(reading, width, peak):
    """两层使用同一视野峰值窗。先逐帧乘倍率，不能把各项均值直接相乘。"""
    layers = reading_layers(reading)
    loads = layers[:2]*layers[2:].prod(axis=0)
    prefix = np.cumsum(np.column_stack((np.zeros(2), loads)), axis=1)
    means = (prefix[:,width:]-prefix[:,:-width])/width
    return VISION_SCORE_FACTOR*(.6*means.mean(axis=1)+.4*means[:,peak])


def stand_urgency(safety):
    """仅有静止测量时，把前半窗的首次失守对齐到同一起点的第 24 帧。"""
    early, late = safety[:,3:5].astype('f8').T
    deadline = .5*late
    deadline[12:] += np.where(early[:-12]>0, .5+.5*early[:-12], 0.)
    return deadline


def sight_terms(series, safety, *, previous=False, urgency=None, legacy=False):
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
    if urgency is not None:
        # 原地和同向试验以同一个起点在第 24 帧结算。不能把不同起点的首次封口相加。
        deadline = np.asarray(urgency,dtype='f8')
        if deadline.shape!=(len(series),) or not np.all((deadline>=0)&(deadline<=1)):
            raise ValueError('同向续行测量未对齐或超出范围')
    elif legacy:
        deadline = early_stop + .5*late_stop
    else:
        deadline = stand_urgency(safety)
    closure = .6*near + .4*later
    # 方向分歧仅是附加读图负担。出口没有收缩且原地可停时不计，
    # 已经离开的弹仍能挡住出口，但不再按迎面来弹统计方向。
    split = incoming * np.minimum(1., closure/.25 + deadline)
    return np.vstack((.60*revise/.02,.20*deadline/.10,.10*closure/.25,.05*split/.06,.05*remote))


def safety_sight(series, safety, *, previous=False, urgency=None, legacy=False):
    terms = sight_terms(series,safety,previous=previous,urgency=urgency,legacy=legacy)
    # 保持历史归档浮点累加顺序。
    return terms[0]+terms[4]+terms[1]+terms[2]+terms[3]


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


def switch_limits(series):
    """各次切键在相邻输入段内最多能提前、延后几帧。必须在切分统计时段前计算。"""
    times = np.flatnonzero(series[:,0]>0)
    limits = np.zeros((len(series),2),dtype=np.int8)
    if len(times):
        gaps = np.minimum(MAX_SHIFT,np.diff(np.r_[0,times,len(series)-1]))
        limits[times,0] = gaps[:-1]
        limits[times,1] = gaps[1:]
    return limits


def timing_steps(rates, times, stops=None):
    """每一步新增的可用时间。提前第 k 步改变 t-k 的输入，延后改变 t+k-1。"""
    if rates is None:
        return None
    def edge(t):
        k = np.arange(MAX_SHIFT)
        index = np.asarray(t)[:,None,None] + np.stack((-k-1,k),axis=1)
        # 超出首尾的偏移由实测 limits 排除。冻结没有可换算的运动步长，保留原始帧数。
        rate = np.take(rates,index,mode='clip').astype('f8')
        dt = np.divide(1.,rate,out=np.ones_like(rate),where=(rate>0)&(rate<1))
        # 倍率以 float32 归档。消除倒数落在整数附近的存储误差，避免 1/3 速
        # 三帧加常速一帧得 9.9999997，产生本应归零的计费记录。
        nearest = np.rint(dt)
        return np.where(np.abs(dt-nearest)<=np.finfo('f4').eps*dt,nearest,dt)
    steps = edge(times)
    if stops is not None:
        # 对称伸长是提前按下、延后松开。缩短相反，两端可处在不同倍率。
        steps += edge(stops)[:,:,::-1]
    return steps


def timing_window(offset_risk, limits, *, diagonal=False, steps=None):
    """返回时机系数、起决定作用的风险阈值和该阈值下两侧的连续容限。"""
    # 外侧即使再次安全，也不能跨过中间的危险帧。被相邻切键截断的重复试验不扩窗。
    depth = np.asarray(offset_risk,dtype='f8').reshape(-1,MAX_SHIFT,2)
    contiguous = np.maximum.accumulate(depth,axis=1)
    valid = np.arange(MAX_SHIFT)[None,:,None] < limits[:,None,:]
    contiguous[~valid] = np.inf
    # 从低到高扫描风险。比阈值低的帧数即两侧可用帧数之和，等值取第一次出现。
    values = contiguous.reshape(-1,len(SHIFTS))
    if steps is None:
        ordered = np.sort(values,axis=1)
        elapsed = (2. if diagonal else 1.)*np.arange(len(SHIFTS))
    else:
        # 每个风险阈值分别累计更低风险的容限，再选择费用最大值。相同风险取首项。
        order = np.argsort(values,axis=1,kind='stable')
        ordered = np.take_along_axis(values,order,axis=1)
        delta = np.take_along_axis(steps.reshape(values.shape),order,axis=1)
        elapsed = np.zeros_like(ordered)
        elapsed[:,1:] = delta[:,:-1].cumsum(axis=1)
    ordered[~np.isfinite(ordered)] = 0.
    weight = np.maximum(0.,1.-elapsed/len(SHIFTS))**4
    costs = ordered * weight
    best = (np.arange(len(costs)),costs.argmax(axis=1))
    threshold = ordered[best]
    width = (contiguous < threshold[:,None,None]).sum(axis=1)
    width[threshold==0] = limits[threshold==0]
    return costs[best],threshold,width


def motor_cost(series, motor_risk, *, limits=None, previous=False, switch_steps=None):
    """必要性与时机分别折减，任一为零即免收整笔费用。六列输入仅用于旧版对照。"""
    risk = np.asarray(motor_risk, dtype='f8')
    if (risk.shape not in {(len(series),len(fields)) for fields in MOTOR_SCHEMAS.values()} or
            not np.isfinite(risk).all() or np.any((risk < 0) | (risk > 1))):
        raise ValueError('切键扰动余量未对齐或超出范围')
    switch, short, brake = series[:, :3].astype('f8').T
    legacy = risk.shape[1] == len(MOTOR_RISK_V1)
    if legacy:
        # 两帧历史归档没有后面三档的实测值，按当时的完整公式复算。
        timing = np.maximum(risk[:,:2].max(axis=1),.5*risk[:,2:4].max(axis=1))
        necessity = np.power(2/3,1.-risk[:,-2:].mean(axis=1))
    elif previous:
        # 同一条路线的旧版对照，取最紧的一侧，短按和急停分别折减。
        sides = np.maximum(risk[:, :len(SHIFTS):2],risk[:, 1:len(SHIFTS):2])
        timing = (sides * (np.arange(MAX_SHIFT,0,-1)/MAX_SHIFT)**4).max(axis=1)
        necessity = risk[:, -1]
    else:
        # 只考察漏掉这一次操作的后果。持续沿用旧键或停住只供对照。
        necessity = risk[:, -1]
        if limits is None:
            limits = switch_limits(series)
        active = switch > 0
        timing = np.zeros(len(series))
        timing[active],_,_ = timing_window(risk[active,:len(SHIFTS)],limits[active],steps=switch_steps)
        # 一次切换只计一种动作。高速转低速短按可能同时触发两个原始标记。
        action = np.where((short>0) | (brake>0),1.,ORDINARY_FACTOR)
        return BASE_SWITCH_COST * action * necessity * timing
    short_factor = np.where(short > 0, 1., 2/3)
    brake_factor = np.where(brake > 0, 1., 2/3)
    return BASE_SWITCH_COST * (switch > 0) * short_factor * brake_factor * necessity * timing


class KeyPress(NamedTuple):
    direction: int
    start: int
    stop: int
    clipped: bool
    down: float
    up: float
    necessity: float
    factor: float
    cost: float
    length_timing: float = 0.

    @property
    def tick(self):
        # 同一次按压只记一笔。双端伸缩最紧时归到松开帧，平局优先按下。
        return self.stop if self.up>self.down or self.length_timing>self.down else self.start


def duration_factor(frames):
    """一帧点按取满系数，六帧及以上回落到普通操作系数。"""
    return ORDINARY_FACTOR+(1-ORDINARY_FACTOR)*np.clip((6-np.asarray(frames))/5,0,1)**2


def key_presses(actions):
    """按整关配对，分段、正交键和速度档变化不截断本键的按压。"""
    n=len(actions)
    if actions.shape not in ((n,len(ACTION_FIELDS)),(n,len(PAIRED_FIELDS)),(n,len(RATE_FIELDS))) or not np.isfinite(actions).all():
        raise ValueError('方向键测量列不完整')
    rates=None
    if actions.shape[1]==len(RATE_FIELDS):
        rates=actions[:,-1]
        actions=actions[:,:-1]
        if np.any(rates<0):
            raise ValueError('自机移动倍率不能为负')
    stand,heading=actions[:,:2].T
    if np.any((stand>1)|(heading<0)|(heading>stand)):
        raise ValueError('同向续行紧迫度超出范围')
    events=[]
    pairs=actions[:,len(ACTION_FIELDS):]
    if np.any((pairs<0)|(pairs>1)):
        raise ValueError('双端扰动风险超出范围')
    for direction,rows in enumerate(actions[:,2:len(ACTION_FIELDS)].reshape(n,4,len(EDGE_FIELDS)).transpose(1,0,2)):
        times=np.flatnonzero(rows[:,0])
        edges=rows[times]
        if np.any(rows[rows[:,0]==0,1:]) or not np.array_equal(edges[:,0],1-2*(np.arange(len(times))%2)):
            raise ValueError('方向键按下与抬起不匹配')
        if pairs.size:
            joint=pairs.reshape(n,4,len(SHIFTS))[:,direction]
            if np.any(joint[rows[:,0]!=1]):
                raise ValueError('时长扰动必须记在按下帧')
        if not len(times):
            continue
        limits=edges[:,1:3]
        if (np.any((limits<0)|(limits>MAX_SHIFT)|(limits!=np.floor(limits))) or
                np.any((edges[:,3:]<0)|(edges[:,3:]>1)) or np.any(edges[1::2,-1])):
            raise ValueError('方向键容限或风险超出范围')
        timing,_,_=timing_window(edges[:,3:-1],limits.astype(int),steps=timing_steps(rates,times))
        starts=times[::2]
        stops=np.r_[times[1::2],n-1][:len(starts)]
        if np.any(stops<=starts):
            raise ValueError('无有效按压时长')
        down=timing[::2]
        up=np.r_[timing[1::2],0.][:len(starts)]
        factors=duration_factor(stops-starts)
        need=edges[::2,-1]
        duration=np.zeros_like(down)
        if pairs.size:
            complete=len(times)//2
            spans=np.zeros((len(starts),2),dtype=int)
            spans[:complete,0]=np.minimum(limits[:2*complete:2,0],limits[1::2,1])
            spans[:complete,1]=np.minimum(MAX_SHIFT,(stops-starts)[:complete]//2)
            probes=joint[starts].astype('f8')
            valid=np.arange(MAX_SHIFT)[None,:,None]<spans[:,None,:]
            if np.any(probes.reshape(-1,MAX_SHIFT,2)[~valid]):
                raise ValueError('时长扰动超出实测边界')
            duration=timing_window(probes,spans,diagonal=True,steps=timing_steps(rates,starts,stops))[0]
            # 双端须能实际伸长和缩短。两帧短按同时缩短即完全省略，已由必要性测过。
            duration[(spans[:,0]==0)|(stops-starts<3)]=0.
        costs=BASE_SWITCH_COST*factors*need*np.maximum(np.maximum(down,up),duration)
        events.extend(KeyPress(direction,int(a),int(b),j>=len(times)//2,float(x),float(y),
                               float(m),float(f),float(c),float(h))
                      for j,(a,b,x,y,m,f,c,h) in enumerate(zip(starts,stops,down,up,need,factors,costs,duration)))
    return sorted(events,key=lambda e:(e.tick,e.direction))


def press_cost(n, events):
    costs=np.zeros(n)
    for event in events:
        costs[event.tick]+=event.cost
    return costs


def summarize_windows(curve):
    """机控和视野分别聚合，综合峰值仅用于定位同一时段，不能代替两项各自的峰值。"""
    avg=curve.mean(axis=1)
    peak=curve.max(axis=1)
    score=.6*avg+.4*peak
    score[0]=motor_score(score[0])
    score[2]=np.sqrt(score[0]*score[1])
    return avg,peak,score


def windows(series, width=120, motor_weight=.5, revision=.6, safety=None, *, previous_safety=False,
            motor_risk=None, raw_motor=False, limits=None, previous_motor=False,
            urgency=None, key_cost=None, reading=None, switch_steps=None):
    """新版的窗口机控保留原始费用，视野和综合曲线以分数表示。"""
    if series.shape[1] in (len(FIELDS)+len(MOTOR_RISK_V1),len(FIELDS)+len(MOTOR_RISK_FIELDS)):
        motor_risk = series[:, len(FIELDS):]
        series = series[:, :len(FIELDS)]
    switch, short, brake, need, e1, e2, split, m12, f12, d12, m24, f24, d24, _ = series.astype('f8').T
    optional = None
    linear = key_cost is not None or (motor_risk is not None and motor_risk.shape[1]==len(MOTOR_RISK_FIELDS))
    if reading is not None:
        if len(reading)!=len(series) or not linear:
            raise ValueError('分层视野需要对齐的新版机控测量')
        sight = reading_factors(reading).prod(axis=0)
    elif safety is None:
        revise = (m12+m24+d12+d24)/2
        remote = np.minimum(1., (f12+f24)/.10)
        sight = revision*revise/.02 + (.90-revision)*split/.06 + .10*remote
    else:
        sight = safety_sight(series,safety,previous=previous_safety,urgency=urgency,legacy=not linear)
    if key_cost is not None:
        if key_cost.shape!=(len(series),) or not np.all(np.isfinite(key_cost)&(key_cost>=0)):
            raise ValueError('方向键费用与帧未对齐或超出范围')
        control=key_cost
    elif motor_risk is not None:
        control = motor_cost(series,motor_risk,limits=limits,previous=previous_motor,switch_steps=switch_steps)
        raw_motor = True
    else:
        # 旧采样仅有命中次数，无法恢复剩余余量。保留归档的计分口径供对照。
        action = switch + .5*(short+brake)
        if safety is not None and not previous_safety:
            optional = (e1 == 0) & (e2 == 0)
            action[optional] = 0.
            need = np.where(optional, 0., need)
        control = action + .5*need + e1+e2
    sums = np.cumsum(np.vstack((np.zeros(2), np.column_stack((control, sight)))), axis=0)
    cost, sight_sum = (sums[width:]-sums[:-width]).T
    if linear:
        vision=VISION_SCORE_FACTOR*sight_sum/width
        return np.vstack((cost,vision,np.sqrt(motor_score(cost)*vision)))
    if optional is not None:
        cost += adjustment_cost(switch, optional, width)
    # 机控直接报告本窗费用合计。综合分保留原来的两项量纲与权重。
    x, y = cost*(60/8/width), sight_sum/width
    joint = motor_weight*x*x + (1-motor_weight)*y*y
    motor = cost if raw_motor else 100*x*x/(1+x*x)  # 仅旧归档按历史刻度复算
    return np.vstack((motor, 100*y*y/(1+y*y), 100*joint/(1+joint)))


def motor_score(fee):
    """汇总费用按固定比例换分，不封顶。"""
    return fee * MOTOR_SCORE_FACTOR


def describe(series, start, width=120, **params):
    curve = windows(series, width, **params)
    avg = curve.mean(axis=1)
    peak = curve.max(axis=1)
    score = avg*.6 + peak*.4
    pos = curve.argmax(axis=1)
    hit = np.flatnonzero(series[:, 13])
    touch = hit[np.r_[True, np.diff(hit)>1]]+start if len(hit) else hit
    v = series.mean(axis=0, dtype='f8')
    risk = params.get('motor_risk')
    if series.shape[1] == len(FIELDS)+len(MOTOR_RISK_FIELDS):
        risk = series[:,len(FIELDS):]
    current = risk is not None and risk.shape[1] == len(MOTOR_RISK_FIELDS)
    if current or params.get('key_cost') is not None:
        avg,peak,score=summarize_windows(curve)
    if current:
        need = risk[:,-1].mean(dtype='f8')
        precision = 100*np.count_nonzero(risk[:,:len(SHIFTS)])/(len(SHIFTS)*max(1,np.count_nonzero(series[:,0])))
    else:
        need = v[3]
        precision = 100*(v[4]+v[5])/(2*v[0]) if v[0] else 0
    # 每 6 帧保留一个绘图点，另保留三个最高点与最末窗口。所有统计均用逐帧窗口。
    idx = np.unique(np.r_[np.arange(0, curve.shape[1], 6), pos, curve.shape[1]-1])
    plotted = curve[:,idx].T.round(2)
    if current or params.get('key_cost') is not None:
        plotted[:,0] = curve[0,idx]
    return dict(avg=avg.tolist(), peak=peak.tolist(), score=score.tolist(), pos=(pos+start).tolist(),
                onset=touch.tolist(), frames=len(hit), curve=np.column_stack((idx+start,plotted)).tolist(),
                rate=v[0]*60, short=v[1]*60, brake=v[2]*60, need=need*60, precision=precision,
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
            motor_schema = next((i for i,cols in MOTOR_SCHEMAS.items() if batch[0].shape[1]==len(FIELDS)+len(cols)),0)
            if any(a.shape[1] != batch[0].shape[1] for a in batch) or (rows and rows[0]['motor_schema'] != motor_schema):
                raise ValueError('不能混用新版和历史机控测量')
            records = [describe(a, start) for a in batch]
            for a, r in zip(batch, records):
                for width in (60, 180):
                    other = describe(a, start, width)
                    r[str(width)] = {f: other[f] for f in ('avg', 'peak', 'pos', 'curve')}
            summary = {f: median(records, f) for f in ['avg', 'peak', 'score']}
            if motor_schema==2:
                summary['score'][2] = float(np.sqrt(np.prod(summary['score'][:2])))
            summary['q'] = np.percentile([r['score'][2] for r in records], [25, 75]).tolist()
            def compare(trials, motor_weight=.5, **args):
                curves = [windows(a, motor_weight=motor_weight, **args) for a in trials]
                if motor_schema==2:
                    # 权重试验只改最终合成。两项在各自的峰值处独立汇总。
                    m, v, _ = np.median([summarize_windows(c)[2] for c in curves],axis=0)
                    return float(m**motor_weight * v**(1-motor_weight))
                return float(np.median([.6*c[2].mean()+.4*c[2].max() for c in curves]))
            checks = {}
            for name, args in [('one', dict(width=60)), ('three', dict(width=180)),
                               ('motor', dict(motor_weight=.6)), ('vision', dict(motor_weight=.4)),
                               ('less', dict(revision=.5)), ('more', dict(revision=.7))]:
                checks[name] = compare(batch, **args)
            clean = [r['score'][2] for r in records if not r['frames']]
            checks['clean'] = float(np.median(clean)) if clean else None
            if motor_schema==2 and clean:
                checks['clean'] = float(np.sqrt(np.prod(median([r for r in records if not r['frames']], 'score')[:2])))
            if k in BLOCK:
                checks['later'] = compare([a[BLOCK[k]:] for a in batch])
            rows.append(dict(name=NAMES[k], key=k, start=start, n=len(batch[0]), motor_schema=motor_schema,
                             file=f'{k}-{SUFFIX[k]}.html', records=records, checks=checks,
                             density=count[:, :-3].mean(axis=0).reshape(-1, 30).mean(axis=1).round(2).tolist(),
                             **summary))
    return sorted(rows, key=lambda row: -row['score'][2])


def export(folder):
    rows = report(folder/'measurements.npz')
    need_label = '每秒漏掉本次切键的风险权重' if rows[0]['motor_schema']==2 else '每秒保留旧键或停留的风险权重'
    with (folder/'seeds.csv').open('w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f, lineterminator='\n')
        writer.writerow(['编号','卡名','采集种子','起帧','末帧','接触段数','接触帧数','接触起帧',
                         '每秒换键','每秒短按','每秒高速转慢或停',need_label,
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
    data = json.dumps(dict(rows=rows, seeds=list(SEEDS), motorFactor=MOTOR_SCORE_FACTOR,
                           visionFactor=VISION_SCORE_FACTOR), separators=(',', ':'), ensure_ascii=False, allow_nan=False)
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
