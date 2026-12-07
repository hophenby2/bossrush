#!/usr/bin/env python3
"""固定旧 V2 的原生全目录采样；各进程使用独立存档，已完成条目可以续跑。"""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import argparse
import gzip
import json
import os
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'macos/dist/Boss Rush HD.app/Contents/MacOS/BossRushHD'
LEVELS = [100, 29, 30, 32, 33, 35, 36, 37, 38, 39, 40, 41]


def compact(folder):
    """仅压缩已经关闭并写好元数据的轨迹，避免原始浮点记录占满磁盘。"""
    for meta in folder.glob('*.meta.tsv'):
        raw = meta.with_suffix('').with_suffix('.f32')
        if not raw.exists():
            continue
        target = raw.with_suffix('.f32.gz')
        temporary = target.with_suffix('.gz.tmp')
        with raw.open('rb') as src, gzip.open(temporary, 'wb', compresslevel=1) as dst:
            shutil.copyfileobj(src, dst, 1024 * 1024)
        temporary.replace(target)
        raw.unlink()


def capture(level, base, seed=20260916, cards=None):
    data = base / str(level)
    data.mkdir(parents=True, exist_ok=True)
    folder = data / 'bossrush/User'
    env = dict(os.environ, BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_TEST='threat-v2',
               BOSSRUSH_THREAT_LEVEL=str(level), BOSSRUSH_THREAT_SEED=str(seed))
    if cards is not None:
        env['BOSSRUSH_THREAT_CARDS']=','.join(map(str,cards))
    attempts = 0
    while not (folder / 'threat-complete.json').exists():
        attempts += 1
        if attempts > 200:
            raise RuntimeError(f'{level}: 原生采样连续重启过多')
        before = len(list(folder.glob('*.meta.tsv')))
        log_number=max([int(p.stem.split('-')[-1]) for p in data.glob('native-*.log')]+[0])+1
        with (data / f'native-{log_number}.log').open('w') as log:
            process = subprocess.Popen([str(APP)], cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT)
            last_count, last_progress = before, time.monotonic()
            try:
                while process.poll() is None:
                    compact(folder)
                    count = len(list(folder.glob('*.meta.tsv')))
                    if count != last_count:
                        print(f'采样 level={level}: {count}', flush=True)
                        last_count, last_progress = count, time.monotonic()
                    if time.monotonic() - last_progress > 600:
                        raise RuntimeError(f'{level}: 十分钟没有完成新条目，详见 {log.name}')
                    time.sleep(1)
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=20)
        compact(folder)
        after = len(list(folder.glob('*.meta.tsv')))
        if after == before and not (folder / 'threat-complete.json').exists():
            raise RuntimeError(f'{level}: 原生进程退出且没有进展，详见 {log.name}')
    return {'level': level, 'count': len(list(folder.glob('*.meta.tsv'))), 'attempts': attempts}


def main():
    raise SystemExit('旧采样入口已停用：30秒截断与永久无敌导致缺漏。请先完成 capture_complete.py 的47项专项验收。')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--levels', default=','.join(map(str, LEVELS)))
    parser.add_argument('--workers', type=int, default=3)
    args = parser.parse_args()
    args.run_dir = args.run_dir.resolve()
    args.run_dir.mkdir(parents=True, exist_ok=True)
    summary = []
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = [pool.submit(capture, int(level), args.run_dir) for level in args.levels.split(',')]
        for future in as_completed(futures):
            summary.append(future.result())
            (args.run_dir / 'capture.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
            print('作品完成', summary[-1], flush=True)


if __name__ == '__main__':
    main()
