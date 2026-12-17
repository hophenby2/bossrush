"""从 Windows 或 macOS 双组原生采样生成可重算的评分、逐卡审计和离线网页。"""
import argparse
import csv
import json
from html import escape
from pathlib import Path

import numpy as np
from score_refuge_difficulty import (FIELDS, SAFETY_FIELDS, MOTOR_RISK_FIELDS, MOTOR_SCHEMAS,
                                     ACTION_FIELDS, PAIRED_FIELDS, RATE_FIELDS, SHIFTS, describe, motor_cost,
                                     switch_limits, timing_steps, stand_urgency, MOTOR_SCORE_FACTOR, VISION_SCORE_FACTOR,
                                     key_presses, press_cost, READING_FIELDS, reading_factors,
                                     reading_contributions)

HERE = Path(__file__).resolve().parent
MODES = ('run', 'shoot')
LABELS = ('不开枪', '开枪')
# 旧七种子样本的公共稳定起点，保留同一取样口径，不能按本次得分重新挑区间。
with np.load(HERE/'difficulty-v12/measurements.npz') as reference:
    START = {int(k[6:]): int(reference[k]) for k in reference.files if k.startswith('start_')}
COLUMNS = FIELDS+['active_records', 'warnings', 'timed_warnings']
SAFETY_COLUMNS = COLUMNS + SAFETY_FIELDS
RISK_COLUMNS = SAFETY_COLUMNS + MOTOR_RISK_FIELDS
ACTION_COLUMNS = RISK_COLUMNS + ACTION_FIELDS
READING_COLUMNS = ACTION_COLUMNS + READING_FIELDS
PAIRED_COLUMNS = RISK_COLUMNS + PAIRED_FIELDS + READING_FIELDS
RATE_COLUMNS = RISK_COLUMNS + RATE_FIELDS + READING_FIELDS
SCHEMAS = {1:COLUMNS, 2:SAFETY_COLUMNS, 3:SAFETY_COLUMNS+MOTOR_SCHEMAS[1], 4:RISK_COLUMNS,
           5:ACTION_COLUMNS, 6:READING_COLUMNS, 7:PAIRED_COLUMNS, 8:RATE_COLUMNS}


