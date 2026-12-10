#!/usr/bin/env python3
"""逐项核验六作冻结实跑，保留不同快照的真实身份，不拼接为同一版本。"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

from native import ROOT, WORKS, fingerprints
from native_assets import pixel_digest
from summarize_pc98_sequences import inspect as pc98_sequence
from summarize_th12_practice import bundled, read, run

COUNTS = {2: 86, 4: 63, 5: 65, 11: 94, 12: 78, 16: 78}


def file_hash(path):
    if path.suffix.lower() == '.png':
        return pixel_digest(path)
    return hashlib.sha256(path.read_text(encoding='utf-8-sig').encode()).hexdigest()


def inventory(source, game):
    module = 'practice' if game in (2, 4, 5) else 'catalog'
    code = (f'for _,c in ipairs(dofile("mod/GAME/original/{game}/{module}.lua").cases)'
            'do print(c.id)end')
    ids = [int(value) for value in subprocess.check_output(
        ['luajit', '-e', code], cwd=source, text=True).splitlines()]
    assert len(ids) == len(set(ids)) == COUNTS[game], (game, len(ids))
    return ids


def practice(path, games, project, current, partition=False):
    root = path.resolve()
    snapshot = read(root / 'snapshot.json')
    item = run(root / 'run')
    request, report, frozen = item['request'], item['result']['report'], item['fingerprints']
    assert snapshot['source_fingerprint'] == request['source_fingerprint']
    assert snapshot['code_sha256'] == frozen['code']
    assert snapshot['binary_sha256'] == frozen['binary']
    bundled(root / 'Boss Rush HD.app', frozen)
    for name, want in frozen['code'].items():
        assert file_hash(root / 'source' / name) == want, name
    assert not request.get('case_id') and set(request['modes']) == {'timeout', 'defeat'}
    assert request['works'] == [work for work in WORKS if work['game'] in games]
    if project:
        assert request.get('machine', '').startswith('project:')
    else:
        assert not request.get('machine')
        if partition:
            assert len(games) == 1 and request.get('diagnostic') and request.get('strict_manifest')
        else:
            assert not request.get('diagnostic')
    required = {(game, case, mode) for game in games
                for case in inventory(root / 'source', game) for mode in ('timeout', 'defeat')}
    actual = {(row['game'], row['id'], row['mode']) for row in report['records']}
    assert actual == required and len(actual) == len(report['records'])
    assert all(row.get('phase_completed') for row in report['records'])
    assert all(row.get('source_draws', 0) > 0 for row in report['records'] if row['game'] in (2, 4, 5))
    if 2 in games:
        rows = [row for row in report['records'] if row['game'] == 2]
        assert {row['id'] for row in rows if row.get('no_timeout')} == {470003, 470004, 470005, 470016}
        for row in rows:
            if row['id'] == 470086:
                captured = row['captured_source']
                assert captured['mid_row'] == 0x660 and captured['tile_rows'] >= 0x660
                assert captured['draws'] >= 3 and row['frames'] > 48
                assert captured['project'] == project
                assert not captured['player_hidden'] and not captured['player_dialog']
    shots = {entry['path'] for entry in item['screenshots']}
    missing = [row['key'] for row in report['records']
               if f'data/bossrush/snapshot/official-six-{row["game"]}-{row["id"]}-{row["mode"]}.png' not in shots]
    # 短攻击可能在截图的600宿主帧门前结束；仍要求实际绘制与原始阶段结束。
    return dict(snapshot_directory=str(root), snapshot=snapshot, run=item,
                result_sha256=hashlib.sha256((root / 'run/result.json').read_bytes()).hexdigest(),
                no_saved_screenshot=missing,
                different_from_current=[name for name, want in frozen['code'].items()
                                        if current.get(name) != want],
                added_in_current=sorted(set(current) - set(frozen['code'])))


def sequence(path):
    request = read(path / 'request.json')
    game = int(request['key'].split('_')[0][2:])
    assert game in COUNTS
    item = pc98_sequence(path) if game in (2, 4, 5) else run(path, True)
    report = item['result']['report']
    assert report.get('game', game) == game
    assert not request.get('chapter'), '汇总只接受完整顺序路线'
    expected = 1 if request['key'].endswith('_extra') else 5 if game == 2 else 6
    assert len(report['chapters']) == expected
    if game not in (2, 4, 5):
        assert all(chapter['captured'] for chapter in report['chapters'])
        assert all(phase.get('finished') for chapter in report['chapters']
                   for phase in chapter['phases'] if phase.get('attack'))
        bundled(path / 'Boss Rush HD.app', item['fingerprints'])
    return dict(game=game, **item)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--all', type=Path, help='未筛选的六作完整默认原作机体矩阵')
    parser.add_argument('--project', action='append', default=[], metavar='GAME=PATH')
    parser.add_argument('--original', action='append', default=[], metavar='GAME=PATH', help='严格来源清单检查的默认原作机体完整单作分区')
    parser.add_argument('--updated-original', action='append', default=[], metavar='GAME=PATH', help='局部修复后以当前应用的整作实跑替换旧原作分区，保留旧凭据')
    parser.add_argument('--updated-project', action='append', default=[], metavar='GAME=PATH', help='局部修复后以当前应用的整作实跑替换旧项目分区，保留旧凭据')
    parser.add_argument('--sequence', type=Path, action='append', default=[])
    parser.add_argument('--complete', action='store_true', help='要求928原作+928项目流程及六作项目普通顺序全部完成')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    current_signature, current = fingerprints(ROOT / 'macos/dist/Boss Rush HD.app')
    originals = practice(args.all, set(COUNTS), False, current) if args.all else None
    partitions = {}
    assert not(args.all and args.original), '选择完整进程或完整单作分区的一种'
    for argument in args.original:
        number, path = argument.split('=', 1)
        game = int(number)
        assert game in COUNTS and game not in partitions
        partitions[game] = practice(Path(path), {game}, False, current, True)
    if partitions:
        assert len({item['snapshot']['source_fingerprint'] for item in partitions.values()}) == 1
        assert len({item['snapshot']['binary_sha256'] for item in partitions.values()}) == 1
    baseline = {game: dict(snapshot_directory=item['snapshot_directory'],
                           source_fingerprint=item['snapshot']['source_fingerprint'],
                           binary_sha256=item['snapshot']['binary_sha256']) for game, item in partitions.items()}
    projects = {}
    for argument in args.project:
        number, path = argument.split('=', 1)
        game = int(number)
        assert game in COUNTS and game not in projects
        projects[game] = practice(Path(path), {game}, True, current)
    superseded = []
    for kind, arguments, collection, project in (
            ('original', args.updated_original, partitions, False),
            ('project', args.updated_project, projects, True)):
        seen = set()
        for argument in arguments:
            number, path = argument.split('=', 1)
            game = int(number)
            assert game in collection and game not in seen
            seen.add(game)
            replacement = practice(Path(path), {game}, project, current, not project)
            assert replacement['snapshot']['source_fingerprint'] == current_signature, '修复后的完整实跑必须对应当前应用'
            previous = collection[game]
            assert replacement['run']['request'].get('machine') == previous['run']['request'].get('machine')
            superseded.append(dict(kind=kind, game=game, replacement=replacement['snapshot_directory'], run=previous))
            collection[game] = replacement
    sequences = [sequence(path.resolve()) for path in args.sequence]
    if args.complete:
        assert (originals or set(partitions) == set(COUNTS)) and set(projects) == set(COUNTS)
        covered = {item['game'] for item in sequences
                   if item['request']['machine'].startswith('project:')
                   and item['request']['key'].endswith('_lunatic')}
        assert covered == set(COUNTS), covered
    assert originals or partitions or projects or sequences
    manifests = {}

    def retain_manifest(signature, hashes):
        assert signature not in manifests or manifests[signature] == hashes
        manifests[signature] = hashes

    for item in (([originals] if originals else []) + list(partitions.values()) + list(projects.values())
                 + [entry['run'] for entry in superseded]):
        signature = item['snapshot']['source_fingerprint']
        hashes = item['run']['fingerprints'].pop('code')
        assert item['snapshot'].pop('code_sha256') == hashes
        retain_manifest(signature, hashes)
        item['snapshot']['code_manifest'] = signature
        item['run']['fingerprints']['code_manifest'] = signature
    for item in sequences:
        signature = item['request']['source_fingerprint']
        retain_manifest(signature, item['fingerprints'].pop('code'))
        item['fingerprints']['code_manifest'] = signature
    receipt = dict(passed=True, complete=args.complete,
                   scope=('仅覆盖列出的实跑请求，complete=true才表示六作完整矩阵齐备。'
                          'macOS arm64实际无头窗口与Metal。六作Lunatic/Extra目录中的道中、非符和符卡；'
                          '固定输入与诊断无敌，每项覆盖不射击/超时与实际自机射击结束两条流程；'
                          '有HP门者实际命中击破，原脚本轮转/生存段按自身边界结束。'
                          '不强改攻击过程中的HP或脚本时间，原作无超时攻击观察6000 Source帧再击破。'
                          '项目机体仅覆盖各请求列出的机体。顺序仅覆盖列出的完整路线。'
                          '每次实跑分别绑定冻结源码/资源/程序，different_from_current明确保留版本差异。'
                          '局部修复后通过updated参数替换整作完整实跑，旧轮单独放入superseded，不重复计入有效覆盖。'
                          '实际绘制、原始阶段结束及返回标题清场必检；部分短攻击早于截图门结束，'
                          'no_saved_screenshot单独列出。无头高速模式不合成实时PCM，声音另有独立凭据。'
                          '不外推到其他平台、难度、原作全部机体或物理PC-98声音。'),
                   source_manifests=manifests, baseline_original_partitions=baseline, superseded=superseded,
                   original=originals, original_partitions=partitions, project=projects, sequences=sequences)
    flows = (len(originals['run']['result']['report']['records']) if originals else 0)
    flows += sum(len(item['run']['result']['report']['records']) for item in partitions.values())
    flows += sum(len(item['run']['result']['report']['records']) for item in projects.values())
    if args.complete: assert flows == 1856
    receipt['effective_flows'] = flows
    receipt['superseded_flows'] = sum(len(item['run']['run']['result']['report']['records']) for item in superseded)
    args.output.write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')
    print('已核验归档', flows, '条练习流程，', len(sequences), '条完整顺序路线；完整标记', args.complete)


if __name__ == '__main__':
    main()
