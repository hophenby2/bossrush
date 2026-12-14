"""核验同一 macOS 原生全库的一轮数据，或逐局比较两轮。时间和接触按宿主帧统计。"""
import argparse
import base64
import csv
import itertools
import json
from collections import Counter
from pathlib import Path

import numpy as np

from score_windows_catalogue import START, measure
from run_macos_difficulty import verify
from run_windows_difficulty import selected

MODES = {'run': '不开枪', 'shoot': '开枪'}


def write_table(path, data, columns=None):
    with path.open('w', encoding='utf-8-sig', newline='') as f:
        out = csv.DictWriter(f, fieldnames=columns or list(data[0]))
        out.writeheader()
        out.writerows(data)


def count_segments(ticks):
    lengths = [len(list(g)) for _, g in itertools.groupby(enumerate(ticks), lambda p: p[1]-p[0])]
    return len(lengths), max(lengths, default=0)


def pack_route(positions, ticks):
    # 留下每次变向、停步和接触的实际坐标，按百分之一像素保存。只用于绘制。
    xy = positions[:, 1:3]
    velocity = np.diff(xy, axis=0)
    ends = np.flatnonzero(np.max(abs(np.diff(velocity, axis=0)), axis=1) > .001)+1
    selected = np.unique(np.r_[0, ends, np.asarray(ticks, dtype=int), len(xy)-1])
    data = np.zeros((len(selected), 4), dtype='<i4')
    data[:, 0] = selected
    data[:, 1:3] = np.rint(xy[selected]*100)
    data[:, 3] = np.isin(selected, ticks)
    return base64.b64encode(data.tobytes()).decode('ascii')


def read_one(base, spec, card, mode, geometry, routes=None):
    key, seed = card['key'], spec['seed']
    folder = base / f'{mode}-{seed}'
    n, hits = verify(folder, key, mode, seed, spec['fingerprint'])
    raw = json.loads((folder / f'{key}.capture.json').read_text())
    meta = json.loads((folder / f'{key}.refuge.json').read_text())
    if raw['spec'] != card:
        raise ValueError(f'{key} 入口定义与目录不一致')
    ticks = raw.get('native_collision_ticks', [])
    segments, longest = count_segments(ticks)
    positions = np.loadtxt(folder / f'{key}.commands.tsv', skiprows=1, usecols=(0, 3, 4), ndmin=2)
    if not np.isfinite(positions).all() or not np.array_equal(positions[:, 0], np.arange(n)):
        raise ValueError(f'{key} 逐帧输入无效')
    if routes is not None:
        routes[key, mode] = pack_route(positions, ticks)
    series = np.fromfile(folder / f'{key}.difficulty.f32', '<f4').reshape(-1, 17)
    score = measure(series, START.get(key, 0), n)
    motor, sight, overall = score['score'] if score is not None else ('', '', '')
    dx, dy = np.diff(positions[:, 1:3], axis=0).T
    signs = np.sign(dx[abs(dx) > .0001])
    contact = Counter()
    for line in (folder / f'{key}.hit_geometry.tsv').read_text().splitlines():
        fields = line.split()
        kind = int(float(fields[7]))
        contact[geometry[kind]] += 1
    if sum(contact.values()) != hits:
        raise ValueError(f'{key} 接触形状数量不符')
    info = {'练习键': key, '模式': MODES[mode], '作品': card['work'], '卡名': card['name'],
            '版本': meta['route_planner'], '种子基数': seed, '帧数': n, '接触帧': hits,
            '接触段': segments, '首次接触': ticks[0] if hits else '', '最长连续': longest,
            '余量不足': meta['margin_violation_frames'], '断路': meta['incomplete_plans'],
            '无完整通路': meta['short_horizons'], '提前更新': meta['early_updates'],
            '更新次数': meta['updates'], '主动脱困': meta['escape_plans'],
            '横移': round(abs(dx).sum(), 2), '纵移': round(abs(dy).sum(), 2),
            '横向换向': int(np.count_nonzero(np.diff(signs))), '最小横坐标': round(positions[:, 1].min(), 2),
            '最大横坐标': round(positions[:, 1].max(), 2), '观测条数': raw['records'],
            '非法移动': meta['illegal_motion_frames'], '自机狙更新': meta['stream_updates'],
            '稀疏计费窗口': meta['stream_pulls'], '曲线匹配': meta['curve_samples'],
            '伸展光柱匹配': meta['beam_samples'], '光柱周期匹配': meta['period_matches'],
            '波次计费': meta['pulse_updates'], '交会预警': meta['convergences'],
            '换编号匹配': meta.get('renewed_matches', ''), '宽光束预警': meta.get('beam_previews', ''),
            '机控': motor, '视野': sight, '综合': overall, '接触形状': json.dumps(contact, sort_keys=True)}
    return info, ticks