def read_run(path, key, mode, seed, card=None):
    from run_windows_difficulty import covered
    raw = json.loads((path/f'{key}.capture.json').read_text('utf8'))
    meta = json.loads((path/f'{key}.refuge.json').read_text('utf8'))
    series = np.fromfile(path/f'{key}.difficulty.f32', '<f4').reshape(-1, len(COLUMNS))
    if not (raw['seed'] == seed and raw['spec']['key'] == key and raw['firing'] == (mode == 'shoot')
            and covered(raw) and raw['lifecycle_complete'] and raw['geometry_complete']
            and raw['ended'] == 'card_end' and raw['feedback'] and not raw['issues']
            and len(series) == meta['frames'] == raw['sampled_frames'] and len(series)
            and np.isfinite(series).all() and meta['collision_frames'] == series[:,13].sum()
            and (0 < raw['shot_frames'] <= len(series) if mode == 'shoot' else raw['shot_frames']==0)
            and np.all(series[:,16] <= series[:,15])
            and len(raw.get('native_collision_ticks', [])) == raw.get('native_collision_frames', 0)
            and not meta['illegal_motion_frames']):
        raise ValueError(f'{key} {mode} 采样或合法移动审计不通过')
    if card is not None and raw['spec'] != card:
        raise ValueError(f'{key} 练习入口与目录不一致')
    if raw['spec']['level']==36 and not raw['sourceTicks']:
        raise ValueError(f'{key} 未捕获雪莲华源 tick')
    take = ('native_collision_ticks', 'shot_frames', 'other_damaged', 'other_depleted',
            'boss_damage', 'sourceTicks', 'shapes', 'fingerprint', 'records')
    audit = {k: raw[k] for k in take if k in raw}
    for k in ('margin_violation_frames','incomplete_plans','updates'):
        audit[k]=meta[k]
    # 原归档没有这些字段。保留新版本的断路、提前更新与观测模型计数，避免把未测值补成零。
    for k in ('route_planner', 'short_horizons', 'escape_plans', 'review_interval', 'early_updates',
              'curve_samples', 'beam_samples', 'body_samples', 'beam_period', 'period_matches',
              'pulse_updates', 'convergences', 'stream_updates', 'stream_pulls', 'stream_turns',
              'renewed_matches', 'beam_previews', 'trend_samples', 'direct_waves', 'fan_waves'):
        if k in meta:
            audit[k] = meta[k]
    audit['motor_margin'] = meta.get('motor_margin', 'fixed_2px')
    audit['vision_margin_frames'] = meta.get('vision_margin_frames')
    schema = meta.get('vision_schema', 0)
    if schema == 1:
        aux = np.fromfile(path/f'{key}.vision.f32', '<f4').reshape(-1, len(SAFETY_FIELDS))
        if (len(aux) != len(series) or not np.isfinite(aux).all() or
                np.any(aux < 0) or np.any(aux > 1.00001) or
                np.any(aux[:,6:8] + series[:,[7,10]] > 1.00001)):
            raise ValueError(f'{key} {mode} 安全区测量未对齐或超出范围')
        series = np.column_stack((series, aux))
    elif schema != 0:
        raise ValueError(f'未知视野采样版本 {schema}')
    motor = meta.get('motor_schema', 0)
    if motor in MOTOR_SCHEMAS and schema == 1:
        risk = np.fromfile(path/f'{key}.motor.f32', '<f4').reshape(-1,len(MOTOR_SCHEMAS[motor]))
        if (len(risk)!=len(series) or not np.isfinite(risk).all() or np.any((risk<0)|(risk>1))
                or np.any(risk[series[:,0]==0])):
            raise ValueError(f'{key} {mode} 切键余量测量未对齐或超出范围')
        series = np.column_stack((series,risk))
    elif motor != 0:
        raise ValueError(f'切键测量版本 {motor} 与视野版本 {schema} 不兼容')
    actions = meta.get('action_schema',0)
    audit['action_schema']=actions
    if actions in (1,2,3) and motor==2 and (actions==1 or meta.get('reading_schema')==1):
        fields={1:ACTION_FIELDS,2:PAIRED_FIELDS,3:RATE_FIELDS}[actions]
        samples = np.fromfile(path/f'{key}.actions.f32','<f4').reshape(-1,len(fields))
        if len(samples)!=len(series):
            raise ValueError(f'{key} {mode} 方向键测量帧数不匹配')
        key_presses(samples)
        series = np.column_stack((series,samples))
    elif actions!=0:
        raise ValueError(f'方向键测量版本 {actions} 与切键版本 {motor} 不兼容')
    reading = meta.get('reading_schema',0)
    if reading==1 and actions in (1,2,3):
        samples = np.fromfile(path/f'{key}.reading.f32','<f4').reshape(-1,len(READING_FIELDS))
        if len(samples)!=len(series):
            raise ValueError(f'{key} {mode} 分层视野测量帧数不匹配')
        reading_factors(samples)
        series = np.column_stack((series,samples))
    elif reading!=0:
        raise ValueError(f'分层视野版本 {reading} 与按压版本 {actions} 不兼容')
    return series, audit


def can_reuse_contact(level, series, audit):
    # 新版同时修正了栖霞园光背所属、祈华梦半轴与事后圆周接触。旧版只保留其他作品中
    # 几何接触逐帧等于原生回调的组，不能用相同总次数替代相同帧号。
    return level not in (39,41) and set(np.flatnonzero(series[:,13]))==set(audit.get('native_collision_ticks',[]))


