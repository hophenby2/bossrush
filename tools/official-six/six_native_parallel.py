#!/usr/bin/env python3
"""并行运行六作完整默认原作机体分区；每作仍独立执行严格来源清单及两种结束流程。"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
from pathlib import Path
import subprocess
import sys

from native import ROOT, WORKS, fingerprints
from summarize_six_native import COUNTS


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--app', type=Path, default=ROOT / 'macos/dist/Boss Rush HD.app')
    parser.add_argument('--jobs', type=int, choices=range(1, 7), default=6)
    args = parser.parse_args()
    out, app = args.out.resolve(), args.app.resolve()
    assert not out.exists(), '使用新的输出目录'
    signature, hashes = fingerprints(app)
    binary = hashlib.sha256((app / 'Contents/MacOS/BossRushHD').read_bytes()).hexdigest()
    out.mkdir(parents=True)
    plan = dict(source_fingerprint=signature, binary_sha256=binary, code_sha256=hashes,
                producer_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                works=WORKS, cases=COUNTS, flows=sum(COUNTS.values()) * 2,
                scope='六个实际无头进程，独立数据、冻结同一版本源码/资源/应用；各作完整L/EX清单、超时和真实击破。单作报告保留diagnostic=true及strict_manifest=true，不改写为一次跨六作运行。最终由summarize_six_native.py核验全量覆盖和相同指纹。')
    (out / 'partition-plan.json').write_text(json.dumps(plan, ensure_ascii=False, indent=2) + '\n')

    def worker(game):
        path = out / f'th{game:02}'
        command = [sys.executable, str(ROOT / 'tools/official-six/practice_th12_batch.py'),
                   '--app', str(app), '--out', str(path), '--game', str(game),
                   '--strict-manifest', '--case-timeout', '1200']
        with (out / f'th{game:02}.log').open('w') as log:
            process = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        return game, process.returncode

    results = {}
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(worker, game) for game in COUNTS]
        for future in as_completed(futures):
            game, code = future.result()
            results[game] = code
            (out / 'partition-results.json').write_text(json.dumps(results, indent=2) + '\n')
            print(f'TH{game:02}分区退出{code}，已结束{len(results)}/6', flush=True)
    assert all(code == 0 for code in results.values()), results
    for game in COUNTS:
        snapshot = json.loads((out / f'th{game:02}/snapshot.json').read_text())
        assert snapshot['source_fingerprint'] == signature
        assert snapshot['binary_sha256'] == binary
    print('六作928条分区实际运行结束；仍须归档器逐项核对结果、截图与冻结文件。', flush=True)


if __name__ == '__main__':
    main()