def load(base, dest, recheck=None, routes=None):
    spec = json.loads((base / 'run.json').read_text())
    manifest = json.loads((base / 'catalogue.json').read_text())
    cards = sorted(selected(manifest['cards']), key=lambda c: c['key'])
    geometry = {i: s for s, i in manifest['shapes'].items()}
    if 'levels' in spec:
        raise ValueError('基线和优化轮必须为全量任务')
    levels = []
    if recheck:
        extra = json.loads((recheck / 'run.json').read_text())
        levels = extra['levels']
        other = json.loads((recheck / 'catalogue.json').read_text())
        if (spec['seed'] != extra['seed'] or spec['batch'] != extra['batch']
                or manifest['cards'] != other['cards'] or manifest['shapes'] != other['shapes']):
            raise ValueError('补测目录、批次或种子不一致')
    data = {}
    for c in cards:
        source, config = (recheck, extra) if c['level'] in levels else (base, spec)
        for m in MODES:
            data[c['key'], m] = read_one(source, config, c, m, geometry, routes)
    if len(data) != 2*len(cards) or len({r['版本'] for r, _ in data.values()}) != 1:
        raise ValueError('重复练习键或混用求解器版本')
    write_table(dest / f'{base.name}-明细.csv', [r for r, _ in data.values()])
    for mode in MODES:
        rows = [r for (_, m), (r, _) in data.items() if m == mode]
        print(base.name, mode, len(rows), '局', sum(r['接触帧'] > 0 for r in rows), '局有接触',
              {s: round(sum(r[s] for r in rows), 2) for s in
               ['帧数', '接触帧', '接触段', '余量不足', '断路', '无完整通路', '更新次数', '非法移动', '横移', '纵移']})
    return data


def compare(old, new, dest):
    if old.keys() != new.keys():
        raise ValueError('两轮练习键或模式不一致')
    pairs = []
    for item, (a, ta) in old.items():
        b, tb = new[item]
        row = {k: a[k] for k in ('练习键', '模式', '作品', '卡名', '种子基数')}
        if any(row[k] != b[k] for k in row):
            raise ValueError(f'{item} 两轮信息不一致')
        n = min(a['帧数'], b['帧数'])
        for k in ('帧数', '接触帧', '接触段', '首次接触', '最长连续', '余量不足', '断路',
                  '无完整通路', '提前更新', '横移', '纵移', '横向换向', '机控', '视野', '综合', '接触形状'):
            row['基线'+k], row['优化'+k] = a[k], b[k]
        row.update(接触帧差=b['接触帧']-a['接触帧'], 共同帧数=n, 基线同段=sum(t < n for t in ta),
                   优化同段=sum(t < n for t in tb))
        pairs.append(row)
    write_table(dest / '逐局对比.csv', pairs)
    worse = [p for p in pairs if p['接触帧差'] > 0]
    worse.sort(key=lambda p: (p['基线接触帧'] != 0, -p['接触帧差']))
    write_table(dest / '回退清单.csv', worse, list(pairs[0]))
    for mode in MODES.values():
        group = [p for p in pairs if p['模式'] == mode]
        print(mode, '减少 / 不变 / 增加', [sum(np.sign(r['接触帧差']) == s for r in group) for s in (-1, 0, 1)],
              '消除 / 新增', sum(r['基线接触帧'] > 0 == r['优化接触帧'] for r in group),
              sum(r['优化接触帧'] > 0 == r['基线接触帧'] for r in group),
              '共同区间', sum(r['基线同段'] for r in group), sum(r['优化同段'] for r in group))


def write_page(path, old, new, routes):
    def single(record, line):
        r, ticks = record
        return [r[k] for k in ('帧数', '接触帧', '接触段', '首次接触', '最长连续', '断路', '余量不足',
                                '横移', '纵移', '横向换向', '综合')] + [line]
    table = []
    for item, pair in old.items():
        a, ta = pair
        b, tb = new[item]
        n = min(a['帧数'], b['帧数'])
        table.append([a['练习键'], a['模式'], a['作品'], a['卡名'],
                      single(pair, routes[0][item]), single(new[item], routes[1][item]),
                      sum(t < n for t in ta), sum(t < n for t in tb)])
    first = next(iter(old))
    versions = [batch[first][0]['版本'].rsplit('_', 1)[1] for batch in (old, new)]
    blob = dict(rows=table, seed=old[first][0]['种子基数'], versions=versions)
    template = Path(__file__).with_name('macos_comparison.template.html').read_text('utf8')
    data = json.dumps(blob, ensure_ascii=False, separators=(',', ':'), allow_nan=False)
    path.write_text(template.replace('__DATA__', data.replace('</', '<\\/')), 'utf8')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline', type=Path)
    p.add_argument('candidate', nargs='?', type=Path)
    p.add_argument('--out', required=True, type=Path)
    p.add_argument('--baseline-recheck', type=Path, help='整作补测的独立基线目录，同时替换双组')
    p.add_argument('--html', action='store_true', help='一并保存可离线查看的走位与接触对比')
    args = p.parse_args()
    if args.html and not args.candidate:
        p.error('生成对比页面需要两轮数据')
    args.out.mkdir(parents=True, exist_ok=True)
    routes = ({}, {}) if args.html else (None, None)
    old = load(args.baseline, args.out, args.baseline_recheck, routes[0])
    if args.candidate:
        new = load(args.candidate, args.out, routes=routes[1])
        compare(old, new, args.out)
        if args.html:
            write_page(args.out / '走位对比.html', old, new, routes)


if __name__ == '__main__':
    main()