def collect(base, folder, seed, partial=False, previous_rotation=None, previous_contact=None, current=None,
            previous_visual=None, *, macos=False):
    from run_windows_difficulty import selected, rotation_independent
    if macos:
        spec = json.loads((base/'run.json').read_text('utf8'))
        if spec['seed'] != seed or not spec['fingerprint'] or spec.get('levels'):
            raise ValueError('macOS 评分要求完整目录和与采集一致的基础种子')
        if partial or any((current, previous_rotation, previous_contact, previous_visual)):
            raise ValueError('macOS 全库不能混用 Windows 的分批兼容选项')
        current = spec['fingerprint']
    catalog = json.loads((base/'catalogue.json').read_text('utf8'))['cards']
    cards=selected(catalog)
    keys={c['key'] for c in cards}
    if not cards or len(keys)!=len(cards):
        raise ValueError('目录为空或练习键重复')
    data, table, missing = {}, [], []
    for card in cards:
        key=card['key']
        row, pair = dict(card=card), {}
        for mode in MODES:
            try:
                series, audit=read_run(base/f'{mode}-{seed}',key,mode,seed,card if macos else None)
                if macos and (audit['fingerprint'] != current or
                              audit.get('native_collision_ticks', []) != np.flatnonzero(series[:,13]).tolist()):
                    raise ValueError(f'{key} 采样指纹或原生接触帧不符')
                if macos:
                    # 宿主仅在 Windows 挂接 Damage。macOS 的初始化值 0 不能用作观测值。
                    for field in ('other_damaged', 'other_depleted', 'boss_damage'):
                        audit.pop(field, None)
                version=audit['fingerprint']
                if current and version not in (current,previous_rotation,previous_contact,previous_visual):
                    raise ValueError(f'{key} 未核对的采样指纹')
                if version==previous_rotation:
                    capture=json.loads((base/f'{mode}-{seed}'/f'{key}.capture.json').read_text('utf8'))
                    if not rotation_independent(capture):
                        raise ValueError(f'{key} 必须复跑旋转矩形')
                if previous_contact and version in (previous_contact,previous_rotation):
                    if not can_reuse_contact(card['level'],series,audit):
                        raise ValueError(f'{key} 必须复跑所属绑定或圆周接触')
                row[mode]=audit
                pair[f'{mode}_{key}']=series
            except (FileNotFoundError,ValueError) as exc:
                if not partial:
                    missing.append((key,mode,str(exc)))
        if len(pair)==len(MODES):
            table.append(row)
            data.update(pair)
    if missing:
        raise RuntimeError(f'{len(missing)} 组尚未通过审计，前十项为 {missing[:10]}')
    if not table:
        raise ValueError('没有配对完成的测试')
    fingerprints = {row[mode]['fingerprint'] for row in table for mode in MODES}
    if len(fingerprints-{previous_rotation,previous_contact,previous_visual})>1:
        raise ValueError('检测到多个版本的求解器或采样器')
    widths={z.shape[1] for z in data.values()}
    if len(widths)!=1:
        raise ValueError('新旧视野或切键测量不能混合计分')
    margins={(row[mode]['motor_margin'],row[mode]['vision_margin_frames']) for row in table for mode in MODES}
    if len(margins)!=1:
        raise ValueError('不同切键或视野余量的测量不能混合计分')
    motor_margin,vision_margin=margins.pop()
    schema=next(k for k,fields in SCHEMAS.items() if widths=={len(fields)})
    versions={row[mode]['action_schema'] for row in table for mode in MODES}
    if len(versions)!=1:
        raise ValueError('不同方向键风险测量不能混合计分')
    info=dict(schema=schema,seed=seed,columns=SCHEMAS[schema],action_schema=versions.pop(),
              motor_margin=motor_margin,vision_margin_frames=vision_margin,
              expected=len(cards),catalogue=len(catalog),previous_rotation=previous_rotation,
              previous_contact=previous_contact,previous_visual=previous_visual,current=current,
              roads=sum(c.get('role')=='road' for c in catalog),rows=table,
              excluded=[c for c in catalog if c['key'] not in keys])
    if macos:
        planners = {row[mode]['route_planner'] for row in table for mode in MODES}
        if len(planners) != 1:
            raise ValueError('macOS 采样混用了多个求解器版本')
        info.update(platform='macOS', planner=planners.pop())
    data['manifest']=np.frombuffer(json.dumps(info,ensure_ascii=False,separators=(',',':')).encode(),dtype='u1')
    folder.mkdir(exist_ok=True,parents=True)
    np.savez_compressed(folder/('macos.npz' if macos else 'windows.npz'),**data)


