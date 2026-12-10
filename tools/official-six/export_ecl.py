#!/usr/bin/env python3
"""把 TH11/12/16 二进制核对过的脚本导出为 Lua；保留类型、掩码、地址和调用转换。"""
from __future__ import annotations

import argparse
import ast
from collections import Counter
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/th3x-tests'))
from ecl_source import Source, f32
from lua_data import lua


def arguments(text):
    # 带逗号、日文和转义字符的字符串必须整体读取。
    tokens = re.findall(r'\s*((?:_[SFDsfdg]{2}\s+)?"(?:\\.|[^"\\])*"|[^,]+)', text)
    result = []
    for token in tokens:
        token = token.strip()
        cast = re.match(r'^_([SFDsfdg]{2})\s+', token)
        if cast:
            token = token[cast.end():]
        if token.startswith('"'):
            value = ast.literal_eval(token)
            entry = {'value': value, 'type': 's'}
        elif re.fullmatch(r'\w+_\d+', token):
            entry = {'label': token}
        else:
            variable = token.startswith('[')
            value = token[1:-1] if variable else token
            floating = value.endswith('f') and not value.startswith('#')
            if value.startswith('#'):
                number = int(value[1:], 16)
                if number >= 0x80000000: number -= 0x100000000
            else:
                number = f32(float(value[:-1])) if floating else int(value)
            entry = {'var' if variable else 'value': number, 'type': 'f' if floating else 'i'}
            if value.startswith('#'): entry['bits'] = number & 0xffffffff
        if cast:
            entry['cast'] = cast[1]
        result.append(entry)
    return result


def export(path, game):
    declaration = path.with_suffix('.ecl.decl')
    # 三作使用相同的16字节指令头；复用原有读取器校验每条地址、时刻和长度。
    source = Source(declaration, path, game=10)
    text = declaration.read_text('utf-8')
    calls = {}
    for match in re.finditer(r'/\*\s*([0-9a-f]+) \([^*]+\*/\s*ins_(\d+)\((.*)\);', text):
        calls[int(match[1], 16)] = arguments(match[3])
    binary = path.read_bytes()
    programs = {}
    counts = Counter()
    for name, rows in source.subs.items():
        lookup = {r.address: i + 1 for i, r in enumerate(rows)}
        result = []
        for row in rows:
            args = calls[row.address]
            for arg in args:
                if 'label' in arg:
                    address = source.labels[arg.pop('label')]
                    if address not in lookup:
                        raise ValueError(f'{path.name}/{name}: 跳转离开当前子程序')
                    arg['target'] = lookup[address]
            # 原二进制参数个数包含可变调用参数，不能用字节数除以4猜测。
            argc = binary[row.address + 11]
            if argc != len(args):
                raise ValueError(f'{path.name}/{name}@{row.address:x}: 参数个数不同 {argc}/{len(args)}')
            if row.op in (11,15,16):
                first=2 if row.op==16 else 1
                length=int.from_bytes(binary[row.address+16:row.address+20],'little')
                at=row.address+20+length+(4 if row.op==16 else 0)
                for argument in args[first:]:
                    source_type,target_type=map(chr,binary[at:at+2]);at+=8
                    if source_type not in ('i','f','g') or target_type not in ('i','f'):
                        raise ValueError(f'{path.name}@{row.address:x}: 调用类型描述符未知')
                    argument['source_type']='f'if source_type in ('f','g')else'i'
                    argument['target_type']=target_type
            counts[row.op] += 1
            instruction = {'at': row.address, 'time': row.time, 'op': row.op,
                           'mask': row.mask, 'args': args}
            if game == 16 and binary[row.address + 12]:
                instruction['stack_refs'] = binary[row.address + 12]
            result.append(instruction)
        programs[name] = result
    expected = len(re.findall(r'\bins_\d+\(', text))
    if sum(counts.values()) != expected:
        raise ValueError(f'{path}: 导出漏掉指令 {sum(counts.values())}/{expected}')
    return {'game': game, 'file': path.name, 'sha256': source.sha256,
            'anim': re.findall(r'"([^"\n]+)"', re.search(r'anim\s*\{([^}]+)\}', text)[1]) if 'anim {' in text else [],
            'includes': re.findall(r'"([^"\n]+)"', re.search(r'ecli\s*\{([^}]+)\}', text)[1]) if 'ecli {' in text else [],
            'programs': programs}, counts


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs', required=True, type=Path)
    args = ap.parse_args()
    inputs = json.loads((args.inputs / 'sources.json').read_text())
    report = {'format': 1, 'games': {}}
    for game in (11, 12, 16):
        dest = ROOT / f'mod/GAME/original/{game}/ecl'
        dest.mkdir(parents=True, exist_ok=True)
        count = Counter()
        programs = 0
        files = {}
        paths=sorted((args.inputs / f'th{game}').glob('*.ecl'))
        expected={p.stem for p in paths}
        for previous in dest.glob('*.lua'):
            if previous.stem not in expected:
                if not previous.read_text().startswith('-- 原始 ECL 离线导出；'):raise ValueError(f'拒绝删除非本工具生成文件：{previous}')
                previous.unlink()
        for path in paths:
            data, ops = export(path, game)
            count.update(ops); programs += len(data['programs'])
            (dest / (path.stem + '.lua')).write_text('-- 原始 ECL 离线导出；保留来源字节身份，不表示运行时已完成。\nreturn ' + lua(data) + '\n')
            files[path.name] = {'sha256': data['sha256'], 'programs': len(data['programs']), 'instructions': sum(ops.values())}
        report['games'][str(game)] = {**{k: v for k, v in inputs['games'][str(game)].items() if k != 'inputs'},
                                     'files': files, 'programs': programs, 'instructions': sum(count.values()),
                                     'opcodes': dict(sorted(count.items()))}
        print(game, len(files), 'ECL', programs, '子程序', sum(count.values()), '指令', flush=True)
    (ROOT / 'tools/official-six/ecl_manifest.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')


if __name__ == '__main__':
    main()
