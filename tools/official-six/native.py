#!/usr/bin/env python3
"""六作真实引擎无头验收；缺作品、漏条目、旧资源、崩溃均失败。"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
import shutil
from pathlib import Path
import subprocess
import sys
import time
import uuid
from diagnostic_png import compact

ROOT = Path(__file__).resolve().parents[2]
WORKS = [{'game': game, 'code': code, 'level': level} for game, code, level in (
    (2, 'TH47', 45), (4, 'TH48', 46), (5, 'TH49', 47),
    (11, 'TH44', 42), (12, 'TH45', 43), (16, 'TH46', 44))]


def render_errors(path):
    return [line for line in path.read_text(errors='replace').splitlines()
            if any(message in line for message in('Can not get metal shader:','Can not create renderpipeline state:','BOSSRUSH_ERROR:'))]


def validate(report, config):
    if report.get('run_id') != config['run_id']:
        raise ValueError('结果不是本次运行产生的')
    if report.get('source_fingerprint') != config['source_fingerprint']:
        raise ValueError('结果源码指纹不同')
    window = report.get('window', {})
    if window.get('visible') is not False or window.get('focused') is not False or window.get('activation_policy') != 2:
        raise ValueError('未证明真实窗口处于无头模式')
    if report.get('missing') or report.get('errors'):
        raise ValueError('存在未移植作品或运行错误：' + json.dumps(
            {'missing': report.get('missing'), 'errors': report.get('errors')}, ensure_ascii=False))
    if report.get('passed') is not True or report.get('finished') is not True:
        raise ValueError('引擎未完成验收')
    expected, records = report.get('expected'), report.get('records')
    if not isinstance(expected, list) or not expected or not isinstance(records, list):
        raise ValueError('没有真实的预期条目或运行记录')
    required = [r['key'] for r in expected]
    actual = [r['key'] for r in records]
    if len(required) != len(set(required)) or len(actual) != len(set(actual)) or set(required) != set(actual):
        raise ValueError('预期与完成条目不一致，或有重复条目')
    for row in records:
        if (row.get('passed') is not True or row.get('frames', 0) <= 0 or row.get('renders', 0) <= 0
                or row.get('initialized', 0) <= 0 or row.get('initialized') != row.get('ended') or row.get('remaining') != 0):
            raise ValueError('条目没有完成初始化、绘制、结束与清场：' + row['key'])
        if row.get('no_timeout') and row['mode']=='timeout':
            if row.get('no_timeout_window',0)<6000 or row.get('boundary')!='observed_endless_then_defeat':
                raise ValueError('原作无超时攻击缺少观察窗口或真实击破：'+row['key'])
    by_key = {r['key']: r for r in expected}
    modes = {}
    for row in records:
        target = by_key[row['key']]
        if any(row.get(k) != target.get(k) for k in ('game', 'id', 'kind', 'mode')):
            raise ValueError('条目身份与预期不同：' + row['key'])
        modes.setdefault((row['game'], row['id']), set()).add(row['mode'])
    if any(m != set(config['modes']) for m in modes.values()):
        raise ValueError('有条目没有覆盖请求的全部流程')
    if report.get('diagnostic') != config.get('diagnostic', False):
        raise ValueError('诊断标记与本次请求不一致')
    if not config.get('diagnostic'):
        if {w['game'] for w in config['works']} != {11, 12, 16, 2, 4, 5}:
            raise ValueError('正式验收必须包含六作')
        if {r['game'] for r in records} != {11, 12, 16, 2, 4, 5}:
            raise ValueError('正式验收未完成六作')
        if set(config['modes']) != {'timeout', 'defeat'} or config.get('case_id'):
            raise ValueError('正式验收必须覆盖全部条目的超时与击破流程')


def fingerprints(app, source_root=None):
    root=Path(source_root).resolve()if source_root is not None else ROOT
    sys.path.insert(0, str(root / 'android'))
    from asset_policy import include_asset,DIAGNOSTIC_SCRIPTS
    bundled = app / 'Contents/Resources/game'
    paths = [p for folder in ('THlib', 'mod') for p in (root / folder).rglob('*.lua')
             if include_asset(p.relative_to(root))]
    paths += list((root / 'macos/lua').glob('*.lua'))
    paths += [p for p in (root / 'android/lua').rglob('*.lua')
              if p.name not in DIAGNOSTIC_SCRIPTS or (bundled/'android'/p.relative_to(root/'android/lua')).is_file()]
    paths += [root / p for p in ('core.lua', 'launch.lua')]
    hashes = {}
    for path in paths:
        rel = path.relative_to(root).as_posix()
        packed_rel = rel.replace('macos/lua/', 'macos/', 1) if rel.startswith('macos/lua/') else rel
        if rel.startswith('android/lua/'):packed_rel=rel.replace('android/lua/','android/',1)
        target = bundled / packed_rel
        source = path.read_text(encoding='utf-8-sig')
        if not target.is_file() or target.read_text(encoding='utf-8-sig') != source:
            raise ValueError('Mac资源不是当前源码，请使用构建管线更新：' + rel)
        hashes[rel] = hashlib.sha256(source.encode()).hexdigest()
    from native_assets import asset_hashes
    hashes.update(asset_hashes(root,app))
    signature = hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest()
    return signature, hashes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', type=Path, default=ROOT / 'macos/dist/Boss Rush HD.app')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--timeout', type=float, default=0, help='整批运行的墙钟秒数；0不限整批时长')
    parser.add_argument('--case-timeout', type=float, default=1200, help='单条目无响应或超长运行的墙钟秒数')
    parser.add_argument('--realtime', action='store_true', help='保留正常显示帧率；默认无头不受显示器刷新率限速')
    parser.add_argument('--seed', type=int, default=20261209)
    parser.add_argument('--max-case-frames', type=int, default=120000)
    parser.add_argument('--steps-per-draw', type=int, choices=range(1,17), default=8, help='每次实际绘制前执行的完整逻辑帧数')
    parser.add_argument('--probe-existing', action='store_true', help='仅诊断验收工具，以既有红魔乡条目运行；不能作为六作验收')
    parser.add_argument('--probe-game', type=int, choices=(11,12,16,2,4,5), help='诊断一部移植作品的正式练习入口，不能作为六作完整验收')
    parser.add_argument('--strict-manifest', action='store_true', help='单作分区也逐项核对原作完整来源清单；仍保留单作诊断标记')
    parser.add_argument('--probe-modes', default='timeout,defeat', help='既有条目诊断流程，以逗号分隔；正式验收固定两种流程')
    parser.add_argument('--case', dest='case_id', type=int, help='仅诊断指定既有卡号')
    parser.add_argument('--capture', action='store_true', help='保存实际Metal绘制的条目截图至隔离数据目录')
    parser.add_argument('--machine', help='诊断指定正式练习机体，如 original:pl00a 或 project:reimu_player')
    parser.add_argument('--exercise-bomb', action='store_true', help='诊断项目机体的真实按键放雷与原作消弹接入')
    parser.add_argument('--exercise-hit', action='store_true', help='让项目机体接触实际原作子弹，检查受击、残机与收卡状态')
    args = parser.parse_args()
    if args.probe_existing and args.probe_game:parser.error('一次诊断只能选择一个来源')
    diagnostic=args.probe_existing or args.probe_game is not None
    if args.case_id and not diagnostic:
        parser.error('--case 只可用于诊断；正式验收不允许筛选条目')
    if args.machine and not diagnostic:parser.error('--machine 只可用于单机体诊断；正式验收使用各作默认原作机体')
    if args.exercise_bomb and (args.probe_game != 12 or not args.machine or not args.machine.startswith('project:') or args.probe_modes != 'defeat'):
        parser.error('--exercise-bomb 需要 --probe-game 12、项目机体和 --probe-modes defeat')
    if args.exercise_hit and (args.probe_game != 12 or not args.machine or not args.machine.startswith('project:') or args.probe_modes != 'timeout'):
        parser.error('--exercise-hit 需要 --probe-game 12、项目机体和 --probe-modes timeout')
    probe_modes=args.probe_modes.split(',')
    if not probe_modes or len(set(probe_modes))!=len(probe_modes) or set(probe_modes)-{'timeout','defeat'}:
        parser.error('--probe-modes 必须是 timeout、defeat 或两者')
    if not diagnostic and args.probe_modes!='timeout,defeat':
        parser.error('正式验收不能缩减流程')
    output = args.out.resolve()
    if output.exists(): parser.error('使用新的输出目录，防止旧结果被当作本次通过')
    if output == ROOT or ROOT.is_relative_to(output) or output.is_relative_to(ROOT / 'User') or output.is_relative_to(ROOT / 'replay'):
        parser.error('输出目录不能覆盖源码、玩家存档或录像目录')
    space_root = output.parent
    while not space_root.exists(): space_root = space_root.parent
    if shutil.disk_usage(space_root).free < 384*1024*1024:
        parser.error('无头诊断可用磁盘不足384MiB，请先清理本任务可重建的诊断产物')
    signature, hashes = fingerprints(args.app)
    output.mkdir(parents=True)
    binary = args.app / 'Contents/MacOS/BossRushHD'
    config = {'run_id': uuid.uuid4().hex, 'source_fingerprint': signature,
              'works': [{'game': 6, 'code': 'TH32', 'level': 30}] if args.probe_existing else [w for w in WORKS if w['game']==args.probe_game] if args.probe_game else WORKS,
              'modes': probe_modes if diagnostic else ['timeout', 'defeat'],
              'seed': args.seed, 'max_case_frames': args.max_case_frames, 'diagnostic': diagnostic,
              'fast': not args.realtime,'steps_per_draw':1 if args.realtime else args.steps_per_draw,'capture':args.capture}
    if args.strict_manifest: config['strict_manifest'] = True
    if args.case_id: config['case_id'] = args.case_id
    if args.machine: config['machine'] = args.machine
    if args.exercise_bomb: config['exercise_bomb'] = True
    if args.exercise_hit: config['exercise_hit'] = True
    config_path = output / 'request.json'
    config_path.write_text(json.dumps(config, ensure_ascii=False, indent=2) + '\n')
    (output / 'fingerprints.json').write_text(json.dumps({'code': hashes, 'binary': hashlib.sha256(binary.read_bytes()).hexdigest()}, indent=2) + '\n')
    data = output / 'data'; data.mkdir()
    env = dict(os.environ, BOSSRUSH_MAC_HEADLESS='1', BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360', BOSSRUSH_MAC_TEST='official-six',
               BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_CASE_CONFIG=str(config_path))
    report_path = data / 'bossrush/User/official-six-result.json'
    started = time.monotonic()
    error = None
    with (output / 'stdout.log').open('w') as log:
        process = subprocess.Popen([str(binary), '-ApplePersistenceIgnoreState', 'YES'],
                                   cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT)
        deadline = started + args.timeout if args.timeout else float('inf')
        last = None
        case_started = started
        compacted = set()
        compression_log = output / 'screenshot-compression.jsonl'
        while process.poll() is None and time.monotonic() < deadline:
            if shutil.disk_usage(output).free < 192*1024*1024:
                error = '诊断可用磁盘低于192MiB，提前停止以保留结果与独立测试存档';break
            if report_path.exists():
                try:
                    progress = json.loads(report_path.read_text())
                except (ValueError, OSError):
                    progress = None
                if progress is not None:
                    state = (len(progress.get('records', [])), progress.get('planned'), (progress.get('current')or {}).get('key'))
                    if state != last:
                        print(f'完成 {state[0]}/{state[1]}，当前 {state[2]}', flush=True); last = state;case_started=time.monotonic()
                    for row in progress.get('records', []):
                        key = row['key']
                        if key in compacted: continue
                        screenshot = data / ('bossrush/snapshot/official-six-'
                            f'{row["game"]}-{row["id"]}-{row["mode"]}.png')
                        if screenshot.is_file():
                            try:
                                proof = compact(screenshot)
                                with compression_log.open('a') as evidence:
                                    evidence.write(json.dumps(proof) + '\n')
                            except (ValueError, OSError) as failure:
                                error = '诊断截图保存或校验失败：' + str(failure)
                                break
                        compacted.add(key)
                if error: break
            if time.monotonic()-case_started>args.case_timeout:
                error = '真实引擎单条目未在上限内完成';break
            time.sleep(.25)
        if process.poll() is None:
            process.terminate()
            try: process.wait(timeout=10)
            except subprocess.TimeoutExpired: process.kill(); process.wait()
            error = error or '真实引擎超过整批运行上限'
    failures = render_errors(output / 'stdout.log')
    if failures: error = error or '原生引擎或Metal着色器报错：' + '\n'.join(failures)
    report = json.loads(report_path.read_text()) if report_path.exists() else {}
    for row in report.get('records', []):
        if row['key'] in compacted: continue
        screenshot = data / f'bossrush/snapshot/official-six-{row["game"]}-{row["id"]}-{row["mode"]}.png'
        if screenshot.is_file():
            with compression_log.open('a') as evidence:
                evidence.write(json.dumps(compact(screenshot)) + '\n')
    (output / 'result.json').write_text(json.dumps({'exit_code': process.returncode,
        'wall_seconds': time.monotonic() - started, 'error': error, 'report': report}, ensure_ascii=False, indent=2) + '\n')
    if error: raise RuntimeError(error)
    if process.returncode != 0: raise RuntimeError(f'真实引擎异常退出：{process.returncode}')
    if not report: raise RuntimeError('引擎没有生成本次结果，请检查 stdout.log 和 data 内的引擎日志')
    validate(report, config)
    print(('仅指定范围的原生诊断通过，非六作整体验收' if diagnostic else '六作全部原生无头验收通过') + f'：{len(report["records"])} 个流程', flush=True)


if __name__ == '__main__': main()
