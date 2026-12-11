#!/usr/bin/env python3
"""Validate/extract original PBG archives and disassemble the Stage 6 scripts.

Format and instruction evidence: ssg/internal/LZ.{cpp,hpp}, ssg/ECLLen.h,
ssg/ECL.h, ECLC/Eclcdef.h and ssg/internal/Stage.cpp. Recovered labels are
numeric byte offsets; original source labels/comments cannot be recovered.
"""

import argparse
import hashlib
import json
import re
import struct
from pathlib import Path


def unpack_archive(data):
    if len(data) < 12 or data[:4] != b'PBG\x1a':
        raise ValueError('Not a PBG archive')
    checksum, count = struct.unpack_from('<II', data, 4)
    if count > (len(data) - 12) // 12:
        raise ValueError('Truncated archive directory')
    entries = [struct.unpack_from('<III', data, 12 + i * 12) for i in range(count)]
    total = 0
    result = []
    for i, (size, start, expected) in enumerate(entries):
        end = entries[i + 1][1] if i + 1 < count else len(data)
        if not (12 + 12 * count <= start <= end <= len(data)):
            raise ValueError(f'Invalid entry bounds: {i}')
        compressed = data[start:end]
        actual = sum(compressed) & 0xffffffff
        if actual != expected:
            raise ValueError(f'Entry checksum mismatch: {i}')
        total = (total + actual + size + start) & 0xffffffff
        result.append((decompress(compressed, size), {
            'index': i, 'offset': start, 'compressed_size': end - start,
            'uncompressed_size': size, 'checksum': actual,
        }))
    if total != checksum:
        raise ValueError('Archive checksum mismatch')
    return result


