#!/usr/bin/env python3
"""汇总六作正式战记、33词条专项、六作混合及Metal像素证据。"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
GAMES = (2, 4, 5, 11, 12, 16)
DIAGNOSTIC = 'macos/lua/official_six_war_test.lua'


def read(path):
    return json.loads(path.read_text())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--random-prefix', type=Path, required=True)
    parser.add_argument('--suite-prefix', type=Path, required=True)
    parser.add_argument('--mixed', type=Path, required=True)
    parser.add_argument('--pixels', type=Path, required=True)
    parser.add_argument('--source-checks', type=Path, required=True)
    parser.add_argument('--output', type=Path, default=ROOT / 'tools/official-six/verification-six-war.json')
    args = parser.parse_args()
    runs, fingerprints, binaries, production, diagnostics = [], set(), set(), set(), set()
    unsigned = {}
    def frozen(row):
        saved = read(Path(row['run']) / 'fingerprints.json')
        assert saved['binary'] == row['binary_sha256']
        binary = Path(row['run']) / 'Boss Rush HD.app/Contents/MacOS/BossRushHD'
        assert hashlib.sha256(binary.read_bytes()).hexdigest() == saved['binary']
        if saved['binary'] not in unsigned:
            # 资源清单参与Mac临时签名；只在临时副本移除签名，冻结应用保持原样。
            with tempfile.TemporaryDirectory(prefix='six-war-unsigned-') as directory:
                copy = Path(directory) / 'BossRushHD'
                shutil.copy2(binary, copy)
                subprocess.run(['codesign', '--remove-signature', str(copy)], check=True, capture_output=True)
                unsigned[saved['binary']] = hashlib.sha256(copy.read_bytes()).hexdigest()
        signature = hashlib.sha256(json.dumps(saved['code'], sort_keys=True).encode()).hexdigest()
        assert signature == row['request']['source_fingerprint']
        # 只允许混合统计JSON输出修复带来的诊断脚本差异；正式游戏和资源必须一致。
        code = {key: value for key, value in saved['code'].items() if key != DIAGNOSTIC}
        production.add(hashlib.sha256(json.dumps(code, sort_keys=True).encode()).hexdigest())
        diagnostics.add(saved['code'][DIAGNOSTIC])
    for suite, prefix in ((False, args.random_prefix), (True, args.suite_prefix)):
        for game in GAMES:
            path = Path(f'{prefix}-{game}') / 'verification.json'
            row = read(path)
            request, report = row['request'], row['result']['report']
            assert request['game'] == game and bool(request.get('suite')) == suite and not request.get('tags')
            assert row['result']['exit_code'] == 0 and not row['result']['error']
            assert report['passed'] and report['finished'] and report['completed'] == len(report['records']) == 38
            assert all(r['passed'] and r['affixes_active'] and r['ticks'] > 0 and r['draws'] > 0 for r in report['records'])
            if suite:
                assert len({tag for r in report['records'] for tag in r['tags']}) == 33
                assert all(report['native_stats'][key] > 0 for key in ('scaled', 'chaos', 'giants', 'tints'))
            fingerprints.add(request['source_fingerprint'])
            binaries.add(row['binary_sha256'])
            frozen(row)
            runs.append(dict(kind='all_affixes' if suite else 'random', receipt=row,
                             receipt_sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    path = args.mixed / 'verification.json'
    mixed = read(path)
    report = mixed['result']['report']
    assert mixed['request']['game'] == 0 and not mixed['request'].get('suite')
    assert mixed['result']['exit_code'] == 0 and not mixed['result']['error']
    assert report['passed'] and report['finished'] and report['completed'] == len(report['records']) == 38
    assert {r['game'] for r in report['records']} == set(GAMES)
    fingerprints.add(mixed['request']['source_fingerprint'])
    binaries.add(mixed['binary_sha256'])
    frozen(mixed)
    runs.append(dict(kind='mixed_six', receipt=mixed, receipt_sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
    pixels = read(args.pixels / 'verification.json')
    assert pixels['passed'] and len(pixels['checks']) == 3
    assert all(c['maximum_error'] <= 2 and c['pixels'] == 4096 for c in pixels['checks'])
    assert pixels['request']['source_fingerprint'] in fingerprints
    binaries.add(pixels['binary_sha256'])
    assert pixels['binary_sha256'] in unsigned
    assert len(production) == len(set(unsigned.values())) == 1, '正式游戏代码/资源和去签名原生程序必须完全相同'
    checks = read(args.source_checks)
    assert checks and all(c['exit_code'] == 0 for c in checks)
    count = sum(len(row['receipt']['result']['report']['records']) for row in runs)
    assert count == 494
    result = dict(passed=True, games=list(GAMES), battles=count, routes=len(runs), terms_per_game=33,
                  source_fingerprint=mixed['request']['source_fingerprint'], source_fingerprints=sorted(fingerprints),
                  production_fingerprint=next(iter(production)), binary_sha256=mixed['binary_sha256'],
                  signed_binary_sha256=sorted(binaries), unsigned_binary_sha256=next(iter(unsigned.values())),
                  diagnostic_only_differences={DIAGNOSTIC: sorted(diagnostics)},
                  scope='macOS arm64/Metal实际无头；六作各正式随机38战及33词条/5组合专项38战，另有六作混合38战。固定项目灵梦、诊断无敌、真实原生攻击结束/结算/返回标题/清场；科技禁用。自结束且没有Boss受伤代理的脚本阶段不作HP探针。不是全部卡池、词条组合、续关/二周目、科技购买或其他平台验收。',
                  runs=runs, pixels=pixels, source_checks=checks)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print(f'六作战记：{len(runs)}条完整首轮路线/{count}战、33词条/作、Metal12288像素及{len(checks)}项回归通过')


if __name__ == '__main__':
    main()
