#!/usr/bin/env python3
"""核对原版实测回放并分割符卡。绝不把输入尾记录补成位置帧。"""
import argparse
from bisect import bisect_right
from collections import Counter
import csv
import hashlib
import json
import math
from pathlib import Path
import replay_file


EXE_SHA256 = {
    6: '9f76483c46256804792399296619c1274363c31cd8f1775fafb55106fb852245',
    7: '35467eaf8dc7fc85f024f16fb2037255f151cefda33cf4867bc9122aaa2e80ca',
    8: '330fbdbf58a710829d65277b4f312cfbb38d5448b3df523e79350b879213d924',
    10: '2f14760b6fbbf57549541583283badb9a19a4222b90f0a146d5aa17f01dc9040',
}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_frames(path, game):
    with Path(path).open() as f:
        rows = list(csv.DictReader(f, delimiter='\t'))
    for r in rows:
        for k in r:
            r[k] = float(r[k]) if k in ['x', 'y'] else int(r[k])
        if game == 10:
            r['x'], r['y'] = r.pop('x100') / 100, 224 - r.pop('y100') / 100
            r['flags'] = r.pop('spell_flags')
    # 旧观察器：GM 先换关，ReplayManager 随后才复位计数器。
    # 只剔除新关开头且随后确实复位的旧计数器行；中间缺帧必须报错。
    clean, transitions = [], []
    for i, r in enumerate(rows):
        if i + 1 < len(rows) and r['stage'] != (clean[-1]['stage'] if clean else r['stage']):
            following = rows[i + 1]
            if r['stage'] == following['stage'] and r['counter'] > 1 and following['counter'] <= 1:
                transitions.append(r)
                continue
        clean.append(r)
    return clean, transitions


def names_from_snapshots(folder, game):
    if game in [6, 7]:
        return {}  # 原版 replay 不更新 CATK 名称；从经二进制核对的 ECL 表取名。
    path = folder / 'native-snapshots.tsv'
    result = {}
    if path.exists():
        for r in csv.DictReader(path.read_text(encoding='cp932', errors='replace').splitlines(), delimiter='\t'):
            result[int(r['spell'])] = r['name_cp932']
    return result


def segments(rows, name_table):
    groups = []
    for r in rows:
        if not r['flags'] & 1:
            continue
        if (not groups or groups[-1][-1]['stage'] != r['stage'] or groups[-1][-1]['spell'] != r['spell']
                or groups[-1][-1]['counter'] + 1 != r['counter']):
            groups.append([])
        groups[-1].append(r)
    out = []
    for group in groups:
        first, last = group[0], group[-1]
        moves = [math.hypot(b['x'] - a['x'], b['y'] - a['y']) for a, b in zip(group, group[1:])]
        stopped = [d < 1e-5 for d in moves]
        stops, run = [], 0
        for still in stopped + [False]:
            if still:
                run += 1
            elif run:
                stops.append(run)
                run = 0
        out.append(dict(stage=first['stage'], spell=first['spell'], name=name_table.get(first['spell'], ''),
                        start=first['counter'], end=last['counter'], frames=len(group), seconds=len(group) / 60,
                        x_range=[min(r['x'] for r in group), max(r['x'] for r in group)],
                        y_range=[min(r['y'] for r in group), max(r['y'] for r in group)],
                        travel=sum(moves), moving_fraction=sum(d > 1e-5 for d in moves) / max(1, len(moves)),
                        longest_stop_frames=max(stops, default=0),
                        states=dict(Counter(r['state'] for r in group)),
                        # 精确逐帧数据，含输入、免疫/结界状态，供人工核验与运动模型拟合。
                        points=[[r['counter'], r['x'], r['y'], r['input'], r['state'], r['flags']] for r in group]))
    return out


def audit(replay_path, folder, names=None):
    original = replay_file.read(replay_path)
    game = original['game']
    assert original['difficulty'] == 3, '此专项仅核对 Lunatic 原版录像'
    exe = folder / f'th{game:02}.exe'
    assert digest(exe) == EXE_SHA256[game], '原版程序版本/哈希不匹配，拒绝解释地址'
    copy = folder / f'replay/th{game}_01.rpy' if game != 10 else folder / 'replay/th10_01.rpy'
    assert digest(copy) == original['sha256'], '运行目录的录像不是指定文件'
    complete = json.loads((folder / 'native-complete.json').read_text())
    assert complete['termination'] == 'returned_to_replay_menu', '只有探针或截断数据，尚未完整播完'
    rows, excluded = load_frames(folder / 'native-replay.tsv', game)
    stage_meta = {s['index']: s for s in original['stages']}
    observed = list(dict.fromkeys(r['stage'] for r in rows))
    assert observed == list(stage_meta), (observed, list(stage_meta))
    stage_audits = []
    for stage in observed:
        group = [r for r in rows if r['stage'] == stage]
        counters = [r['counter'] for r in group]
        assert counters == list(range(counters[0], counters[-1] + 1)), (stage, '原版位置采样缺帧/重复')
        assert counters[0] in [0, 1], (stage, '缺少关卡开头')
        s = stage_meta[stage]
        mismatches = []
        for r in group:
            index = r['counter'] - 1
            if index < 0:
                continue
            if s['encoding'] == 'rle':
                at = bisect_right(s['records'], (index, 65536)) - 1
                expected = s['records'][at][1]
            else:
                expected = s['inputs'][index]
            if r['input'] != expected:
                mismatches.append([r['counter'], r['input'], expected])
        assert not mismatches, (stage, '原版输入与文件不一致', mismatches[:5])
        stage_audits.append(dict(stage=stage, first=counters[0], last=counters[-1], observed_frames=len(group),
                                 input_mismatches=0, input_records=s.get('input_records_including_tail', s.get('frames', len(s.get('inputs', []))))))
    name_table = names_from_snapshots(folder, game)
    if names:
        table = json.loads(Path(names).read_text())
        assert table['game'] == game
        name_table.update({int(k): v['name'] for k, v in table['names'].items()})
    spells = segments(rows, name_table)
    assert all(s['name'] for s in spells), '存在未核实名称的符卡，不作猜测'
    states = Counter(r['state'] for r in rows)
    # TH06/07/08 的死亡枚举为 2；TH07=4 是森罗结界，不能当死亡。
    dead = sum(r['state'] in ([2, 4] if game == 10 else [2]) for r in rows)
    return dict(game=game, name=original['name'], difficulty=3, shot=original['shot'],
                replay_path=str(Path(replay_path).resolve()), replay_sha256=original['sha256'],
                executable_sha256=digest(exe), observer_sha256=digest(folder / 'observer.dll'),
                trace_sha256=digest(folder / 'native-replay.tsv'), trace_folder=str(folder.resolve()),
                completion=complete, observed_frames=len(rows), stage_audits=stage_audits,
                excluded_transition_rows=excluded, native_states=dict(states), dead_frames=dead,
                bomb_input_frames=sum(bool(r['input'] & 2) for r in rows), spell_count=len(spells), spells=spells)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('replay', type=Path)
    p.add_argument('run', type=Path)
    p.add_argument('--names', type=Path)
    p.add_argument('--out', required=True, type=Path)
    a = p.parse_args()
    result = audit(a.replay, a.run, a.names)
    a.out.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':')))
    print(json.dumps({k: v for k, v in result.items() if k != 'spells'}, ensure_ascii=False, indent=2))