def measure(z, start, end, *, trend=False, mode=None):
    if end<=start:
        return None
    if z.shape[1] not in {len(cols) for cols in SCHEMAS.values()}:
        raise ValueError('测量列不匹配')
    width = min(120,end-start)
    series = z[start:end,:14]
    safety = z[start:end,len(COLUMNS):len(SAFETY_COLUMNS)] if z.shape[1]>=len(SAFETY_COLUMNS) else None
    risk = z[start:end,len(SAFETY_COLUMNS):len(RISK_COLUMNS)] if z.shape[1]>len(SAFETY_COLUMNS) else None
    five = z.shape[1]>=len(RISK_COLUMNS)
    paired = z.shape[1]>=len(ACTION_COLUMNS)
    action_end=z.shape[1]-len(READING_FIELDS) if z.shape[1]>=len(READING_COLUMNS) else len(ACTION_COLUMNS)
    reading = z[start:end,action_end:] if z.shape[1]>action_end else None
    if mode not in (None,'press','switch') or (mode=='press' and not paired):
        raise ValueError('整次按压需要独立的四方向键测量')
    by_key = paired and mode!='switch'
    limits = switch_limits(z)[start:end] if five else None
    urgency = None
    key_cost = None
    switch_steps = None
    if paired:
        actions=z[:,len(RISK_COLUMNS):action_end]
        events=key_presses(actions)
        if actions.shape[1]==len(RATE_FIELDS):
            # 用整关倍率，保留片段起始切键提前到片段外的容限。
            switch_steps=timing_steps(actions[:,-1],start+np.flatnonzero(series[:,0]>0))
        key_cost=press_cost(len(z),events)[start:end]
        urgency=actions[start:end,1]
    elif five:
        # 旧采样没有同向路径。按关对齐前后两段的首次失守记录，禁止跨片段重新配对。
        urgency=stand_urgency(z[:,len(COLUMNS):len(SAFETY_COLUMNS)])[start:end]
    stats=describe(series,start,width=width,safety=safety,motor_risk=risk,limits=limits,
                   urgency=urgency,key_cost=key_cost if by_key else None,reading=reading,switch_steps=switch_steps)
    if reading is not None:
        stats.update(zip(READING_FIELDS,reading.mean(axis=0,dtype='f8')))
        stats['rooms_score'],stats['local_score']=reading_contributions(
            reading,width,stats['pos'][1]-start)
        stats['prior_vision']=describe(series,start,width=width,safety=safety,motor_risk=risk,
                                       urgency=urgency,limits=limits,switch_steps=switch_steps)['score'][1]
    if safety is not None:
        # 同一弹场和视野，仅比较两套机控。旧归档保留原来的切键对照。
        stats['previous']=describe(series,start,width=width,safety=safety,
                                   previous_safety=risk is None,raw_motor=risk is not None,
                                   motor_risk=risk if five else None,previous_motor=five and not paired,
                                   urgency=urgency,limits=limits,reading=reading,switch_steps=switch_steps,
                                   key_cost=key_cost if paired and not by_key else None)['score']
        if paired:
            part=[e for e in events if start<=e.tick<end]
            stats.update(presses=len(part),press_charged=sum(e.cost>0 for e in part),
                         stand_urgency=float(actions[start:end,0].mean()),
                         heading_urgency=float(urgency.mean()))
        stats['switches']=int(np.count_nonzero(series[:,0]))
        if risk is not None:
            stats['charged']=int(np.count_nonzero(motor_cost(series,risk,limits=limits,switch_steps=switch_steps)))
            stats['cancelled']=stats['switches']-stats['charged']
        if five:
            timed = np.any(risk[:,:len(SHIFTS)]>0,axis=1)
            need = risk[:,-1]>0
        else:
            timed = np.any(series[:,4:6]>0,axis=1)
            need = series[:,3]>0
        stats['sensitive']=int(np.count_nonzero((series[:,0]>0) & timed))
        stats['hold_only']=int(np.count_nonzero((series[:,0]>0) & need & ~timed))
        for name,value in zip(SAFETY_FIELDS, safety.mean(axis=0,dtype='f8')):
            stats[name]=value if name=='incoming' else value*100
    curve = stats.pop('curve')
    stats.pop('onset')
    result = {k:[round(x,3) for x in v] if isinstance(v,list) else round(v,4)
              for k,v in stats.items()}
    if five:
        # 保留两项的精度，导出后也可直接核对几何平均。
        for name in ('score','avg','peak','previous'):
            result[name] = stats[name]
    if trend:
        # 展示每半秒的窗口，额外保留各轴峰值和最后一个窗口。评分仍使用逐帧窗口。
        peaks = set(stats['pos'])
        result['trend'] = [[int(t), *scores] for t, *scores in curve
                           if (t-start) % 30 == 0 or t in peaks or t == curve[-1][0]]
    return result


