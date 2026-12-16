"""macOS 原生全库双组闭环。每批使用独立数据目录，按已验证的整局恢复。"""
import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

from run_windows_difficulty import selected
from score_windows_catalogue import read_run


def launch(exe, home, level, seed, fingerprint, library=None, keys=(), mode='run'):
    home.mkdir(parents=True, exist_ok=True)
    env = {k: v for k, v in os.environ.items() if not k.startswith('BOSSRUSH_')}
    env.update(BOSSRUSH_MAC_HEADLESS='1', BOSSRUSH_MAC_DATA=str(home), BOSSRUSH_MAC_TEST='threat-capture',
               BOSSRUSH_CAPTURE_LEVEL=str(level), BOSSRUSH_CAPTURE_SEED=str(seed),
               BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint, BOSSRUSH_CAPTURE_SHOOT=str(int(mode == 'shoot')))
    if library:
        env.update(BOSSRUSH_REFUGE_LIBRARY=str(library), BOSSRUSH_REFUGE_MARGIN='1',
                   BOSSRUSH_CAPTURE_KEYS=','.join(map(str, keys)))
    else:
        env.update(BOSSRUSH_CAPTURE_CATALOGUE_ONLY='1')
    path = home / 'app.log'
    timeout = max(240, 180*len(keys))
    with path.open('wb') as log, path.open('rb') as reader:
        with subprocess.Popen([str(exe)], cwd=home, env=env, stdout=log, stderr=subprocess.STDOUT) as process:
            # 宿主报错后可能仍留在事件循环。只停止本批子进程，已结卡记录仍逐项核验。
            deadline = time.monotonic()+timeout
            tail = b''
            while True:
                try:
                    return process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    tail += reader.read()
                    if b'BOSSRUSH_ERROR:' in tail or time.monotonic() >= deadline:
                        process.kill()
                        return process.wait()
                    tail = tail[-32:]


def verified_series(folder, key, mode, seed, fingerprint):
    data, audit = read_run(folder, key, mode, seed)
    if audit['fingerprint'] != fingerprint:
        raise ValueError(f'{key} 采样指纹不符')
    native = audit.get('native_collision_ticks', [])
    hits = (folder / f'{key}.hits.tsv').read_text().splitlines()[1:]
    if native != [int(x.split()[0]) for x in hits] or native != data[:, 13].nonzero()[0].tolist():
        raise ValueError(f'{key} 原生接触帧与几何或评分不一致')
    if len((folder / f'{key}.commands.tsv').read_text().splitlines()) != len(data)+1:
        raise ValueError(f'{key} 逐帧输入不完整')
    geometry = (folder / f'{key}.hit_geometry.tsv').read_text().splitlines()
    if [int(float(line.split()[0])) for line in geometry] != native:
        raise ValueError(f'{key} 接触形状的时间戳不符')
    return data, len(native)


def verify(folder, key, mode, seed, fingerprint):
    data, hits = verified_series(folder, key, mode, seed, fingerprint)
    return len(data), hits


def archive(user, output, key, mode, seed, fingerprint):
    n, hits = verify(user, key, mode, seed, fingerprint)
    # capture.json 最后写入。恢复时只接收通过同样核验的完整一局。
    for path in sorted(user.glob(f'{key}.*'), key=lambda p: p.name.endswith('.capture.json')):
        os.replace(path, output / path.name)
    return n, hits


