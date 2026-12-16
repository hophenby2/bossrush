"""从 Windows 或 macOS 双组原生采样生成可重算的评分、逐卡审计和离线网页。"""
import argparse
import csv
import json
from html import escape
from pathlib import Path

import numpy as np
from score_refuge_difficulty import FIELDS, SAFETY_FIELDS, describe

HERE = Path(__file__).resolve().parent
MODES = ('run', 'shoot')
LABELS = ('不开枪', '开枪')
# 旧七种子样本的公共稳定起点，保留同一取样口径，不能按本次得分重新挑区间。
with np.load(HERE/'difficulty-v12/measurements.npz') as reference:
    START = {int(k[6:]): int(reference[k]) for k in reference.files if k.startswith('start_')}
COLUMNS = FIELDS+['active_records', 'warnings', 'timed_warnings']
SAFETY_COLUMNS = COLUMNS + SAFETY_FIELDS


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
        raise ValueError('新旧视野测量不能混合计分')
    safety = widths == {len(SAFETY_COLUMNS)}
    info=dict(schema=2 if safety else 1,seed=seed,columns=SAFETY_COLUMNS if safety else COLUMNS,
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


def measure(z, start, end, *, trend=False):
    if end<=start:
        return None
    if z.shape[1] not in (len(COLUMNS),len(SAFETY_COLUMNS)):
        raise ValueError('测量列不匹配')
    width = min(120,end-start)
    series = z[start:end,:14]
    safety = z[start:end,len(COLUMNS):] if z.shape[1]==len(SAFETY_COLUMNS) else None
    stats=describe(series,start,width=width,safety=safety)
    if safety is not None:
        # 两次均用本局同一段的 25 列测量，旧分对应调整前的安全区公式。
        stats['previous']=describe(series,start,width=width,safety=safety,previous_safety=True)['score']
        stats['switches']=int(np.count_nonzero(series[:,0]))
        timed = np.any(series[:,4:6] > 0,axis=1)
        stats['sensitive']=int(np.count_nonzero((series[:,0]>0) & timed))
        stats['hold_only']=int(np.count_nonzero((series[:,0]>0) & (series[:,3]>0) & ~timed))
        for name,value in zip(SAFETY_FIELDS, safety.mean(axis=0,dtype='f8')):
            stats[name]=value if name=='incoming' else value*100
    curve = stats.pop('curve')
    stats.pop('onset')
    result = {k:[round(x,3) for x in v] if isinstance(v,list) else round(v,4)
              for k,v in stats.items()}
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
        safety=info['schema']==2
        if info['schema'] not in (1,2) or info['columns']!=(SAFETY_COLUMNS if safety else COLUMNS):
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
        w.writerow(['练习键','card_id','作品','卡名','类型','位置','种子基数','射击','帧数','计分首帧','共同截止帧_不含',
                    '机控','视野','综合','平均机控','平均视野','平均综合','峰值机控','峰值视野','峰值综合',
                    '机控峰起帧','视野峰起帧','综合峰起帧','同段机控','同段视野','同段综合',
                    '切键每秒','短按每秒','急停每秒','时机敏感百分比','方向分歧','12帧漏判百分比','24帧漏判百分比',
                    '自机弹在场帧','Boss确认伤害','其他敌机确认受伤数','其他敌机血量归零次数','预警在场帧',
                    '有已知时点帧','含未知时点帧','原生回调帧','几何接触帧','差异帧','接触并集帧','首接触',
                    '余量违规帧','未找到完整路线次数','雪莲华源tick','屏内普通弹在场帧']+
                   (['接近弹方向分歧','前12帧封口百分比','后12帧封口百分比','前12帧停留紧迫度百分比',
                     '后12帧停留紧迫度百分比','初始可用出口百分比','12帧修正覆盖百分比','24帧修正覆盖百分比',
                     '旧公式同路线机控','旧公式同路线视野','旧公式同路线综合'] if safety else []))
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
                           ([*(s.get(k) for k in SAFETY_FIELDS),*s.get('previous',[None]*3)] if safety else []))
    page=(HERE/'windows_difficulty.template.html').read_text('utf8')
    platform = 'WINDOWS'
    if macos:
        platform = 'macOS　/　' + info['planner'].rsplit('_', 1)[-1]
    if safety:
        platform += '　/　安全区与切键风险评分'
    page = page.replace('__PLATFORM__', escape(platform))
    blob=json.dumps(dict(rows=rows,**info),ensure_ascii=False,separators=(',',':'),allow_nan=False)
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
