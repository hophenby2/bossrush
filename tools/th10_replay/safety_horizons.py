#!/usr/bin/env python3
"""用原版逐帧弹场解释固定站位的 15/60/120 帧安全区；不更改避弹策略。

记录的未来弹场取自实际录像，因此包含后续出生且可能依赖录像站位的弹体。
known_* 只保留查询当帧已存在物体，但仍使用其实际后续轨迹，不冒充在线预测。
"""
import argparse
import csv
import gzip
import hashlib
import json
import math
from pathlib import Path

import numpy as np

SEGMENTS = {'nitori': (3, 8283, 8820), 'musou': (4, 12211, 13291)}
HORIZON = 120


def load_scene(folder, reference=None, game=10, ranges=None):
    def selected(stage, tick):
        return ranges is None or any(stage == s and lo <= tick <= hi for s, lo, hi in ranges)
    with (folder / 'native-scene-frames.tsv').open() as stream:
        meta = list(csv.DictReader(stream, delimiter='\t'))
    frames, max_error = {}, 0.
    inactive_spell_metadata=[]
    if reference:
        with (reference / 'native-replay.tsv').open() as stream:
            trace = {(int(r['stage']), int(r['counter'])): r for r in csv.DictReader(stream, delimiter='\t')}
        with (folder / 'native-replay.tsv').open() as stream:
            observed = list(csv.DictReader(stream, delimiter='\t'))
        for r in observed:
            if not selected(int(r['stage']), int(r['counter'])):
                continue
            original=trace[int(r['stage']),int(r['counter'])]
            diff={k:[original[k],v] for k,v in r.items() if original[k]!=v}
            if diff:
                # 销毁符卡管理器的过渡帧：空指针记-1，已清空结构记0。
                # 只允许无活动符卡时这一项不同；位置、输入、状态、flag等仍须逐字相同。
                assert game==10 and set(diff)=={'spell'} and r['spell_flags']==original['spell_flags']=='0' and set(diff['spell'])=={'-1','0'},'Replay differs from complete run'
                inactive_spell_metadata.append(dict(stage=int(r['stage']),counter=int(r['counter']),differences=diff))
    else:
        trace = None
    path = folder / 'native-scene.f64'
    opener = open
    if not path.exists():
        path = path.with_suffix('.f64.gz'); opener = gzip.open
    with opener(path, 'rb') as f:
        for m in meta:
            raw = f.read(32); assert len(raw) == 32, 'Truncated scene header'
            h = np.frombuffer(raw, dtype='<f8').copy()
            key = int(m['stage']), int(m['counter'])
            assert h[0] == key[1] and h[3] == int(m['bullets']), f'Invalid header {key}'
            n = int(h[3]); raw = f.read(n * 160)
            assert len(raw) == n * 160, f'Truncated bodies {key}'
            if not selected(*key):
                continue
            rows = np.frombuffer(raw, dtype='<f8').reshape(n, 20).copy()
            assert np.isfinite(rows).all() and np.all(rows[:, 0] == h[0]), f'Invalid body {key}'
            assert key not in frames, f'Duplicate frame {key}'
            frames[key] = (h, rows)
            half=1.25 if game==6 else 1.
            assert max(abs(float(m['halfx'])-half), abs(float(m['halfy'])-half)) < 2e-5
            if trace:
                r = trace[key]; p = np.array([float(r['x']),float(r['y'])] if game==6 else [int(r['x100']) / 100, 224 - int(r['y100']) / 100])
                max_error = max(max_error, float(np.max(np.abs(h[1:3] - p))))
        assert not f.read(1), 'Extra scene bytes'
    assert max_error < 1e-4, max_error
    if ranges is not None:
        for stage,lo,hi in ranges:
            assert all((stage,t) in frames for t in range(lo,hi+1)),f'Missing frames in requested range {stage}:{lo}-{hi}'
    else:
        for stage in sorted({s for s, _ in frames}):
            ts = sorted(t for s, t in frames if s == stage)
            assert ts == list(range(ts[0], ts[-1] + 1)), f'Missing frames in stage {stage}'
    return frames, dict(scene_frames=len(frames), trace_position_max_error=max_error,inactive_spell_metadata_differences=inactive_spell_metadata,
                        player_half_size=[1.25,1.25] if game==6 else [1,1], reference=str(reference) if reference else None,
                        selected_ranges=ranges)