def recover(base, seed, fingerprint):
    # 外部中断可能发生在一批的中间。只回收已结束的卡，剩余入口正常补测。
    for mode in ('run', 'shoot'):
        output = base / f'{mode}-{seed}'
        output.mkdir(exist_ok=True)
        for path in (base / 'batches').glob(f'{mode}-*/bossrush/User/*.capture.json'):
            if (output / path.name).exists():
                continue
            try:
                key = int(path.name.split('.')[0])
                archive(path.parent, output, key, mode, seed, fingerprint)
            except (ValueError, FileNotFoundError, KeyError, IndexError):
                continue
            print('恢复已完成入口', mode, key, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--app', required=True, type=Path)
    parser.add_argument('--library', required=True, type=Path)
    parser.add_argument('--seed', type=int, default=20260916)
    parser.add_argument('--batch', type=int, default=12)
    parser.add_argument('--jobs', type=int, default=4)
    parser.add_argument('--timings', type=Path, help='上一轮 batches.jsonl，仅用于优先调度耗时长的批次')
    parser.add_argument('--levels', nargs='+', type=int, help='只补测指定作品，默认跑完整目录')
    args = parser.parse_args()
    base = args.folder.resolve()
    exe = args.app.resolve() / 'Contents/MacOS/BossRushHD'
    library = args.library.resolve()
    if base.is_relative_to(Path(__file__).resolve().parents[2]) or min(args.batch, args.jobs) < 1:
        parser.error('请指定仓库外的独立目录和正数批次、并发数')
    # 使用同一份构建产物。资源签名覆盖实际运行包内的脚本与资源。
    fingerprint = hashlib.sha256(exe.read_bytes() + library.read_bytes() + str(args.seed).encode()
                                 + (args.app / 'Contents/_CodeSignature/CodeResources').read_bytes()).hexdigest()
    spec = dict(fingerprint=fingerprint, seed=args.seed, batch=args.batch)
    if args.levels:
        spec['levels'] = sorted(set(args.levels))
    manifest = base / 'run.json'
    if base.exists() and (not manifest.is_file() or json.loads(manifest.read_text()) != spec):
        raise ValueError('请输入新目录或使用同一版本、种子与分批规则恢复')
    base.mkdir(parents=True, exist_ok=True)
    manifest.write_text(json.dumps(spec))
    catalog = base / 'catalogue.json'
    if not catalog.exists():
        home = base / 'list'
        if launch(exe, home, 0, args.seed, fingerprint):
            raise RuntimeError(home / 'app.log')
        shutil.copyfile(home / 'bossrush/User/capture-manifest.json', catalog)
    cards = selected(json.loads(catalog.read_text())['cards'])
    if args.levels:
        cards = [c for c in cards if c['level'] in args.levels]
        if {c['level'] for c in cards} != set(args.levels):
            raise ValueError('作品不在实际练习目录中')
    if not cards or len(cards) != len({c['key'] for c in cards}):
        raise ValueError('空目录或重复练习键')
    recover(base, args.seed, fingerprint)
    batches = []
    for level in sorted(set(c['level'] for c in cards)):
        keys = sorted(c['key'] for c in cards if c['level'] == level)
        for i in range(0, len(keys), args.batch):
            chunk = keys[i:i+args.batch]
            for mode in ('run', 'shoot'):
                batches.append((mode, level, chunk))
    # 先启动长批次，两个模式使用一致的分批和启动顺序。
    durations = {c['key']: c.get('declared_duration') or 0 for c in cards}
    # 只调度整批，不改变批内顺序、初始条件或任何求解输入。
    times = {}
    if args.timings:
        with args.timings.open(encoding='utf-8') as log:
            for line in log:
                item = json.loads(line)
                if item['status'] == 0 and not item['bad']:
                    key = tuple(item['keys'])
                    times[key] = max(times.get(key, 0), item['seconds'])
    batches.sort(key=lambda b: (-times.get(tuple(b[2]), 0), -sum(durations[k] for k in b[2])))
    todo = []
    for mode, level, keys in batches:
        out = base / f'{mode}-{args.seed}'
        missing = []
        for k in keys:
            if (out / f'{k}.capture.json').exists():
                verify(out, k, mode, args.seed, fingerprint)
            else:
                missing.append(k)
        if missing:
            todo.append((mode, level, missing))
    print('启动', len(cards), '张', len(todo), '批', fingerprint, flush=True)

    def worker(item):
        mode, level, keys = item
        start = time.monotonic()
        home = base / 'batches' / (mode+'-'+str(keys[0])+'-'+str(time.time_ns()))
        status = launch(exe, home, level, args.seed, fingerprint, library, keys, mode)
        user = home / 'bossrush/User'
        out = base / f'{mode}-{args.seed}'
        good, bad = [], []
        for k in keys:
            try:
                n, hits = archive(user, out, k, mode, args.seed, fingerprint)
                good.append((k, n, hits))
            except (ValueError, OSError, KeyError, IndexError) as exc:
                bad.append((k, str(exc)))
        return (mode, level, keys, status, good, bad, round(time.monotonic()-start, 3), home.name)

    began = time.monotonic()
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool, (base / 'batches.jsonl').open('a') as log:
        for attempt in range(2):
            pending = [pool.submit(worker, x) for x in todo]
            todo = []
            for f in concurrent.futures.as_completed(pending):
                mode, level, keys, status, good, bad, elapsed, folder = f.result()
                print(json.dumps(dict(mode=mode, level=level, keys=keys, jobs=args.jobs, status=status, good=good, bad=bad,
                                      seconds=elapsed, folder=folder), ensure_ascii=False), file=log, flush=True)
                print(round(time.monotonic()-began), mode, keys[0], '通过', len(good), '失败', len(bad),
                      '接触', sum(x[2] for x in good), '耗时', elapsed, flush=True)
                todo.extend((mode, level, [k]) for k, _ in bad)
    if todo:
        raise RuntimeError(f'仍有 {len(todo)} 局未通过，见 {log.name}')
    print('完成', len(cards)*2, '局', round(time.monotonic()-began, 2), flush=True)


if __name__ == '__main__':
    main()
