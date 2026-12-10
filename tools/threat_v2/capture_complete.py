#!/usr/bin/env python3
"""完整生命周期采样与覆盖审计；不计分、不补默认半径、不将探针截断当完成。"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from threading import Event
import argparse
import gzip
import json
import os
import shutil
import subprocess
import time
from capture_audit import audit, full_run_gate, source_fingerprint, verify_app

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'macos/dist/Boss Rush HD.app/Contents/MacOS/BossRushHD'
LEVELS = [29, 30, 32, 33, 35, 36, 37, 38, 39, 40, 41, 100]


def compact(folder):
    for meta in folder.glob('*.capture.json'):
        key = meta.name.split('.')[0]
        for suffix in ['geometry.f32', 'frames.f32', 'objects.jsonl']:
            source = folder / f'{key}.{suffix}'
            if not source.exists():
                continue
            temporary = source.with_suffix(source.suffix + '.gz.tmp')
            with source.open('rb') as src, gzip.open(temporary, 'wb', compresslevel=1) as dst:
                shutil.copyfileobj(src, dst, 1024 * 1024)
            temporary.replace(source.with_suffix(source.suffix + '.gz'))
            source.unlink()


def require_selection(manifest, keys, probe):
    """专项目录不得冒充全目录；复用前核对实际计划与本次请求。"""
    actual = {r['key'] for r in manifest['cards']}
    if keys is None:
        catalogue = json.loads((ROOT / 'tools/threat_v2/all_cards_20261207.json').read_text())
        level = manifest['cards'][0]['level']
        expected = {r['key'] for r in catalogue['rows'] if r['key'] // 100000 == level}
    else:
        expected = set(keys)
    if actual != expected or (manifest.get('probe_frames') or None) != probe:
        raise RuntimeError('采样目录的条目选择或探针窗口不匹配，请使用新的隔离目录')


def require_completed(meta):
    if not meta.get('complete') or not meta.get('geometry_complete') or not meta.get('lifecycle_complete'):
        raise RuntimeError(f"{meta['spec']['key']}: 发现采样缺口，停止本批；原因 {meta.get('ended')}；未适配 {len(meta.get('issues', {}))} 项")


def capture(level, base, fingerprint, keys=None, probe=None, stop=None, seed=20260916, record_view=False, start_area=None):
    data = base / str(level)
    data.mkdir(parents=True, exist_ok=True)
    folder = data / 'bossrush/User'
    manifest = folder / 'capture-manifest.json'
    if manifest.exists():
        previous = json.loads(manifest.read_text())
        if previous.get('fingerprint') != fingerprint:
            raise RuntimeError(f'{level}: 目录中的旧采样源码不同，请使用新的隔离目录')
        require_selection(previous, keys, probe)
        if previous.get('seed_base')!=seed:
            raise RuntimeError(f'{level}: 隔离目录中的种子基数不同，请使用新的目录')
    env = dict(os.environ, BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_TEST='threat-capture',
               BOSSRUSH_MAC_HEADLESS=os.getenv('BOSSRUSH_MAC_HEADLESS','1'),
               BOSSRUSH_CAPTURE_LEVEL=str(level), BOSSRUSH_CAPTURE_SEED=str(seed),
               BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint)
    if start_area is not None:
        env.update(BOSSRUSH_REFUGE_AREA_X=str(start_area[0]), BOSSRUSH_REFUGE_AREA_Y=str(start_area[1]))
    if keys:
        env['BOSSRUSH_CAPTURE_KEYS'] = ','.join(map(str, keys))
    if record_view:
        assert keys and len(keys)==1, '同次记录弹场需要每进程一张卡'
        folder.mkdir(parents=True,exist_ok=True)
        env['BOSSRUSH_REFUGE_OBSERVATIONS']=str(folder/f'{keys[0]}.scene.f64.gz')
        env['BOSSRUSH_REFUGE_REGIONS']=str(folder/f'{keys[0]}.regions.bin.gz')
    if probe:
        env['BOSSRUSH_CAPTURE_PROBE_FRAMES'] = str(probe)
    if (folder / 'capture-complete.json').exists():
        compact(folder)
        rows = [json.loads(p.read_text()) for p in folder.glob('*.capture.json')]
        if not probe:
            for row in rows: require_completed(row)
        return rows
    number = len(list(data.glob('capture-*.log'))) + 1
    with (data / f'capture-{number}.log').open('w') as log:
        process = subprocess.Popen([str(APP)], cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT)
        last_token, last_progress = None, time.monotonic()
        checked = set()
        try:
            while process.poll() is None:
                if stop and stop.is_set():
                    raise RuntimeError(f'{level}: 其他作品发现采样缺口，本作品同步停止')
                compact(folder)
                for path in folder.glob('*.capture.json'):
                    if path not in checked:
                        try:
                            meta = json.loads(path.read_text())
                        except json.JSONDecodeError:
                            continue  # 原生写入尚未关闭；下一轮再读，不误报为几何缺漏。
                        if not probe: require_completed(meta)
                        checked.add(path)
                heartbeat = folder / 'capture-heartbeat.json'
                # 宿主心跳每300帧更新；重规划慢时仍在逐帧写记录，不能误报停滞。
                # 只看实际帧/观测文件增长，不用日志刷屏冒充游戏前进。
                progress=[]
                for key in keys or []:
                    for suffix in ['frames.f32','scene.f64.gz']:
                        path=folder/f'{key}.{suffix}'
                        progress.append((path.stat().st_size,path.stat().st_mtime_ns) if path.exists() else (0,0))
                token = (len(list(folder.glob('*.capture.json'))), heartbeat.stat().st_mtime_ns if heartbeat.exists() else 0,tuple(progress))
                if token != last_token:
                    last_token, last_progress = token, time.monotonic()
                    if heartbeat.exists():
                        try:
                            h = json.loads(heartbeat.read_text())
                            print('采样', level, h['key'], 'frame', h['frame'], 'records', h['records'], flush=True)
                        except (ValueError, KeyError):
                            pass
                if time.monotonic() - last_progress > 180:
                    raise RuntimeError(f'{level}: 三分钟未产生新帧，详见{log.name}')
                time.sleep(1)
        except BaseException:
            if stop: stop.set()
            raise
        finally:
            if process.poll() is None:
                process.terminate(); process.wait(timeout=20)
    compact(folder)
    rows = [json.loads(p.read_text()) for p in folder.glob('*.capture.json')]
    if not probe:
        for row in rows: require_completed(row)
    if not (folder / 'capture-complete.json').exists():
        raise RuntimeError(f'{level}: 采样进程提前退出，详见{log.name}')
    require_selection(json.loads(manifest.read_text()), keys, probe)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--levels', default=','.join(map(str, LEVELS)))
    parser.add_argument('--keys', help='仅作有明确采样键的专项复核')
    parser.add_argument('--probe-frames', type=int, help='诊断探针；输出明确标为未完成')
    parser.add_argument('--workers', type=int, default=3)
    args = parser.parse_args()
    fingerprint = source_fingerprint()
    if not args.keys:
        full_run_gate(fingerprint)
    verify_app()
    args.run_dir = args.run_dir.resolve(); args.run_dir.mkdir(parents=True, exist_ok=True)
    selected = [int(k) for k in args.keys.split(',')] if args.keys else None
    rows = []
    stop = Event()
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs = {}
        for level in map(int, args.levels.split(',')):
            keys = [k for k in selected if k // 100000 == level] if selected else None
            if selected and not keys:
                continue
            jobs[pool.submit(capture, level, args.run_dir, fingerprint, keys, args.probe_frames, stop)] = level
        for job in as_completed(jobs):
            try:
                rows += job.result()
            except BaseException:
                stop.set()
                for queued in jobs: queued.cancel()
                raise
            (args.run_dir / 'coverage.json').write_text(json.dumps({'schema': 4, 'fingerprint': fingerprint, 'rows': rows}, ensure_ascii=False, indent=2) + '\n')
            print('作品完成', jobs[job], '条目', len(rows), '完整', sum(bool(r['complete']) for r in rows), flush=True)
    incomplete = [r for r in rows if not r['complete']]
    audits = []
    for row in rows:
        folder = args.run_dir / str(row['spec']['level']) / 'bossrush/User'
        audits.append(audit(folder, row, fingerprint))
    (args.run_dir / 'integrity.json').write_text(json.dumps({'fingerprint': fingerprint, 'rows': audits}, ensure_ascii=False, indent=2) + '\n')
    invalid = [r for r in audits if not r['integrity_passed']]
    print('采样结束', len(rows), '生命周期不完整', len(incomplete), '文件验收失败', len(invalid), flush=True)
    if (incomplete or invalid) and not args.probe_frames:
        raise SystemExit(2)


if __name__ == '__main__':
    main()