def contact(rows, point, extra=0.):
    """原版 AABB 普通弹/敌机，或原版激光局部坐标矩形，均含自机半宽 1。"""
    dx, dy = point[0] - rows[:, 4], point[1] - rows[:, 5]
    angle = np.deg2rad(rows[:, 8]); c, s = np.cos(angle), np.sin(angle)
    along = dx * c + dy * s; across = -dx * s + dy * c
    return ((rows[:, 11] > .5) & (rows[:,12]<=2) & (np.abs(along) <= rows[:, 6] + 1 + extra) &
            (np.abs(across) <= rows[:, 7] + 1 + extra))


def clearance(rows, point):
    rows=rows[(rows[:,11]>.5)&(rows[:,12]<=2)]
    if not len(rows):return np.array([],dtype='f8')
    dx,dy=point[0]-rows[:,4],point[1]-rows[:,5]
    a=np.deg2rad(rows[:,8]);c,s=np.cos(a),np.sin(a)
    x=np.abs(dx*c+dy*s)-rows[:,6]-1
    y=np.abs(-dx*s+dy*c)-rows[:,7]-1
    return np.hypot(np.maximum(x,0),np.maximum(y,0))+np.minimum(np.maximum(x,y),0)


def connected_span(mask, center, step):
    """包含当前点的可用横向扰动区间，不把另一条不连通弹隙加进来。"""
    if not mask[center]: return dict(width=0., interval=None, censored=False)
    left=right=center
    while left and mask[left-1]:left-=1
    while right+1<len(mask) and mask[right+1]:right+=1
    return dict(width=round((right-left)*step,4),
                interval=[round((left-center)*step,4),round((right-center)*step,4)],
                censored=left==0 or right==len(mask)-1)


def target_regions(frames,stage,tick,last,point,span=24.,step=.5):
    """落脚点附近的固定站位安全区。面积及截面只取包含落脚点的连通部分。"""
    n=round(span*2/step)+1;center=n//2
    xs=point[0]+np.arange(-center,center+1)*step
    ys=point[1]+np.arange(-center,center+1)*step
    first=np.full((n,n),121,dtype=np.uint8)
    outside=(xs[None,:]<-184-1e-4)|(xs[None,:]>184+1e-4)|(ys[:,None]<-208-1e-4)|(ys[:,None]>192+1e-4)
    first[outside]=0
    available=min(120,last-tick)
    for d in range(available+1):
        rows=frames[stage,tick+d][1];rows=rows[rows[:,11]>.5]
        for r in rows:
            a=math.radians(r[8]);c,s=math.cos(a),math.sin(a)
            hx,hy=r[6]+1,r[7]+1
            bx,by=abs(c)*hx+abs(s)*hy,abs(s)*hx+abs(c)*hy
            x0=max(0,math.ceil((r[4]-bx-xs[0])/step));x1=min(n-1,math.floor((r[4]+bx-xs[0])/step))
            y0=max(0,math.ceil((r[5]-by-ys[0])/step));y1=min(n-1,math.floor((r[5]+by-ys[0])/step))
            if x0>x1 or y0>y1:continue
            part=first[y0:y1+1,x0:x1+1]
            if r[3]==2: part[part==121]=d
            else:
                dx=xs[None,x0:x1+1]-r[4];dy=ys[y0:y1+1,None]-r[5]
                hit=(np.abs(dx*c+dy*s)<=hx)&(np.abs(-dx*s+dy*c)<=hy)
                part[hit&(part==121)]=d
    result={}
    for h in [0,15,60,120]:
        if h>available:
            result[h]=dict(censored=True,available=available);continue
        free=first>h
        if not free[center,center]:
            result[h]=dict(area=0.,horizontal=0.,vertical=0.,contains_target=False,censored=False);continue
        seen=np.zeros_like(free);stack=[(center,center)];seen[center,center]=True;edge=False
        while stack:
            y,x=stack.pop()
            if x in (0,n-1) or y in (0,n-1):edge=True
            for yy,xx in [(y-1,x),(y+1,x),(y,x-1),(y,x+1)]:
                if 0<=xx<n and 0<=yy<n and free[yy,xx] and not seen[yy,xx]:seen[yy,xx]=True;stack.append((yy,xx))
        horizontal=connected_span(free[center,:],center,step)
        vertical=connected_span(free[:,center],center,step)
        result[h]=dict(area=round(float(seen.sum())*step*step,3),
                       horizontal=horizontal['width'],horizontal_censored=horizontal['censored'],
                       vertical=vertical['width'],vertical_censored=vertical['censored'],
                       contains_target=True,censored=edge)
    return result


