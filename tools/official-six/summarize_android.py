#!/usr/bin/env python3
"""核对冻结 APK 和安卓实跑证据，缺少任一六作流程即不签发完整验收。"""
import argparse
import hashlib
import json
from pathlib import Path
from android_native import ROOT, GPU_ERRORS, digest, image_error, production_zip, LMK_MARKER

GAMES = (2, 4, 5, 11, 12, 16)
COUNTS = {2: 86, 4: 63, 5: 65, 11: 94, 12: 78, 16: 78}
MACHINES = {2: 'pl0', 4: 'pl0-0', 5: 'pl0', 11: 'pl00a', 12: 'pl00a', 16: 'pl0-season0'}


def read(path):
    return json.loads(path.read_text())


def signature(records):
    return hashlib.sha256(json.dumps(records, sort_keys=True).encode()).hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('runs', type=Path, nargs='+')
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args()
    import sys
    sys.path.insert(0, str(ROOT / 'android'))
    from asset_policy import DIAGNOSTIC_SCRIPTS
    practice, sequence, war, rows = {}, {}, {}, []
    productions, apks, devices = set(), set(), {}
    for folder in a.runs:
        frozen, receipt = read(folder / 'frozen.json'), read(folder / 'result.json')
        request, report = receipt['request'], receipt['report']
        assert not request.get('profile'), '采样运行不能计入完整矩阵'
        assert not request.get('render_probe') and not any(v for k, v in request.items() if k.startswith('probe_')), '渲染定位运行不能计入完整矩阵'
        assert not receipt['error'] and report.get('passed') and report.get('finished')
        assert not report.get('errors') and not report.get('error')
        assert request['run_id'] == report['run_id']
        assert request['source_fingerprint'] == report['source_fingerprint'] == frozen['source_fingerprint'] == signature(frozen['hashes'])
        assert digest(Path(frozen['apk'])) == frozen['apk_sha256'] == receipt['apk_sha256']
        window = report['window']
        assert not request['portrait'] and window['portrait'] == request['portrait']
        assert window['platform'] == 'Android' and window['ffi_os'] == 'Linux' and window['ffi_arch'] == 'arm64'
        assert 'OpenGL ES' in window['renderer'] and 'GL error=0' in window['renderer']
        assert int(frozen['device']['ro.build.version.sdk']) >= 26
        production = {k: v for k, v in frozen['hashes'].items()
                      if not (k.startswith('android/lua/') and Path(k).name in DIAGNOSTIC_SCRIPTS)}
        productions.add(signature(production)); apks.add(frozen['apk_sha256'])
        devices[frozen['serial']] = dict(avd=frozen['avd'], device=frozen['device'], renderer=window['renderer'])
        for name in ('runtime.log', 'app-logcat.log'):
            log = (folder / name).read_text(errors='replace')
            assert not any(error in log for error in GPU_ERRORS + ('BOSSRUSH_ERROR:', 'BOSSRUSH_BOOT_ERROR:')), (folder, name)
        host_log = Path(str(folder) + '.log').read_text(errors='replace')
        assert 'Traceback (most recent call last)' not in host_log and any(
            line.startswith('安卓实际运行通过 ') for line in host_log.splitlines()), ('宿主未完成校验', folder)
        assert LMK_MARKER not in (folder/'logcat.log').read_text(errors='replace'), folder
        views=read(folder/'capture-views.json');captures=[]
        for path in sorted((folder/'snapshot').glob('*.png')):
            view=views['snapshot/'+path.name]
            assert view['capture_method']=='adb-screencap' and view['held_frames']>=3
            assert not image_error(path.read_bytes(),view),(folder,path)
            captures.append(dict(name=path.name,sha256=digest(path),view=view))
        assert captures,'没有完整安卓系统画面'
        assert {'snapshot/' + c['name'] for c in captures} == set(views), ('截图与画面记录不完整', folder)
        kind = request['kind']
        if kind == 'practice':
            game = request['works'][0]['game']; project = request.get('machine') == 'project:reimu_player'
            key = (game, project)
            assert key not in practice and game in GAMES
            assert len(request['works']) == 1 and not request.get('case_id') and set(request['modes']) == {'timeout', 'defeat'}
            expected, records = report['expected'], report['records']
            assert len(expected) == len(records) == COUNTS[game] * 2
            assert len({x['id'] for x in records}) == COUNTS[game]
            assert {x['key'] for x in expected} == {x['key'] for x in records}
            assert all(x['passed'] and x['remaining'] == 0 and x['renders'] > 0 and x['initialized'] == x['ended'] > 0 for x in records)
            assert report['window']['jit_enabled'], '验收结束时 JIT 未启用'
            practice[key] = len(records)
        elif kind == 'sequence':
            game = int(request['key'][2:4]); project = request['machine'] == 'project:reimu_player'
            difficulty = request['key'].split('_')[1]; key = (game, project, difficulty)
            assert game in GAMES and key not in sequence and not request.get('chapter')
            assert project or request['machine'] == MACHINES[game]
            chapters = report['chapters']
            assert len(chapters) == (1 if difficulty == 'extra' else 5 if game == 2 else 6)
            assert all(c['ticks'] > 0 and c['draws'] > 0 for c in chapters)
            sequence[key] = len(chapters)
        else:
            game = request['game']; suite = bool(request.get('suite')); key = (game, suite)
            assert key not in war and game in GAMES + (0,)
            records = report['records']; assert len(records) == report['completed'] == 38
            assert all(r['passed'] and r['ticks'] > 0 and r['draws'] > 0 and r['damage_probe'] for r in records)
            if suite:
                assert len({t for r in records for t in r['tags']}) == 33
                assert all(report['native_stats'][k] > 0 for k in ('scaled', 'chaos', 'giants', 'tints'))
            if game == 0: assert {r['game'] for r in records} == set(GAMES)
            war[key] = len(records)
        rows.append(dict(path=str(folder.resolve()), result_sha256=digest(folder / 'result.json'),
                         host_log_sha256=digest(Path(str(folder) + '.log')),
                         monitor_reattached=any(line.startswith('接续原游戏进程 ') for line in host_log.splitlines()),
                         apk_sha256=frozen['apk_sha256'], serial=frozen['serial'], guest_memory=frozen['guest_memory'],
                         effective_steps_per_draw=8 if kind=='war'else request['steps_per_draw'],
                         captures=captures,memory=read(folder/'memory.json'),receipt=receipt))
    assert len(productions) == 1, '矩阵中的正式游戏或原生库存在差异，必须重跑对应最终产物'
    registries = sorted({folder.resolve().parent / 'diagnostic-apks.json' for folder in a.runs})
    registry_rows = {}; zip_signatures = set()
    for path in registries:
        if not path.exists(): continue
        for row in read(path):
            if row['sha256'] in registry_rows: continue
            assert digest(Path(row['apk'])) == row['sha256']
            actual = signature(production_zip(Path(row['apk'])))
            assert actual == row['production_zip_fingerprint']
            registry_rows[row['sha256']] = row; zip_signatures.add(actual)
    assert set(registry_rows) >= apks and len(zip_signatures) == 1, '未证明诊断APK的其余内容完全相同'
    observations = []
    for path in sorted({folder.resolve().parent / 'emulators.json' for folder in a.runs}):
        if path.exists():
            row = read(path)
            assert row['headless'] and all('-no-window' in p['command'] for p in row['processes'])
            observations.append(row)
    assert set(practice) == {(g, project) for g in GAMES for project in (False, True)}
    assert set(sequence) == {(g, project, d) for g in GAMES for project in (False, True) for d in ('lunatic', 'extra')}
    assert set(war) == {(g, suite) for g in GAMES for suite in (False, True)} | {(0, False)}
    assert len(rows) == 49
    result = dict(passed=True, platform='Android ARM64 emulator / GLES', games=list(GAMES),
                  scope='横屏六作全部练习条目的超时和击破流程，原作默认自机及项目灵梦各跑完整 Lunatic / Extra 顺序。每作随机战记和 33 词条专项各 38 战，另有六作混合 38 战。诊断使用固定输入与无敌，范围限于本次 ARM64 模拟器、所列机体和路线。',
                  practice_flows=sum(practice.values()), sequence_routes=len(sequence),
                  sequence_chapters=sum(sequence.values()), war_rounds=sum(war.values()),
                  war_routes=len(war), production_fingerprint=next(iter(productions)),
                  apk_sha256=sorted(apks), diagnostic_apks=list(registry_rows.values()),
                  production_zip_fingerprint=next(iter(zip_signatures)),
                  emulator_observations=observations, devices=devices, runs=rows)
    a.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print('安卓六作完整矩阵通过', result['practice_flows'], result['sequence_routes'], result['war_rounds'])


if __name__ == '__main__':
    main()
