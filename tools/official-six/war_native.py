#!/usr/bin/env python3
"""冻结应用，从战记正式入口完整运行指定作品的38战首轮与清场。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import uuid

from native import ROOT, fingerprints, render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled, images


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=int, choices=(0, 2, 4, 5, 11, 12, 16, 100), required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--app', type=Path, default=ROOT / 'macos/dist/Boss Rush HD.app')
    parser.add_argument('--suite', action='store_true', help='专项：33词条逐项及5组联合效果；不改变正式38战路线')
    parser.add_argument('--tags', help='专项固定词条，以逗号分隔；省略时使用正式抽取')
    parser.add_argument('--seed', type=int, default=20261211)
    parser.add_argument('--timeout', type=float, default=7200)
    args = parser.parse_args()
    out = args.out.resolve()
    assert not out.exists(), '使用新目录，避免沿用旧结果'
    signature, hashes = fingerprints(args.app)
    out.mkdir(parents=True)
    app, data = out / 'Boss Rush HD.app', out / 'data'
    shutil.copytree(args.app, app, copy_function=clone, symlinks=True)
    data.mkdir()
    binary = app / 'Contents/MacOS/BossRushHD'
    frozen = dict(code=hashes, binary=hashlib.sha256(binary.read_bytes()).hexdigest())
    if args.game==100:
        frozen['ssg_core']=hashlib.sha256((app/'Contents/Frameworks/libbossrush_ssg.dylib').read_bytes()).hexdigest()
    request = dict(run_id=uuid.uuid4().hex, source_fingerprint=signature, game=args.game, seed=args.seed)
    if args.suite:
        request['suite'] = 'all-affixes'
    if args.tags:
        request['tags'] = args.tags.split(',')
    config = out / 'request.json'
    config.write_text(json.dumps(request, ensure_ascii=False, indent=2) + '\n')
    (out / 'fingerprints.json').write_text(json.dumps(frozen, indent=2) + '\n')
    env = dict(os.environ, BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_HEADLESS='1',
               BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360', BOSSRUSH_MAC_TEST='official-six-war',
               BOSSRUSH_MAC_CASE_CONFIG=str(config))
    start, last, error = time.monotonic(), None, None
    result_path = data / 'bossrush/User/official-six-war.json'
    with (out / 'stdout.log').open('w') as log:
        process = subprocess.Popen([str(binary), '-ApplePersistenceIgnoreState', 'YES'],
                                   cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT)
        while process.poll() is None and time.monotonic() - start < args.timeout:
            if result_path.exists():
                try:
                    report = json.loads(result_path.read_text())
                    state = (len(report['records']), (report.get('current') or {}).get('key'))
                    if state != last:
                        print(f'TH{args.game:02}战记完成{state[0]}/38，当前{state[1]}', flush=True)
                        last = state
                except (ValueError, OSError):
                    pass
            time.sleep(.25)
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
            error = '战记流程超过墙钟时间上限'
    failures = render_errors(out / 'stdout.log')
    if failures:
        error = error or '\n'.join(failures)
    report = json.loads(result_path.read_text()) if result_path.exists() else {}
    result = dict(exit_code=process.returncode, wall_seconds=time.monotonic() - start, error=error, report=report)
    (out / 'result.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    assert not error, error
    assert process.returncode == 0 and report.get('passed') and report.get('finished'), report.get('error')
    assert report['run_id'] == request['run_id'] and report['source_fingerprint'] == signature
    assert report['window'] == dict(visible=False, focused=False, activation_policy=2)
    assert len(report['records']) == report['completed'] == len(report['route']) == 38
    assert [r['index'] for r in report['records']] == list(range(1, 39))
    assert all(r['passed'] and r['affixes_active'] and r.get('damage_probe') and r['ticks'] > 0 and r['draws'] > 0 for r in report['records'])
    assert [r['key'] for r in report['records']] == [r['key'] for r in report['route']]
    if args.game == 0:
        assert {row['game'] for row in report['records']} == {2, 4, 5, 11, 12, 16}
    else:
        assert report['native_stats']['moves'] > 0
    if args.suite:
        assert all(report['native_stats'][key] > 0 for key in ('scaled', 'chaos', 'giants', 'tints'))
        assert len({tag for row in report['records'] for tag in row['tags']}) == 33
    bundled(app, frozen)
    if args.game==100:
        assert hashlib.sha256((app/'Contents/Frameworks/libbossrush_ssg.dylib').read_bytes()).hexdigest()==frozen['ssg_core']
    receipt = dict(scope='macOS原生Metal实际无头；正式战记affixed入口、固定项目灵梦、所选作品的完整38战首轮（game=0为六作混合）。固定输入和诊断无敌；科技禁用，词条按请求使用正式随机或专项固定值。只证明记录的路线与版本，不代表全部词条组合。',
                   request=request, result=result, binary_sha256=frozen['binary'],ssg_core_sha256=frozen.get('ssg_core'), screenshots=images(out), run=str(out))
    (out / 'verification.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')
    print(f'TH{args.game:02}正式战记38战、结果及退出清场通过', flush=True)


if __name__ == '__main__':
    main()