def audit_run(z, audit, start, common, *, trend=False):
    physics=set(np.flatnonzero(z[:,13]).tolist())
    native=set(audit.get('native_collision_ticks',[]))
    return dict(n=len(z), geo=len(physics), native=len(native), diff=len(native^physics),
                first=min(physics | native, default=None), hits=len(physics | native),
                active=int(np.count_nonzero(z[:,14])),
                timed=int(np.count_nonzero(z[:,16])), warnings=int(np.count_nonzero(z[:,15])),
                unknown=int(np.count_nonzero(z[:,15]>z[:,16])),
                shot=audit['shot_frames'], damaged=audit.get('other_damaged'), depleted=audit.get('other_depleted'),
                boss=round(audit['boss_damage'],1) if 'boss_damage' in audit else None, ticks=audit['sourceTicks'],
                incomplete=audit['incomplete_plans'], margin=audit['margin_violation_frames'],
                **{k: audit[k] for k in ('direct_waves', 'fan_waves', 'stream_updates',
                                         'stream_pulls', 'stream_turns', 'trend_samples',
                                         'beam_period', 'period_matches') if k in audit},
                full=measure(z,start,len(z),trend=trend), common=measure(z,start,common,trend=trend))


def export(folder, *, macos=False):
    rows=[]
    with np.load(folder/('macos.npz' if macos else 'windows.npz'),allow_pickle=False) as data:
        info=json.loads(data['manifest'].tobytes())
        safety=info['schema']>=2
        if info['schema'] not in SCHEMAS or info['columns']!=SCHEMAS[info['schema']]:
            raise ValueError('测量列不匹配')
        if info.get('platform', 'Windows') != ('macOS' if macos else 'Windows'):
            raise ValueError('测量归档与目标平台不匹配')
        info.pop('excluded',None)
        for row in info.pop('rows'):
            c=row['card']
            k=c['key']
            z=[data[f'{mode}_{k}'] for mode in MODES]
            start,common=START.get(k,0),min(map(len,z))
            if any(v.shape[1]!=len(info['columns']) for v in z):
                raise ValueError(f'{k} 测量版本与归档表头不符')
            a,b=[audit_run(v,row[mode],start,common,trend=macos or safety) for v,mode in zip(z,MODES)]
            rows.append(dict(key=k,id=c.get('id'),name=c['name'],work=c['work'],level=c['level'],
                             role=c.get('role'),spell=c['spell'],start=start,common=common,a=a,b=b))
    rows.sort(key=lambda r:(r['level'],r['key']))
    with (folder/'scores.csv').open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f,lineterminator='\n')
        motor_unit = '机控费用' if info['schema']>=4 else '机控'
        paired = info['schema']>=5
        comparison = '同路线切键版' if paired else '旧公式同路线'
        w.writerow(['练习键','card_id','作品','卡名','类型','位置','种子基数','射击','帧数','计分首帧','共同截止帧_不含',
                    '机控','视野','综合','平均'+motor_unit,'平均视野','平均综合','峰值'+motor_unit,'峰值视野','峰值综合',
                    '机控峰起帧','视野峰起帧','综合峰起帧','同段机控','同段视野','同段综合',
                    '切键每秒','短按每秒','急停每秒','时机敏感百分比','方向分歧','12帧漏判百分比','24帧漏判百分比',
                    '自机弹在场帧','Boss确认伤害','其他敌机确认受伤数','其他敌机血量归零次数','预警在场帧',
                    '有已知时点帧','含未知时点帧','原生回调帧','几何接触帧','差异帧','接触并集帧','首接触',
                    '余量违规帧','未找到完整路线次数','雪莲华源tick','屏内普通弹在场帧']+
                   (['接近弹方向分歧','前12帧封口百分比','后12帧封口百分比','前12帧停留紧迫度百分比',
                     '后12帧停留紧迫度百分比','初始可用出口百分比','12帧修正覆盖百分比','24帧修正覆盖百分比',
                     comparison+'机控',comparison+'视野',comparison+'综合'] if safety else [])+
                   (['计费切键次数','归零切键次数'] if info['schema']>=3 else [])+
                   (['方向键按压次数','计费按压次数','原地紧迫度均值','改向紧迫度均值'] if paired else [])+
                   (['原视野分','大空区贡献','局部贡献',*READING_FIELDS] if info['schema']>=6 else []))
        for r in rows:
            for mode,label in zip(('a','b'),LABELS):
                x=r[mode]
                s=x['full'] or {}
                w.writerow([r['key'],r['id'],r['work'],r['name'],'符卡' if r['spell'] else '非符',
                            r['role'],info['seed'],label,x['n'],r['start'],r['common'],
                            *(v for axis in ('score','avg','peak','pos') for v in s.get(axis,[None]*3)),
                            *((x['common'] or {}).get('score',[None]*3)),
                            *(s.get(k) for k in ('rate','short','brake','precision','scatter','miss12','miss24')),
                            *(x[k] for k in ('shot','boss','damaged','depleted','warnings','timed','unknown','native',
                                             'geo','diff','hits','first','margin','incomplete','ticks','active'))]+
                           ([*(s.get(k) for k in SAFETY_FIELDS),*s.get('previous',[None]*3)] if safety else [])+
                           ([s.get('charged'),s.get('cancelled')] if info['schema']>=3 else [])+
                           ([s.get(k) for k in ('presses','press_charged','stand_urgency','heading_urgency')]
                            if paired else [])+
                           ([s.get(k) for k in ('prior_vision','rooms_score','local_score',*READING_FIELDS)]
                            if info['schema']>=6 else []))
    page=(HERE/'windows_difficulty.template.html').read_text('utf8')
    platform = 'WINDOWS'
    if macos:
        platform = 'macOS　/　' + info['planner'].rsplit('_', 1)[-1]
    if paired:
        platform += '　/　方向键按压与切键评分'
    elif safety:
        platform += '　/　安全区与切键风险评分'
    page = page.replace('__PLATFORM__', escape(platform))
    blob=json.dumps(dict(info, rows=rows, motorFactor=MOTOR_SCORE_FACTOR, visionFactor=VISION_SCORE_FACTOR),
                    ensure_ascii=False,separators=(',',':'),allow_nan=False)
    with (folder/'index.html').open('w',encoding='utf8',newline='\n') as page_out:
        page_out.write(page.replace('__RESULTS__',blob.replace('</','<\\/')))
    print(f"完成 {len(rows)}/{info['expected']} 张")
    for k in ('a','b'):
        print(LABELS[k=='b'],sum(r[k]['n'] for r in rows),'帧',
              {field:sum(bool(r[k][field]) for r in rows) for field in
               ('hits','diff','damaged','depleted','timed','unknown','shot','incomplete')
               if any(r[k][field] is not None for r in rows)})


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--base',type=Path)
    p.add_argument('--macos',action='store_true',help='使用 macOS 全库归档与采集指纹')
    p.add_argument('--output',type=Path)
    p.add_argument('--seed',type=int,default=20260916)
    p.add_argument('--partial',action='store_true',help='仅供复核已完成的配对')
    p.add_argument('--previous-rotation')
    p.add_argument('--previous-contact')
    p.add_argument('--previous-visual')
    p.add_argument('--current',help='核对归档时允许的当前完整指纹')
    args=p.parse_args()
    folder = args.output or HERE/('difficulty-macos' if args.macos else 'difficulty-windows')
    if args.base:
        collect(args.base,folder,args.seed,args.partial,args.previous_rotation,args.previous_contact,
                args.current,args.previous_visual,macos=args.macos)
    export(folder,macos=args.macos)
