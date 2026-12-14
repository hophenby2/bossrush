#!/usr/bin/env python3
"""把 v12 至 v21 的七张 Windows 闭环记录导出为不依赖切片的轻量 HTML。"""
import argparse
import base64
import gzip
import json
from pathlib import Path
import struct

import numpy as np

from build_route_collection import assets, laser_display


CARDS = {
    3300001: ('风神录', '「风神之神德」', 'Shintoku', (3357, 5761)),
    3300003: ('风神录', '河童一非', 'Nitori', ()),
    3300013: ('风神录', '风神「二百十日」', 'Typhoon210', (620, 660)),
    3300015: ('风神录', '「无双风神」', 'Musou', (733, 882)),
    2900043: ('永夜抄', '灭罪「正直者之死」', 'HonestMan', ()),
    2900048: ('永夜抄', 'EX 关底 8 非', 'Mokou8', ()),
    3000005: ('红魔乡', '「红色幻想乡」（Lunatic）', 'Scarlet', ()),
}
TEMPLATE = Path(__file__).with_name('refuge_lite.template.html')
REPLAY_KEYS = {3300001: 'S', 3300003: 'K', 3300013: 'T', 3300015: 'M'}


def filename(key):
    return f'{key}-{CARDS[key][2]}.html'


def encode(frames, key, colors):
    """每 120 帧独立编码。按对象和代次排序，首帧及中断后用绝对坐标。"""
    rows = np.concatenate(frames)
    if not len(rows):
        data = b''
    else:
        t = np.repeat(np.arange(len(frames), dtype='u1'), [len(b) for b in frames])
        order = np.lexsort((t, rows[:, 2], rows[:, 1]))
        rows, t = rows[order], t[order]
        reset = np.r_[True, (rows[1:, 1] != rows[:-1, 1]) |
                      (rows[1:, 2] != rows[:-1, 2]) | (t[1:] != t[:-1] + 1)]
        pos = np.rint(rows[:, 4:6] * 32).astype('<i2')
        delta = np.diff(pos, axis=0, prepend=np.zeros((1, 2), dtype='<i2'))
        delta[reset] = pos[reset]
        velocity = np.diff(rows[:, 4:6], axis=0, prepend=np.zeros((1, 2)))
        velocity[reset] = rows[reset, 14:16]
        # 只有下一条确为同一枚弹时才用位移定向，块尾单点保留观测方向。
        first = np.flatnonzero(reset[:-1] & ~reset[1:])
        velocity[first] = velocity[first + 1]
        angle = np.arctan2(-velocity[:, 1], velocity[:, 0])
        rot = np.rint(angle * 128 / np.pi + 64).astype('u1')
        rot[np.abs(velocity).sum(axis=1) < 1e-6] = 0
        col = rows[:, 10].astype('u1')
        if key == 3000005:
            col += 16 * (rows[:, 6] > 8).astype('u1')
        colors.update(np.unique(col).tolist())
        col[rows[:, 11] != 1] |= 128
        t[reset] |= 128
        data = t.tobytes() + delta.T.tobytes() + col.tobytes() + rot.tobytes()
    return base64.b64encode(gzip.compress(data, compresslevel=3, mtime=0)).decode()


def sprites(key, colors, lasers):
    # 与详细回放共用原作贴图解析。红色幻想乡的大小弹可能同色。
    tracks = [(0, 0, 2, c % 16 if key == 3000005 else c, 0, 0) for c in colors]
    tracks.extend((0, 0, 3, c, 0, 1) for c in sorted({b[0] for row in lasers for b in row}))
    art = assets(key, tracks)
    if key != 3000005:
        return art
    return {str(c): art[('large:' if c > 16 else 'small:') + str(c % 16)] for c in colors}