def decompress(data, size):
    bit = 0

    def read(n):
        nonlocal bit
        if bit + n > len(data) * 8:
            raise ValueError('Truncated LZSS stream')
        value = 0
        for _ in range(n):
            value = (value << 1) | ((data[bit // 8] >> (7 - bit % 8)) & 1)
            bit += 1
        return value

    dictionary = bytearray(8192)
    initialized = bytearray(8192)
    out = bytearray()

    def emit(value):
        if len(out) >= size:
            raise ValueError('LZSS output exceeds declared size')
        pos = len(out) & 8191
        dictionary[pos] = value
        initialized[pos] = 1
        out.append(value)

    while len(out) < size:
        if read(1):
            emit(read(8))
        else:
            offset = read(13)
            if offset == 0:
                break
            offset -= 1
            length = read(4) + 3
            for j in range(length):
                pos = (offset + j) & 8191
                if not initialized[pos]:
                    raise ValueError('Uninitialized LZSS dictionary reference')
                emit(dictionary[pos])
    if len(out) != size:
        raise ValueError(f'Size mismatch: {len(out)} != {size}')
    return bytes(out)


def instruction_table(root):
    lengths = re.findall(r'^\s*(\d+),?[ \t]*//[ \t]*(\w*)',
                         (root / 'ssg/ECLLen.h').read_text(), re.M)
    if len(lengths) != 256:
        raise ValueError('Expected a 256-opcode ECL table')
    table = {i: {'size': int(n), 'name': name} for i, (n, name) in enumerate(lengths)}
    constants = dict(re.findall(r'^#define\s+(ECL_\w+)\s+(0x[0-9a-fA-F]+)\b',
                                (root / 'ssg/ECL.h').read_text(), re.M))
    old = (root / 'ECLC/Eclcdef.h').read_text()
    for _, constant, params in re.findall(r'\{"(\w+)"\s*,\s*(ECL_\w+)\s*,([^}]+)\}', old):
        code = int(constants[constant], 16)
        types = re.findall(r'DT_(U[124]|S[124]|JMP)\b', params)
        table[code]['types'] = types
    # Newer instructions absent from the historical compiler's definition file.
    extra = {
        'ACC': ['S1', 'U2'], 'ACCXYA': ['S2', 'S2', 'U2'], 'GRAX': ['U1'],
        'XYL': ['S2'], 'T2ITEM': ['U1'], 'HITXY': ['U2', 'U2'],
        'ITEM': ['U1'], 'STG4EFC': ['U1'], 'ANMEX': ['U1'],
        'BITLASER': ['U1'], 'BITATTACK': ['U4'], 'BITCMD': ['U1', 'S4'],
        'ENEMYSETD': ['S2', 'S2', 'U1', 'U1'],
        'BOSSSET': ['U1'], 'JEQ': ['JMP'],
    }
    for row in table.values():
        if row['name'] in extra:
            row['types'] = extra[row['name']]
        if row['size'] == 1:
            row['types'] = []
        if 'types' in row:
            size = 1 + sum(4 if t == 'JMP' else int(t[1]) for t in row['types'])
            if size != row['size']:
                raise ValueError(f'Parameter schema mismatch: {row}')
    return table


def disassemble_ecl(data, table):
    count, = struct.unpack_from('<I', data)
    if count > 256 or 4 + 4 * count > len(data):
        raise ValueError('Invalid ECL entry count')
    entries = list(struct.unpack_from(f'<{count}I', data, 4))
    start = 4 + 4 * count
    if any(not start <= a < len(data) for a in entries):
        raise ValueError('Invalid ECL entry table')
    rows = []
    offset = start
    while offset < len(data):
        spec = table[data[offset]]
        size = spec['size']
        if not size or offset + size > len(data):
            raise ValueError(f'Invalid ECL instruction at 0x{offset:x}')
        raw = data[offset:offset + size]
        params = []
        at = 1
        for typ in spec.get('types', []):
            n = 4 if typ == 'JMP' else int(typ[1])
            params.append(int.from_bytes(raw[at:at + n], 'little', signed=typ.startswith('S')))
            at += n
        rows.append({'offset': offset, 'opcode': raw[0], 'name': spec['name'],
                     'params': params if 'types' in spec else None,
                     'types': spec.get('types'), 'raw': raw.hex(' ')})
        offset += size
    boundaries = {r['offset'] for r in rows}
    for row in rows:
        for typ, value in zip(row['types'] or [], row['params'] or []):
            if typ == 'JMP' and value not in boundaries:
                raise ValueError(f'Jump is not an instruction boundary: {row}')
    if not set(entries) <= boundaries:
        raise ValueError('Entry is not an instruction boundary')
    return entries, rows


def render_ecl(entries, rows):
    labels = {}
    for i, a in enumerate(entries):
        labels.setdefault(a, []).append(f'ENEMY_{i:02d}')
    lines = ['; Recovered instruction listing; addresses are absolute offsets in the ECL blob.',
             '; Named source labels and source comments are not stored in ENEMY.DAT.']
    for row in rows:
        for label in labels.get(row['offset'], []):
            lines.extend(['', f'{label}:'])
        if row['params'] is None:
            operands = 'raw=' + row['raw'][3:]
        else:
            operands = ', '.join(f'0x{p:04X}' if t == 'JMP' else str(p)
                                 for t, p in zip(row['types'], row['params']))
        lines.append(f"{row['offset']:04X}  {row['name']:<12} {operands}")
    return '\n'.join(lines) + '\n'


def disassemble_scl(data):
    spec = {
        0: ('TIME', 'I'), 1: ('ENEMY', 'hhB'), 2: ('SSP', 'h'),
        3: ('EFC', 'B'), 4: ('END', ''), 5: ('BOSS', 'hhB'),
        6: ('MWOPEN', ''), 7: ('MWCLOSE', ''), 8: ('MSG', None),
        9: ('KEY', ''), 10: ('NPG', ''), 11: ('FACE', 'B'),
        12: ('MUSIC', 'B'), 13: ('BOSSDEAD', ''), 14: ('LOADFACE', 'BB'),
        15: ('WAITEX', 'BI'), 16: ('STAGECLEAR', ''), 17: ('MAPPALETTE', ''),
        18: ('GAMECLEAR', ''), 19: ('DELENEMY', ''), 20: ('ENEMYPALETTE', ''),
        21: ('STAFF', 'B'), 22: ('EXTRACLEAR', ''),
    }
    rows = []
    offset = 0
    while offset < len(data):
        name, fmt = spec[data[offset]]
        if fmt is None:
            end = data.index(0, offset + 1)
            params = [data[offset + 1:end].decode('cp932')]
            size = end + 1 - offset
        else:
            size = 1 + struct.calcsize('<' + fmt)
            params = list(struct.unpack_from('<' + fmt, data, offset + 1))
        rows.append({'offset': offset, 'name': name, 'params': params})
        offset += size
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    raw = args.archive.read_bytes()
    extracted = unpack_archive(raw)
    args.output.mkdir(parents=True, exist_ok=True)
    manifest = {'source': str(args.archive.resolve()), 'sha256': hashlib.sha256(raw).hexdigest(), 'entries': []}
    for i, (blob, meta) in enumerate(extracted):
        name = f'entry_{i:02d}.bin'
        if i < 6:
            name = f'stage{i + 1}.ecl.bin'
        elif i < 12:
            name = f'stage{i - 5}.scl.bin'
        (args.output / name).write_bytes(blob)
        manifest['entries'].append(dict(meta, file=name, sha256=hashlib.sha256(blob).hexdigest()))
    entries, rows = disassemble_ecl(extracted[5][0], instruction_table(root))
    (args.output / 'stage6.ecl.txt').write_text(render_ecl(entries, rows))
    scl = disassemble_scl(extracted[11][0])
    (args.output / 'stage6.scl.txt').write_text('\n'.join(
        f"{r['offset']:04X}  {r['name']:<12} {json.dumps(r['params'], ensure_ascii=False)}" for r in scl) + '\n')
    (args.output / 'stage6.json').write_text(json.dumps({'entries': entries, 'ecl': rows, 'scl': scl}, indent=2, ensure_ascii=False) + '\n')
    (args.output / 'manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    print(f'Validated and extracted {len(extracted)} entries; Stage 6: {len(entries)} enemy entries, {len(rows)} ECL instructions.')
    print(args.output.resolve())


if __name__ == '__main__':
    main()
