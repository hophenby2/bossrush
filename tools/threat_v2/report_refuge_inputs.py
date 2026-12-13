#!/usr/bin/env python3
"""从在线求解器的 commands.tsv 复核短按、密集换键和停顿后的折返。"""
import argparse
import csv
import sys
from itertools import groupby
from pathlib import Path


def measure(keys):
    # 只读方向和低速位。贴边时斜向按键可能只产生横向位移，不能用坐标倒推。
    keys = [key & 0xF4 if key & 0xF0 else 0 for key in keys]
    short = sum(1 for key, run in groupby(keys) if key and len(list(run)) <= 3)
    changes = [0] + [int(a != b) for a, b in zip(keys, keys[1:])]
    peak = windows = count = 0
    first = None
    for i, changed in enumerate(changes):
        count += changed
        if i >= 15:
            count -= changes[i - 15]
        if i >= 14:
            windows += count >= 4
            if count > peak:
                peak, first = count, i - 14

    # 允许中间松键或沿另一轴移动。同帧两个轴都反向只计一次。
    reversals = set()
    for axis in (0x30, 0xC0):
        previous, last = 0, -13
        for i, key in enumerate(keys):
            direction = key & axis
            if direction:
                if i - last <= 12 and direction != previous:
                    reversals.add(i)
                previous, last = direction, i
    return len(keys), short, windows, peak, first, len(reversals)


def read_keys(path):
    with path.open(encoding='utf-8-sig', newline='') as stream:
        rows = csv.DictReader(stream, delimiter='\t')
        if not {'tick', 'input'}.issubset(rows.fieldnames or []):
            raise ValueError(f'{path} 缺少逐帧按键，不能用位移替代')
        for i, row in enumerate(rows):
            if int(row['tick']) != i:
                raise ValueError(f'{path} 在 F{i} 处帧号不连续')
            yield int(row['input'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('commands', type=Path, nargs='+', help='一个或多个 *.commands.tsv')
    out = csv.writer(sys.stdout, delimiter='\t', lineterminator='\n')
    out.writerow(['文件', '帧数', '移动短按', '15帧至少换键4次的窗口', '15帧换键峰值', '首个峰值起帧', '12帧内折返'])
    for path in parser.parse_args().commands:
        out.writerow([path, *measure(read_keys(path))])
