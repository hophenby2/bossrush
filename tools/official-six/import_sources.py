#!/usr/bin/env python3
"""只读导入六作的原始资料；不修改原作、源码仓库或玩家存档。"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import tempfile
import tomllib

GAMES = (11, 12, 16, 2, 4, 5)
PC98 = {2: ('HUMAROKU', ('東方封魔.録',)),
        4: ('GENSO', ('東方幻想.郷', '幻想郷ED.DAT')),
        5: ('KAIKI', ('怪綺談1.DAT', '怪綺談2.DAT', 'MUSIC.DAT'))}
WINDOWS_EXE = {
    11: (688128, '2978b17f6184d100d249d4311348dd30c5c32ec75c014b667a525b797d3d8813'),
    12: (737280, 'd8d644d2e64957a3031b1a1399d0502e1ddaa5252d2c4e492770ad6717827628'),
    16: (683520, 'c11776019f083978e66027e7394dafb1fb9543afca986f28049a49417e341929')}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def identity(path):
    data = path.read_bytes()
    return {'size': len(data), 'sha256': digest(data)}


def run(args, cwd=None):
    p = subprocess.run([str(a) for a in args], cwd=cwd, capture_output=True)
    if p.returncode:
        raise RuntimeError(p.stderr.decode('utf-8', 'replace'))
    return p.stdout


class Fat12:
    """读取 Anex86 HDI 中的 FAT12；目录和文件都按 FAT 链读取。"""
    def __init__(self, image):
        self.image = image
        if len(image) < 32:
            raise ValueError('HDI 文件头不完整')
        reserved, _, header, size, sector, _, _, _ = struct.unpack_from('<8I', image)
        if reserved or header < 32 or header + size != len(image) or sector not in (256, 512, 1024):
            raise ValueError('HDI 几何信息无效')
        candidates = []
        for at in range(header, min(len(image) - 64, header + 1024 * 1024), sector):
            bps, spc, rsv, nf, nr, nt, media, fs = struct.unpack_from('<HBHBHHBH', image, at + 11)
            if bps not in (512, 1024) or spc not in (1, 2, 4, 8, 16, 32, 64):
                continue
            if not rsv or nf != 2 or not nr or not nt or not fs or media < 0xf0:
                continue
            root_sectors = (nr * 32 + bps - 1) // bps
            clusters = (nt - rsv - nf * fs - root_sectors) // spc
            if not 0 < clusters < 4085 or at + nt * bps > len(image):
                continue
            fat_at = at + rsv * bps
            fat = image[fat_at:fat_at + fs * bps]
            mirror = image[fat_at + fs * bps:fat_at + 2 * fs * bps]
            # 本地 PC-98 DOS 镜像的 BPB media 为 F8，FAT 保留项为 FE；
            # 与上游读取器一致，以镜像副本及簇链为准，不把两者相等当格式要求。
            if fat != mirror or fat[0] < 0xf0 or fat[1:3] != b'\xff\xff':
                continue
            candidates.append((at, bps, spc, nr, clusters, fat_at, fs, fat))
        if len(candidates) != 1:
            raise ValueError(f'需要唯一且完整的 FAT12 分区，找到 {len(candidates)} 个')
        at, bps, spc, nr, clusters, fat_at, fs, self.fat = candidates[0]
        self.offset, self.cluster_size, self.max_cluster = at, bps * spc, clusters + 1
        self.root_at = fat_at + 2 * fs * bps
        self.root_size = nr * 32
        self.data_at = self.root_at + ((self.root_size + bps - 1) // bps) * bps

    def chain(self, first):
        seen = set()
        while first < 0xff8:
            if first < 2 or first > self.max_cluster or first in seen:
                raise ValueError(f'FAT 链无效：{first}')
            seen.add(first)
            yield first
            pos = first + first // 2
            if pos + 2 > len(self.fat):
                raise ValueError('FAT 链越界')
            word = int.from_bytes(self.fat[pos:pos + 2], 'little')
            first = word >> 4 if first & 1 else word & 0xfff

    def contents(self, first):
        return b''.join(self.image[self.data_at + (c - 2) * self.cluster_size:
                                   self.data_at + (c - 1) * self.cluster_size] for c in self.chain(first))

    def entries(self, first=None):
        raw = self.image[self.root_at:self.root_at + self.root_size] if first is None else self.contents(first)
        for pos in range(0, len(raw), 32):
            entry = raw[pos:pos + 32]
            if not entry[0]:
                break
            if entry[0] == 0xe5 or entry[11] & 8:
                continue
            name = entry[:8].rstrip(b' ')
            if name[:1] == b'\x05':
                name = b'\xe5' + name[1:]
            ext = entry[8:11].rstrip(b' ')
            name = (name + (b'.' + ext if ext else b'')).decode('cp932')
            if name in ('.', '..'):
                continue
            if '/' in name or '\\' in name:
                raise ValueError('FAT 文件名包含路径分隔符')
            yield name, bool(entry[11] & 16), *struct.unpack_from('<HI', entry, 26)

    def read(self, path):
        parts = path.split('/')
        if any(p in ('', '.', '..') for p in parts):
            raise ValueError('只接受相对于 FAT 根目录的文件路径')
        directory = None
        for index, part in enumerate(parts):
            matches = [e for e in self.entries(directory) if e[0].upper() == part.upper()]
            if len(matches) != 1:
                raise ValueError(f'HDI 缺少或重复文件：{path}')
            _, is_dir, first, size = matches[0]
            if index < len(parts) - 1:
                if not is_dir:
                    raise ValueError(f'HDI 路径不是目录：{path}')
                directory = first
            else:
                if is_dir:
                    raise ValueError(f'HDI 路径不是文件：{path}')
                raw = self.contents(first) if first else b''
                if len(raw) < size:
                    raise ValueError(f'HDI 文件被截断：{path}')
                return raw[:size]


def import_pc98(game, repo, fat, output):
    directory, archives = PC98[game]
    config = tomllib.loads((repo / 'config/targets.toml').read_text())
    programs = [a for a in config['artifacts'] if a.get('game') == f'th{game:02}']
    if len(programs) != 4:
        raise ValueError(f'th{game:02} 来源清单应包含四个原始程序')
    files = {}
    # 逐个校验程序；镜像整体哈希会因原作写入配置/分数而改变。
    for artifact in programs:
        path = artifact['dos_path']
        raw = fat.read(path)
        if (len(raw), digest(raw)) != (artifact['size'], artifact['sha256']):
            raise ValueError(f'原作程序不匹配：{path}')
        files[path.split('/')[-1]] = raw
    for name in archives:
        files[name] = fat.read(directory + '/' + name)
    for name, raw in files.items():
        (output / name).write_bytes(raw)
    return {name: {'size': len(raw), 'sha256': digest(raw)} for name, raw in files.items()}


def import_windows(game, windows, thtk, output):
    name = f'th{game:02}'
    dats = sorted(windows.rglob(name + '.dat'))
    if len(dats) != 1:
        raise ValueError(f'{name}.dat 需要唯一来源，找到 {len(dats)} 个')
    dat = dats[0]
    exe = dat.with_suffix('.exe')
    actual = identity(exe)
    if (actual['size'], actual['sha256']) != WINDOWS_EXE[game]:
        raise ValueError(f'原作日文程序不匹配：{exe}')
    names = []
    for line in run([thtk / 'thdat', '-l', game, dat]).decode().splitlines()[1:]:
        fields = line.split()
        if fields and Path(fields[0]).suffix.lower() in ('.ecl', '.anm', '.std', '.sht', '.msg', '.fmt'):
            name = fields[0]
            if Path(name).name != name or '\\' in name:
                raise ValueError('DAT 文件名包含路径')
            if name in names:
                raise ValueError(f'{dat}: DAT存在重复资料条目：{name}；先从原始压缩包重新提取，不能静默覆盖')
            names.append(name)
    run([thtk / 'thdat', '-C', output, '-x', game, dat, *names])
    for name in names:
        if name.endswith('.ecl'):
            run([thtk / 'thecl', '-r', '-x', '-j', '-d', game, output / name, output / (name + '.decl')])
    return {'exe': {'path': str(exe), **actual}, 'dat': {'path': str(dat), **identity(dat)},
            'files': {n: identity(output / n) for n in names}}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sources', type=Path, required=True)
    ap.add_argument('--windows-root', type=Path, required=True)
    ap.add_argument('--windows-game-root',action='append',default=[],metavar='GAME=PATH',help='单作新解压的原始目录，覆盖其windows-root检索位置')
    ap.add_argument('--source-archive',action='append',default=[],metavar='GAME=PATH',help='记录本次使用的来源压缩包身份')
    ap.add_argument('--hdi', type=Path, required=True)
    ap.add_argument('--thtk', type=Path, required=True, help='原生 thdat/thecl 所在目录')
    ap.add_argument('--output', type=Path, required=True, help='新的外部缓存目录，不能是源码仓库')
    args = ap.parse_args()
    def overrides(values):
        result={}
        for value in values:
            game,separator,path=value.partition('=')
            if not separator or game not in('11','12','16')or int(game)in result:ap.error('需要不重复的Windows作品编号11/12/16及GAME=PATH')
            result[int(game)]=Path(path).resolve()
        return result
    windows=overrides(args.windows_game_root);archives=overrides(args.source_archive)
    if args.output.exists():
        ap.error('输出目录已存在；使用新目录，避免覆盖已导入的资料')
    output = args.output.resolve()
    protected = [args.sources.resolve(), args.windows_root.resolve(), args.hdi.resolve().parent,*windows.values(),*(p.parent for p in archives.values())]
    if any(output.is_relative_to(p) or p.is_relative_to(output) for p in protected):
        ap.error('输出目录必须与来源目录相互独立')
    fat = Fat12(args.hdi.read_bytes())
    receipt = {'format': 1, 'hdi': {'path': str(args.hdi), **identity(args.hdi)}, 'games': {}}
    output.parent.mkdir(parents=True, exist_ok=True)
    # 在同一文件系统内生成；失败不留下被误认成成功的半成品目录。
    with tempfile.TemporaryDirectory(prefix='native-six-', dir=output.parent) as raw:
        staging = Path(raw)
        for game in GAMES:
            repo = args.sources / f'th{game:02}'
            dest = staging / f'th{game:02}'
            dest.mkdir()
            entry = {'repository': run(['git', '-C', repo, 'remote', 'get-url', 'origin']).decode().strip(),
                     'commit': run(['git', '-C', repo, 'rev-parse', 'HEAD']).decode().strip(),
                     'branch': run(['git', '-C', repo, 'branch', '--show-current']).decode().strip()}
            entry['inputs'] = (import_pc98(game, repo, fat, dest) if game < 6 else
                               import_windows(game, windows.get(game,args.windows_root), args.thtk, dest))
            if game in archives:entry['source_archive']={'path':str(archives[game]),**identity(archives[game])}
            receipt['games'][str(game)] = entry
            print(f'th{game:02}：原始资料导入完成', flush=True)
        (staging / 'sources.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')
        staging.rename(output)
    print(output)


if __name__ == '__main__':
    main()
