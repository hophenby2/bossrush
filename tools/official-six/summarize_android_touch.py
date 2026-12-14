#!/usr/bin/env python3
"""核对六作横竖屏实际拖动、原作坐标和同一正式APK内容。"""
import argparse
import json
from pathlib import Path
from android_native import digest, GPU_ERRORS, LMK_MARKER
from summarize_android import GAMES, signature


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('runs', nargs='+', type=Path)
    p.add_argument('--output', required=True, type=Path)
    a = p.parse_args()
    rows, covered, productions = [], set(), set()
    for folder in a.runs:
        result = json.loads((folder / 'result.json').read_text())
        host_log = Path(str(folder) + '.log').read_text(errors='replace')
        assert 'Traceback (most recent call last)' not in host_log
        assert any(line.startswith('安卓实际运行通过 ') for line in host_log.splitlines())
        frozen = json.loads((folder / 'frozen.json').read_text())
        request, report = result['request'], result['report']
        game = request['works'][0]['game']; key = (game, request['portrait'])
        assert game in GAMES and key not in covered
        covered.add(key)
        assert request['probe_touch'] and not request['fast'] and request['steps_per_draw'] == 1
        assert not request.get('machine', '').startswith('project:')
        assert not result['error'] and report['passed'] and report['finished'] and not report.get('error')
        assert request['run_id'] == report['run_id']
        assert report['window']['platform'] == 'Android' and report['window']['portrait'] == request['portrait']
        assert digest(Path(frozen['apk'])) == frozen['apk_sha256'] == result['apk_sha256']
        assert request['source_fingerprint'] == report['source_fingerprint'] == signature(frozen['hashes'])
        productions.add(signature(frozen['hashes']))
        gestures = json.loads((folder / 'touch-gestures.json').read_text())
        samples = json.loads((folder / 'touch.json').read_text())['samples']
        active = [r for gesture in gestures for r in gesture.get('active_samples', [])]
        assert len(gestures) == 2 and any(r.get('target_x') is not None for r in samples + active)
        deltas = [r['after']['x'] - r['before']['x'] for r in gestures]
        assert deltas[0] > 20 and deltas[1] < -20, (folder, deltas)
        for log in ('runtime.log', 'app-logcat.log'):
            text = (folder / log).read_text(errors='replace')
            assert not any(error in text for error in GPU_ERRORS + ('BOSSRUSH_ERROR:', 'BOSSRUSH_BOOT_ERROR:'))
        assert LMK_MARKER not in (folder / 'logcat.log').read_text(errors='replace')
        rows.append(dict(game=game, portrait=key[1], apk_sha256=frozen['apk_sha256'], serial=frozen['serial'],
                         gestures=gestures, source_x_deltas=deltas, sample_count=len(samples),
                         active_samples=active or [r for r in samples if r.get('target_x') is not None],
                         touch_sha256=digest(folder / 'touch.json'), window=report['window'],
                         result_sha256=digest(folder / 'result.json'), path=str(folder.resolve())))
    assert covered == {(game, portrait) for game in GAMES for portrait in (False, True)}
    assert len(productions) == 1
    result = dict(passed=True, scope='六作原作默认自机横竖屏实际ADB右拖及左拖；核对原作内部坐标。单关超时、保命诊断，不代表全量流程或性能。',
                  platform='Android ARM64 emulator / GLES', source_fingerprint=next(iter(productions)), runs=rows)
    a.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print('六作横竖屏实际拖动通过', len(rows))


if __name__ == '__main__':
    main()