def route_difficulty(frames,stage,lo,hi,positions,runs):
    """实测换位的距离、近邻、空间扰动及时间扰动；不混成任意权重总分。"""
    offsets=np.arange(-24,24.001,.25);middle=len(offsets)//2
    for index,event in enumerate(runs):
        start,end=event['start'],event['end'];old=np.array(event['old']);target=np.array(event['target'])
        previous=runs[index-1]['end'] if index else -1
        next_start=runs[index+1]['start'] if index+1<len(runs) else hi-lo+1
        displacement=target-old;length=np.linalg.norm(displacement)
        normal=np.array([-displacement[1],displacement[0]])/length if length>1e-6 else np.array([1.,0.])
        valid=np.ones(len(offsets),bool);minimum=math.inf;near_counts=[];near_speeds=[];relative_speeds=[]
        for t in range(start,end+1):
            p=positions[t];velocity=p-positions[t-1];rows=frames[stage,lo+t][1];rows=rows[rows[:,11]>.5]
            distances=clearance(rows,p);minimum=min(minimum,float(distances.min(initial=math.inf)))
            nearby=(rows[:,12]==0)&(distances<=24)
            near_counts.append(int(nearby.sum()))
            near_speeds.extend(np.linalg.norm(rows[nearby,14:16],axis=1).tolist())
            relative_speeds.extend(np.linalg.norm(rows[nearby,14:16]-velocity,axis=1).tolist())
            points=p+offsets[:,None]*normal
            legal=(points[:,0]>=-184-1e-4)&(points[:,0]<=184+1e-4)&(points[:,1]>=-208-1e-4)&(points[:,1]<=192+1e-4)
            valid &= legal
            dx=points[:,None,0]-rows[None,:,4];dy=points[:,None,1]-rows[None,:,5]
            a=np.deg2rad(rows[:,8]);c,s=np.cos(a),np.sin(a)
            hit=(abs(dx*c+dy*s)<=rows[None,:,6]+1)&(abs(-dx*s+dy*c)<=rows[None,:,7]+1)
            valid &= ~hit.any(axis=1)
        spatial=connected_span(valid,middle,.25)
        # 起步时机扰动：沿同一路线提前/延后，前后保持原站位；只测试两次相邻动作之间。
        early=min(30,start-previous-1);hold=min(60,next_start-end-1)
        delays=list(range(-early,hold+1));timing=[]
        window_start=start-early;window_end=end+hold
        for delay in delays:
            ok=True
            for t in range(window_start,window_end+1):
                q=t-delay;p=old if q<start else target if q>end else positions[q]
                if contact(frames[stage,lo+t][1],p).any():ok=False;break
            timing.append(ok)
        zi=delays.index(0);assert timing[zi],(stage,start,end)
        left=right=zi
        while left and timing[left-1]:left-=1
        while right+1<len(timing) and timing[right+1]:right+=1
        event['difficulty']=dict(path_distance=round(event['distance'],4),direct_distance=round(float(length),4),
            movement_frames=end-start+1,route_min_clearance=round(minimum,4),
            path_lateral_tolerance=spatial,
            start_timing_window=dict(earlier=delays[left],later=delays[right],frames=delays[right]-delays[left]+1,
                                     early_censored=left==0,late_censored=right==len(delays)-1,hold_tested=hold),
            nearby_bullets_mean=round(float(np.mean(near_counts)),3),nearby_bullets_max=max(near_counts),
            local_density_per_1000=round(float(np.mean(near_counts))/(math.pi*24**2)*1000,3),
            nearby_bullet_speed_median=round(float(np.median(near_speeds)),4) if near_speeds else None,
            nearby_relative_speed_median=round(float(np.median(relative_speeds)),4) if relative_speeds else None,
            target_regions=target_regions(frames,stage,lo+end,hi,target))