def load_card(run, scenes, key):
    def read(suffix):
        return json.loads((run / f'{key}.{suffix}.json').read_text(encoding='utf8'))

    meta, capture = read('refuge'), read('capture')
    n = meta['frames']
    if (meta['route_planner'] not in ('scored_safety_room_v12', 'scored_safety_room_v13', 'scored_safety_room_v14',
                                     'scored_safety_room_v15', 'scored_safety_room_v16',
                                     'scored_safety_room_v17', 'scored_safety_room_v18',
                                     'scored_safety_room_v19', 'scored_safety_room_v20',
                                     'scored_safety_room_v21') or capture['ended'] != 'card_end'
            or not all(capture[k] for k in ('complete', 'geometry_complete', 'lifecycle_complete'))
            or n != capture['sampled_frames'] or int(capture['spec']['key']) != key):
        raise ValueError(f'{key} 版本不符或记录不完整')
    cmd = np.loadtxt(run / f'{key}.commands.tsv', skiprows=1)
    route = np.loadtxt(run / f'{key}.route.tsv', skiprows=1)
    if not np.array_equal(cmd[:, 0], np.arange(n)) or not np.allclose(
            cmd[:, 3:5], route[:, 1:3], rtol=0, atol=1e-5):
        raise ValueError(f'{key} 逐帧输入和路线不一致')
    parts, frames, boss, lasers, gaps, colors = [], [], [], [], [], set()
    count = 0
    with gzip.open(scenes / f'{key}.gz', 'rb') as stream:
        for i in range(n):
            tick, x, y, length = struct.unpack('<4d', stream.read(32))
            if tick != i or max(abs(x - cmd[i, 3]), abs(y - cmd[i, 4])) > .001:
                raise ValueError(f'{key} F{i} 弹场和路线不一致')
            count += int(length)
            rows = np.frombuffer(stream.read(int(length)*160), '<f8').reshape(int(length), 20)
            body = rows[(rows[:, 12] == 2) & (rows[:, 6] > 0)]
            boss.append(body[0, 4:6].round(3).tolist() if len(body) else None)
            lasers.append([[int(b[10]), int(b[11]), *b[[4, 5, 8]].round(5).tolist(),
                            round(float(b[6]+b[7]+b[14]), 4), round(float(b[15]), 4)]
                           for b in rows[rows[:, 3] == 3] if b[15] > 0 and b[6]+b[7]+b[14] > 0])
            b = rows[rows[:, 12] == 0]
            if np.any(b[:, 3] != 2) or np.any(b[:, 8] != 0):
                raise ValueError(f'{key} F{i} 出现未支持的普通弹判定形状')
            # 余量按未量化的实际坐标计算，显示时才裁剪与取整。
            gap = (np.abs(b[:, 4:6] - [x, y]) - b[:, 6:8]).max(axis=1)
            gaps.append(float(gap[b[:, 11] == 1].min(initial=1000)))
            frames.append(b[(np.abs(b[:, 4]) <= 240) & (np.abs(b[:, 5]) <= 272)])
            if len(frames) == 120 or i == n - 1:
                parts.append(encode(frames, key, colors))
                frames.clear()
        if stream.read(1) or count != capture['records']:
            raise ValueError(f'{key} 弹场记录数不一致')
    data = dict(routes=cmd[:, [3, 4, 7]].round(5).tolist(), sprites=sprites(key, colors, lasers),
                boss=boss, lasers=lasers, gap=np.round(gaps, 5).tolist(), bullets=parts,
                laserDisplay=laser_display(key))
    return data, meta


def render(folder, key, data, meta):
    game, title, _, marks = CARDS[key]
    n = meta['frames']
    low = int(np.argmin(data['gap']))
    options = ''.join(f'<option value="{filename(k)}"{" selected" if k == key else ""}>'
                      f'{g}　{t}</option>' for k, (g, t, _, _) in CARDS.items())
    jumps = ''.join(f'<button data-jump="{i}">F{i}</button>' for i in marks)
    links = ''
    if key == 3300013 and (folder / 'Compare-Typhoon210.html').exists():
        links += '<a href="Compare-Typhoon210.html">横拉与急停对照</a>'
    if key in REPLAY_KEYS and (folder / 'Compare-TH10.html').exists():
        links += f'<a href="Compare-TH10.html?card={REPLAY_KEYS[key]}">原版录像对照</a>'
    page = TEMPLATE.read_text(encoding='utf8')
    fields = dict(NAME=title, GAME='东方'+game, KEY=key, FILE=filename(key), OPTIONS=options,
                  VERSION=meta['route_planner'].rsplit('_', 1)[1],
                  AIM='击破 · 输出对位' if meta['aimed_updates'] else '耐久 · 无需对位',
                  LINKS=links, TIGHT=low, END=n-1, COUNT=len(marks)+1,
                  MARKS=jumps or f'<button data-jump="{n//2}">中段</button>',
                  DURATION=f'{n//3600:02}:{n%3600/60:05.2f}',
                  NOTICE=f'　·　全程有 {meta["margin_violation_frames"]} 帧低于保护余量'
                  if meta['margin_violation_frames'] else '')
    for name, value in fields.items():
        page = page.replace(f'__{name}__', str(value))
    page = page.replace('__RECORD__', json.dumps(data, separators=(',', ':'), allow_nan=False))
    (folder / filename(key)).write_text(page, encoding='utf8', newline='\n')
    print(key, n, f'F{low}', data['gap'][low], flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path, help='含逐帧输入、路线及两份摘要的独立数据目录')
    parser.add_argument('scenes', type=Path, help='含每卡 <编号>.gz 的完整观测目录')
    parser.add_argument('output', type=Path, help='输出七张轻量回放的目录')
    args = parser.parse_args()
    args.output.mkdir(exist_ok=True, parents=True)
    for card in CARDS:
        render(args.output, card, *load_card(args.run, args.scenes, card))
