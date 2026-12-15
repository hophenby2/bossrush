#!/usr/bin/env python3
"""在隔离模拟器完成六作49批实跑；空闲设备领取剩余批次，可接续已有进程。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from android_native import ROOT, digest, image_error, GPU_ERRORS, production_zip, LMK_MARKER
from runtime_th12_batch import clone
from summarize_android import MACHINES


def validate(folder, accepted_apks):
    receipt = json.loads((folder / 'result.json').read_text())
    frozen = json.loads((folder / 'frozen.json').read_text())
    report = receipt['report']
    assert receipt['apk_sha256'] == frozen['apk_sha256'] and frozen['apk_sha256'] in accepted_apks
    assert not receipt['error'] and report.get('passed') and report.get('finished'), folder
    assert not report.get('error') and not report.get('errors'), folder
    assert report['run_id'] == receipt['request']['run_id']
    assert report['source_fingerprint'] == frozen['source_fingerprint']
    assert report['window']['portrait'] == receipt['request']['portrait']
    views = json.loads((folder / 'capture-views.json').read_text())
    pictures = list((folder / 'snapshot').glob('*.png'))
    assert pictures, ('没有完整画面', folder)
    for path in pictures:
        view = views['snapshot/' + path.name]
        assert view['capture_method'] == 'adb-screencap' and view['held_frames'] >= 3
        assert not image_error(path.read_bytes(), view), path
    for name in ('runtime.log', 'app-logcat.log'):
        log = (folder / name).read_text(errors='replace')
        assert not any(x in log for x in GPU_ERRORS + ('BOSSRUSH_ERROR:', 'BOSSRUSH_BOOT_ERROR:')), (folder, name)
    host_log = Path(str(folder) + '.log').read_text(errors='replace')
    assert 'Traceback (most recent call last)' not in host_log, folder
    assert any(line.startswith('安卓实际运行通过 ') for line in host_log.splitlines()), ('宿主未完成校验', folder)
    assert LMK_MARKER not in (folder / 'logcat.log').read_text(errors='replace'), folder


def running(out, serials):
    """只接续本输出目录的诊断进程；ps不引用带空格参数，按明确选项边界读取。"""
    rows = {}
    marker = 'tools/official-six/android_native.py '
    for line in subprocess.check_output(['ps', '-A', '-o', 'pid=,command='], text=True).splitlines():
        pid, _, command = line.strip().partition(' ')
        executable = command.split(' ', 1)[0]
        if not re.search(r'/(Python|python[0-9.]*)$', executable) or marker not in command: continue
        arguments = command.split(marker, 1)[1]
        def option(name):
            found = re.search(r'(?:^| )--' + name + r' (.*?)(?= --|$)', arguments)
            return found.group(1) if found else None
        if not option('out'): continue
        folder = Path(option('out')).resolve()
        if folder.parent != out: continue
        serial = option('serial')
        assert serial in serials and serial not in rows, ('同一设备存在多个批次', serial)
        rows[serial] = dict(pid=int(pid), name=folder.name)
    return rows


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apk', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--serials', nargs='+', required=True)
    p.add_argument('--timeout', type=int, default=14400)
    p.add_argument('--upgrade-diagnostics', action='store_true', help='仅允许诊断脚本、签名及已校验的派生续玩标识变化')
    p.add_argument('--prioritize', nargs='*', default=[], help='空闲设备优先领取指定批次；不打断已运行的游戏')
    a = p.parse_args(); out = a.out.resolve(); out.mkdir(parents=True, exist_ok=True)
    assert len(set(a.serials)) == len(a.serials)
    baseline = out / 'application.apk'
    if not baseline.exists(): clone(a.apk.resolve(), baseline)
    registry_path = out / 'diagnostic-apks.json'
    registry = json.loads(registry_path.read_text()) if registry_path.exists() else [dict(apk=str(baseline), sha256=digest(baseline))]
    production = production_zip(baseline)
    production_signature = hashlib.sha256(json.dumps(production, sort_keys=True).encode()).hexdigest()
    accepted_apks = {row['sha256'] for row in registry}; desired = digest(a.apk)
    if desired not in accepted_apks:
        assert a.upgrade_diagnostics, '更换APK须明确使用--upgrade-diagnostics，正式内容变化必须新开矩阵'
        apk = out / ('application-' + desired[:16] + '.apk')
        if apk.exists(): assert digest(apk) == desired
        else: clone(a.apk.resolve(), apk)
        assert production_zip(apk) == production, '正式APK内容变化，不能沿用旧批次'
        registry.append(dict(apk=str(apk), sha256=desired)); accepted_apks.add(desired)
    for row in registry:
        assert digest(Path(row['apk'])) == row['sha256']
        assert production_zip(Path(row['apk'])) == production, '诊断APK之间存在正式内容差异'
        row['production_zip_fingerprint'] = production_signature
    registry_path.write_text(json.dumps(registry, ensure_ascii=False, indent=2) + '\n')
    apk = Path(next(row['apk'] for row in registry if row['sha256'] == desired)); apk_sha = desired; jobs = []
    def add(name, options, priority):
        jobs.append(dict(name=name, options=options, priority=priority, state='pending', serial=None))
    for rank, game in enumerate((16, 12, 11, 2, 5, 4)):
        for project in (False, True):
            machine = 'project:reimu_player' if project else MACHINES[game]
            suffix = 'project' if project else 'original'
            options = ['--kind', 'practice', '--game', str(game), '--capture']
            if project: options += ['--machine', machine]
            add(f'practice-{game:02d}-{suffix}', options, (rank, 0))
            for difficulty in ('lunatic', 'extra'):
                add(f'sequence-{game:02d}-{difficulty}-{suffix}',
                    ['--kind', 'sequence', '--key', f'th{game:02d}_{difficulty}', '--machine', machine, '--capture'],
                    (rank, 1 if difficulty == 'lunatic' else 3))
        for suite in (False, True):
            options = ['--kind', 'war', '--game', str(game), '--capture'] + (['--suite'] if suite else [])
            add(f'war-{game:02d}-' + ('suite' if suite else 'random'), options, (rank, 2))
    add('war-00-mixed', ['--kind', 'war', '--game', '0', '--capture'], (6, 0))
    active = running(out, a.serials); by_name = {j['name']: j for j in jobs}
    assert len(set(a.prioritize)) == len(a.prioritize) and set(a.prioritize) <= set(by_name), '优先批次名称无效'
    for index, name in enumerate(a.prioritize): by_name[name]['priority'] = (-1, index)
    for serial, row in active.items():
        assert row['name'] in by_name
        by_name[row['name']].update(state='running', serial=serial)
    for job in jobs:
        target = out / job['name']
        if job['state'] == 'running': continue
        if (target / 'result.json').exists():
            validate(target, accepted_apks); job['state'] = 'passed'
            job['serial'] = json.loads((target / 'frozen.json').read_text())['serial']
        else: assert not target.exists(), ('残留未完成输出需单独检查', target)
    lock = threading.Lock()
    def save():
        temporary = out / 'matrix.json.tmp'
        temporary.write_text(json.dumps(dict(apk_sha256=apk_sha, accepted_apk_sha256=sorted(accepted_apks), production_zip_fingerprint=production_signature, jobs=jobs), ensure_ascii=False, indent=2) + '\n')
        temporary.replace(out / 'matrix.json')
    def update(job, state):
        with lock: job['state'] = state; save()
        print(job['name'], state, job['serial'], flush=True)
    save()
    def checked(job):
        try: validate(out / job['name'], accepted_apks)
        except Exception as error:
            print(job['name'], str(error), flush=True); update(job, 'failed'); return False
        update(job, 'passed'); return True
    def worker(serial):
        metadata = out / active[serial]['name'] / 'frozen.json' if serial in active else None
        installed = metadata is not None and metadata.exists() and json.loads(metadata.read_text())['apk_sha256'] == apk_sha
        if serial in active:
            row = active[serial]; job = by_name[row['name']]
            print(job['name'], '接续已有进程', row['pid'], serial, flush=True)
            started = time.monotonic()
            while running(out, a.serials).get(serial) == row:
                assert time.monotonic() - started < a.timeout, ('接续进程超限', job['name'])
                time.sleep(2)
            if not checked(job): return False
        while True:
            with lock:
                pending = sorted((j for j in jobs if j['state'] == 'pending'), key=lambda j: j['priority'])
                if not pending: return True
                job = pending[0]; job.update(serial=serial, state='running'); save()
            print(job['name'], 'running', serial, flush=True)
            target = out / job['name']
            command = [sys.executable, str(ROOT / 'tools/official-six/android_native.py'),
                '--apk', str(apk), '--out', str(target), '--serial', serial, '--timeout', str(a.timeout)] + job['options']
            if not installed: command.append('--install')
            with (out / (job['name'] + '.log')).open('wb') as log:
                result = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT,
                                        env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))
            if result.returncode:
                update(job, 'failed'); return False
            if not checked(job): return False
            installed = True
    with ThreadPoolExecutor(max_workers=len(a.serials)) as pool:
        results = list(pool.map(worker, a.serials))
    assert all(results), '存在失败批次；查看matrix.json及对应日志，不能签发通过'
    subprocess.run([sys.executable, str(ROOT / 'tools/official-six/summarize_android.py'),
                    '--output', str(out / 'verification-six-android.json')] +
                   [str(out / row['name']) for row in jobs], cwd=ROOT, check=True,
                   env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))


if __name__ == '__main__':
    main()