def ttc(frames, stage, tick, point, ids=None, limit=HORIZON, extra=0.):
    available = 0
    for d in range(limit + 1):
        item = frames.get((stage, tick + d))
        if item is None:
            return dict(frames=None, available=available, censored=True)
        rows = item[1]; hit = contact(rows, point, extra)
        if ids is not None:
            hit &= np.isin(rows[:, 1], list(ids))
        if hit.any():
            r = rows[np.flatnonzero(hit)[0]]
            return dict(frames=d, id=int(r[1]), role=int(r[12]), sprite=int(r[10]))
        available = d
    return dict(frames=None, available=available, censored=limit < HORIZON)


def analyze(frames, key, difficulty=False):
    stage, lo, hi = SEGMENTS[key]
    def query(tick, point, ids=None):
        # 本段结束后清弹不等于该站位还能承受完整 120 帧弹幕。
        return ttc(frames, stage, tick, point, ids, limit=min(HORIZON, hi-tick))
    positions = np.array([frames[stage, t][0][1:3] for t in range(lo, hi + 1)])
    delta = np.diff(positions, axis=0, prepend=positions[:1])
    moving = np.linalg.norm(delta, axis=1) > .001
    runs, i = [], 0
    while i < len(moving):
        if not moving[i]: i += 1; continue
        start = i
        while i + 1 < len(moving) and moving[i + 1]: i += 1
        end = i; before = max(0, start - 1); old = positions[before]; target = positions[end]
        tick = lo + before; ids = set(frames[stage, tick][1][:, 1])
        runs.append(dict(start=start, end=end, duration=end-start+1, old=old.tolist(), target=target.tolist(),
                         distance=float(np.linalg.norm(delta[start:end+1], axis=1).sum()),
                         old_ttc=query(tick,old), known_old_ttc=query(tick,old,ids),
                         landing_ttc=query(lo+end,target),
                         known_landing_ttc=query(lo+end,target,set(frames[stage,lo+end][1][:,1]))))
        i += 1
    actual_hits = []
    for t in range(lo, hi + 1):
        h, rows = frames[stage, t]
        hit = rows[contact(rows, h[1:3])]
        if len(hit): actual_hits.append(dict(t=t-lo, ids=hit[:,1].astype(int).tolist()))
    if difficulty:route_difficulty(frames,stage,lo,hi,positions,runs)
    return dict(stage=stage, first=lo, last=hi, frames=hi-lo+1, actual_contact=actual_hits, runs=runs)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--capture', type=Path, required=True)
    p.add_argument('--reference', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--difficulty',action='store_true')
    a = p.parse_args(); frames, audit = load_scene(a.capture, a.reference)
    result = dict(audit=audit, horizons=[15,60,120],
                  interpretation='固定点继续站立的首次接触时间；全场为录像事后弹场，known 只筛当前已存在物体。',
                  cards={key: analyze(frames,key,a.difficulty) for key in SEGMENTS})
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(result,ensure_ascii=False,indent=2))
    print(json.dumps(dict(audit=audit,cards={k:dict(frames=v['frames'],runs=len(v['runs']),actual_contact=len(v['actual_contact'])) for k,v in result['cards'].items()}),ensure_ascii=False))


if __name__ == '__main__': main()
