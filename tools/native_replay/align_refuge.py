#!/usr/bin/env python3
"""在原版录像弹场上对照在线求解器。只传当前观测，不传录像未来轨迹。

弹场仍由原录像的输入决定，求解器改变的位置不会反馈到后续自机狙。
因此这是固定弹场的控制诊断，不是原版闭环通关，也不产生难度分。
"""
import argparse
import csv
import ctypes
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/th10_replay'))
from safety_horizons import load_scene, contact, ttc


def canonical_rows(raw, game, identities, tick):
    """原版框与自机框作Minkowski和；不额外把速度或加速度扩大成判定。"""
    rows = raw.copy()
    assert np.all(np.isin(rows[:, 3], [2, 3])), '原版选段存在未适配的几何'
    rows[:, 0] = tick
    for row in rows:
        identity = int(row[1])
        identities.setdefault(identity, len(identities) + 1)
        row[1] = identities[identity]
    rows[rows[:, 3] == 3, 3] = 11  # 原版光柱已经记录为中心与半长半宽。
    rows[rows[:,12]<=2, 6:8] += 1.25 if game == 6 else 1.
    rows[rows[:,12]!=4, 17] = 0  # 自机弹保留当帧低速状态；攻击元数据不是特殊判定标志。
    rows[(rows[:, 3] == 2) & (rows[:, 8] == 0) & (rows[:,12]<=2), 17] = 4
    return np.ascontiguousarray(rows, dtype='f8')


def movement_summary(positions):
    delta = np.diff(positions, axis=0)
    moving = np.linalg.norm(delta, axis=1) > 1e-4
    runs = []
    i = 0
    while i < len(moving):
        if not moving[i]:
            i += 1
            continue
        start = i
        while i + 1 < len(moving) and moving[i + 1]:
            i += 1
        end = i + 1
        runs.append(dict(start=start, end=end, old=positions[start].tolist(), target=positions[end].tolist(),
                         distance=float(np.linalg.norm(delta[start:end], axis=1).sum())))
        i += 1
    return dict(frames=len(positions), x_range=[float(positions[:, 0].min()), float(positions[:, 0].max())],
                y_range=[float(positions[:, 1].min()), float(positions[:, 1].max())],
                stationary_fraction=float(np.mean(~moving)), distance=float(np.linalg.norm(delta, axis=1).sum()),
                longest_continuous_travel=max((r['distance'] for r in runs), default=0.), runs=runs)


def configure(library):
    lib = ctypes.CDLL(str(library.resolve()))
    ptr = ctypes.POINTER(ctypes.c_double)
    lib.refuge_observe.argtypes = [ptr, ctypes.c_int]
    lib.refuge_step.argtypes = [ctypes.c_double, ctypes.c_double, ptr]
    lib.refuge_finish.argtypes = [ctypes.c_char_p]
    if hasattr(lib,'replay_projection_reset'):
        lib.replay_projection_reset.argtypes=[ctypes.c_int,ctypes.c_double]
        lib.replay_projection_observe.argtypes=[ptr,ctypes.c_int]
        lib.replay_projection_point.argtypes=[ctypes.c_double,ctypes.c_double,ctypes.c_int,ptr]
        lib.replay_projection_path.argtypes=[ctypes.c_double,ctypes.c_double,ptr,ctypes.c_int,ctypes.c_int,ptr]
        lib.replay_projection_region.argtypes=[ctypes.c_double,ctypes.c_double,ctypes.c_int,ctypes.c_int,ptr]
    return lib, ptr


def explain_replay(lib,ptr,frames,spec,positions,margin):
    """事后评估录像走法；未来落点只作为被检查的候选，不指导在线求解。"""
    stage,lo,hi=spec['stage'],spec['first'],spec['last'];game=spec['game']
    lib.replay_projection_reset({6:30,10:33}[game],margin)
    runs=movement_summary(positions)['runs']
    starts={r['start']:i for i,r in enumerate(runs)};ends={r['end']:i for i,r in enumerate(runs)}
    chosen=set(np.unique(np.round(np.linspace(0,len(runs)-1,min(12,len(runs)))).astype(int)))
    identities={};result=[dict(**r) for r in runs];out=(ctypes.c_double*6)()
    for t in range(len(positions)):
        raw=frames[stage,lo+t][1];rows=canonical_rows(raw,game,identities,t)
        lib.replay_projection_observe(rows.ctypes.data_as(ptr),len(rows))
        if t in starts:
            i=starts[t];r=result[i];p=positions[t]
            lib.replay_projection_point(*p,0,out)
            r['predicted_hold_life']=dict(frames=out[0],available=out[1],censored=bool(out[2]))
            path=np.ascontiguousarray(positions[t+1:r['end']+1])
            if len(path)<120:
                lib.replay_projection_path(*p,path.ctypes.data_as(ptr),len(path),0,out)
                r['predicted_actual_route']=dict(safe=bool(out[0]),landing_life=out[1],available=out[2],censored=bool(out[3]))
            r['actual_hold_life_retrospective_only']=ttc(frames,stage,lo+t,p,limit=min(120,hi-lo-t),extra=.25 if game==6 else 0.)
        if t in ends:
            i=ends[t];r=result[i];lib.replay_projection_point(*positions[t],0,out)
            r['arrival_predicted_hold_life']=dict(frames=out[0],available=out[1],censored=bool(out[2]))
            if i in chosen:
                r['arrival_regions']={}
                for horizon in [15,60,120]:
                    lib.replay_projection_region(*positions[t],0,horizon,out)
                    r['arrival_regions'][horizon]=dict(local_connected_area=out[0],horizontal=out[1],vertical=out[2],
                                                       minimum_room=out[3],available=out[4],censored=bool(out[5]))
    return dict(interpretation='所有predicted字段只使用查询时刻的当前及过去观测，a=0；actual_hold字段仅事后核对，不输入求解器。',
                runs=result, count=len(result),
                starts_with_current_velocity_contact_60=sum(r['predicted_hold_life']['frames']<60 for r in result),
                starts_without_current_velocity_contact_120=sum(r['predicted_hold_life']['censored'] for r in result),
                predicted_replay_paths_safe=sum(r.get('predicted_actual_route',{}).get('safe',False) for r in result))


