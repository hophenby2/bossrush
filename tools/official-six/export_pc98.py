#!/usr/bin/env python3
"""提取 PC-98 原始资源；TH04 STD 按 port64/stage_program.cpp 的字段逐项导出。"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys
import tempfile
from import_sources import run

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/th3x-tests'))
from lua_data import lua

ARCHIVES = {2: ('東方封魔.録',), 4: ('東方幻想.郷', '幻想郷ED.DAT'),
            5: ('怪綺談1.DAT', '怪綺談2.DAT', 'MUSIC.DAT')}


def th04_std(raw):
    def byte(at):
        if not 0 <= at < len(raw): raise ValueError('STD 字节越界')
        return raw[at]
    def word(at):
        byte(at + 1)
        return struct.unpack_from('<H', raw, at)[0]
    extent = word(0) + 2
    if extent > len(raw) or extent < 5: raise ValueError('STD 长度无效')
    raw = raw[:extent]
    at = 2
    def counted():
        nonlocal at
        n = byte(at); at += 1
        if at + n > extent: raise ValueError('STD 表被截断')
        data = list(raw[at:at + n]); at += n
        return data
    order, speeds = counted(), counted()
    n = byte(at); at += 1
    if not 0 < n <= 32: raise ValueError('STD 敌机脚本数无效')
    scripts = []
    for _ in range(n):
        offset = at - 2
        script = counted()
        if not script: raise ValueError('STD 空敌机脚本')
        scripts.append({'offset': offset, 'code': script})
    padding = byte(at); at += 1
    waves = []
    while True:
        offset = at - 3
        frame = word(at); at += 2
        if not frame: break
        n = byte(at); at += 1
        if not n or at + n * 8 > extent: raise ValueError('STD 敌机波次长度无效')
        spawns = []
        for _ in range(n):
            script = byte(at)
            if script >= len(scripts): raise ValueError('STD 引用了不存在的脚本')
            x, y = struct.unpack_from('<hh', raw, at + 1)
            spawns.append({'script': script, 'x': x, 'y': y, 'item': byte(at + 5),
                           'unused': [byte(at + 6), byte(at + 7)]})
            at += 8
        waves.append({'frame': frame, 'offset': offset, 'spawns': spawns})
    return {'map_order': order, 'scroll_speeds': speeds, 'scripts': scripts,
            'padding': padding, 'waves': waves, 'terminator': offset}


def bfnt(raw):
    if not raw.startswith(b'BFNT\x1a') or len(raw) < 32:
        raise ValueError('不支持的 BFNT 格式')
    if raw[5] & 127 != 3:
        # 单色字库不能套用四位精灵解码；完整保留，等待独立字体后端。
        return {'storage': 'original-font', 'flags': raw[5], 'bytes': raw.hex()}
    width, height, first, last = struct.unpack_from('<4H', raw, 8)
    if not width or width > 256 or width % 8 or not 0 < height < 256 or last < first:
        raise ValueError('BFNT 尺寸无效')
    at = 32 + struct.unpack_from('<H', raw, 28)[0]
    palette = None
    if raw[5] & 128:
        if at + 48 > len(raw): raise ValueError('BFNT 调色板被截断')
        palette = [[raw[at + i * 3 + 1], raw[at + i * 3 + 2], raw[at + i * 3]] for i in range(16)]
        at += 48
    size = width * height // 2 * (last - first + 1)
    if at + size > len(raw): raise ValueError('BFNT 像素被截断')
    return {'width': width, 'height': height, 'first': first, 'count': last - first + 1,
            'palette': palette, 'pixels': raw[at:at + size].hex()}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs', type=Path, required=True)
    ap.add_argument('--thtk', type=Path, required=True)
    ap.add_argument('--sources', type=Path, required=True)
    args = ap.parse_args()
    receipt = {'format': 1, 'games': {}}
    sources = json.loads((args.inputs / 'sources.json').read_text())
    table_source = args.sources / 'th04/port64/motion_tables.hpp'
    import re
    motion = {}
    for name in ('sine_quarter', 'atan_ratio'):
        match = re.search(name + r'\{\{(.*?)\}\}', table_source.read_text(), re.S)
        motion[name] = list(map(int, re.findall(r'-?\d+', match[1])))
    motion['source_sha256'] = hashlib.sha256(table_source.read_bytes()).hexdigest()
    table_dest = ROOT / 'mod/GAME/original/4'
    table_dest.mkdir(parents=True, exist_ok=True)
    (table_dest / 'motion_tables.lua').write_text('-- TH04 原作数学查表；由上游 motion_tables.hpp 导出，禁止替换为宿主三角函数。\nreturn ' + lua(motion) + '\n')
    for game, archives in ARCHIVES.items():
        dest = ROOT / f'mod/GAME/original/{game}'
        dest.mkdir(parents=True, exist_ok=True)
        members = {}
        parsed = {}
        for archive_index, archive in enumerate(archives, 1):
            archive_dest = dest / f'a{archive_index}'
            archive_dest.mkdir(exist_ok=True)
            source = args.inputs / f'th{game:02}' / archive
            with tempfile.TemporaryDirectory(prefix='pc98-resources-') as raw:
                temp = Path(raw)
                run([args.thtk / 'thdat', '-C', temp, '-x', game, source])
                files = sorted(p for p in temp.rglob('*') if p.is_file())
                for p in files:
                    data = p.read_bytes()
                    sha = hashlib.sha256(data).hexdigest()
                    key = f'a{archive_index}/{p.name}'
                    if key in members and members[key]['sha256'] != sha:
                        raise ValueError(f'th{game:02}: 原始资源重名且内容不同 {p.name}')
                    members[key] = {'archive': archive, 'size': len(data), 'sha256': sha}
                    kind = None
                    if game == 4 and p.suffix.upper() == '.STD': kind = 'std'
                    elif data.startswith(b'BFNT\x1a'): kind = 'bfnt'
                    if kind:
                        result = th04_std(data) if kind == 'std' else bfnt(data)
                        result.update(game=game, archive=archive, file=p.name, sha256=sha, format=kind)
                        parsed[key] = kind
                        filename = p.name.lower().replace('.', '_') + '.lua'
                        (archive_dest / filename).write_text('-- PC-98 原始数据离线导出；不改变字节、坐标或时间口径。\nreturn ' + lua(result) + '\n')
        receipt['games'][str(game)] = {**{k: v for k, v in sources['games'][str(game)].items() if k != 'inputs'},
                                     'members': members, 'exported': parsed}
        print(f'th{game:02}: {len(members)} 个原始资源，{len(parsed)} 个结构化导出', flush=True)
    (ROOT / 'tools/official-six/pc98_manifest.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')


if __name__ == '__main__': main()