def run_case(lib, ptr, frames, spec, out, margin, start_area=(0., -208.)):
    stage, lo, hi = spec['stage'], spec['first'], spec['last']
    game = spec['game']
    positions = np.array([frames[stage, tick][0][1:3] for tick in range(lo, hi + 1)])
    assert not any(contact(frames[stage, tick][1], positions[t], extra=.25 if game == 6 else 0.).any()
                   for t, tick in enumerate(range(lo, hi + 1))), '原版成功路线与采样几何不一致'
    os.environ.update(BOSSRUSH_REFUGE_MARGIN=str(margin), BOSSRUSH_REFUGE_TARGET_POLICY='reserve',
                      BOSSRUSH_REFUGE_AREA_X=str(start_area[0]), BOSSRUSH_REFUGE_AREA_Y=str(start_area[1]))
    lib.refuge_reset({6: 30, 10: 33}[game])
    point = (ctypes.c_double * 2)(*positions[0])
    identities = {}
    raw_contacts = []
    for t, tick in enumerate(range(lo, hi + 1)):
        raw = frames[stage, tick][1]
        if contact(raw, np.array(point), extra=.25 if game == 6 else 0.).any():
            raw_contacts.append(t)
        rows = canonical_rows(raw, game, identities, t)
        lib.refuge_observe(rows.ctypes.data_as(ptr), len(rows))
        lib.refuge_step(*point, point)
    prefix = out / spec['key']
    lib.refuge_finish(str(prefix).encode())
    result = json.loads(prefix.with_suffix('.refuge.json').read_text())
    route = np.loadtxt(prefix.with_suffix('.route.tsv'), skiprows=1)
    assert raw_contacts == [int(r['frame']) for r in csv.DictReader(prefix.with_suffix('.hits.tsv').open(), delimiter='\t')], '独立原版几何与内核接触不一致'
    np.savetxt(prefix.with_suffix('.reference.tsv'), np.column_stack((np.arange(len(positions)), positions)),
               delimiter='\t', header='frame\tx\ty', comments='')
    return dict(**spec, control=result, solver=movement_summary(route[:, 1:3]), replay=movement_summary(positions),
                independent_contact_frames=raw_contacts, trace_sha256=hashlib.sha256((Path(spec['scene'])/'native-replay.tsv').read_bytes()).hexdigest())


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--config', required=True, type=Path, help='选段清单；只定位观测数据，不传入控制器')
    p.add_argument('--out', required=True, type=Path)
    p.add_argument('--library', type=Path)
    p.add_argument('--keys', help='只检查清单中的指定选段')
    p.add_argument('--margin', type=float, default=1.)
    p.add_argument('--start-area',default='0,-208',help='与正式运行相同的通用开局区域，不采用录像的未来落点')
    p.add_argument('--explain',action='store_true',help='另以同一a=0模型事后检查录像的每段移动及抽样落脚区')
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    specs = json.loads(a.config.read_text())['cases']
    if a.keys:
        keys = set(a.keys.split(',')); specs = [s for s in specs if s['key'] in keys]
        assert {s['key'] for s in specs} == keys
    kernel = ROOT/'tools/threat_v2/refuge_kernel.cpp'
    library = a.library or a.out/'librefuge.dylib'
    if not a.library:
        source=ROOT/'tools/native_replay/replay_projection.cpp' if a.explain else kernel
        subprocess.run(['clang++', '-O3', '-std=c++17', '-ffp-contract=off', '-DREFUGE_LIBRARY', '-dynamiclib', str(source), '-lz', '-o', str(library)], check=True)
    lib, ptr = configure(library)
    results, audits = [], {}
    for folder, game, reference in dict.fromkeys((s['scene'], s['game'], s['reference']) for s in specs):
        ranges=[(s['stage'],s['first'],s['last']) for s in specs if s['scene']==folder]
        frames, audit = load_scene(Path(folder), Path(reference), game, ranges=ranges)
        audits[folder] = audit
        for spec in specs:
            if spec['scene'] != folder:
                continue
            row = run_case(lib, ptr, frames, spec, a.out, a.margin, tuple(map(float,a.start_area.split(','))))
            if a.explain:
                pos=np.array([frames[spec['stage'],tick][0][1:3] for tick in range(spec['first'],spec['last']+1)])
                row['explanation']=explain_replay(lib,ptr,frames,spec,pos,a.margin)
            results.append(row)
            (a.out/(spec['key']+'.comparison.json')).write_text(json.dumps(row,ensure_ascii=False,indent=2)+'\n')
            print(spec['key'], '碰撞', row['control']['collision_frames'], '反应不足', row['control']['late_notices'],
                  '求解/rep移动段', len(row['solver']['runs']), len(row['replay']['runs']), flush=True)
        del frames
    result = dict(kind='recorded_native_field_current_observation_a0_control_comparison',
                  future_trajectory_input=False, acceleration_assumed=0, live_native_game_execution=False,
                  caveat='后续自机狙仍瞄准原录像位置；固定弹场对照不能代替带输入反馈的原版通关。',
                  kernel_sha256=hashlib.sha256(kernel.read_bytes()).hexdigest(), margin=a.margin, audits=audits, rows=results)
    (a.out/'alignment.json').write_text(json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False)+'\n')


if __name__ == '__main__':
    main()
