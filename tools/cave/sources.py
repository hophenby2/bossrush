"""只读核对移植源。输出文件索引，不提取程序或图像，也不修改原作目录。

主机版目录按 EVAC-PC-LABEL 的 docs/GAME_DATA.md 和 SDOJ-Recomp
的 README 核对。街机压缩包只读 ZIP 目录，不加载模拟器、录像或存档。
"""
import argparse
import json
from pathlib import Path
import sys
from zipfile import BadZipFile, ZipFile


ARCADE = {
    'daioujou': ('044', ('ddp3_v101.u36', 'ddp3_v101_16m.u36',
                         'ddp3_d_d_1_0.u36', 'dd v100.bin', 'ddb10.u45')),
    'ketsui': ('047', ('ketsui_v100.u38', 'ketsui_prg_revised.bin',
                      'ketsui_prg_original.bin')),
}
BASE = ('default.xex', 'ca022100.bin', 'ca022110.bin')
TU = ('default.xexp', 'ca022100.binp', 'ca022110.binp')


def arcade(path):
    with ZipFile(path) as archive:
        entries = {}
        for item in archive.infolist():
            if item.is_dir():
                continue
            name = item.filename.replace('\\', '/').split('/')[-1].lower()
            key = name.removeprefix('cave_')
            if key in entries:
                raise ValueError(f'包内存在重复文件名 {key}')
            entries[key] = item
    matches = [(game, code, n) for game, (code, programs) in ARCADE.items()
               for n in programs if n in entries]
    if len(matches) != 1:
        raise ValueError('无法唯一确定街机程序版本')
    game, code, program = matches[0]
    required = {
        program: 0x200000,
        f'a{code}01w064.u7': 0x800000, f'a{code}02w064.u8': 0x800000,
        f'b{code}01w064.u1': 0x800000, f't{code}01w064.u19': 0x800000,
    }
    files = {}
    for name, size in required.items():
        item = entries.get(name)
        if item is None or item.file_size != size:
            raise ValueError(f'{name} 缺失或长度不符，期望 {size} 字节')
        files[name] = dict(member=item.filename, size=size, crc32=f'{item.CRC:08x}')
    return dict(game=game, platform='arcade', program=program, files=files)


def console(path):
    files = {p.name.lower(): p for p in path.iterdir() if p.is_file()}
    present = lambda n: n in files and files[n].stat().st_size > 0
    if present('eboot.bin'):
        choices = [game for game in ARCADE if present(f'{game}_01000.prx')]
        if len(choices) != 1:
            raise ValueError('没有唯一匹配的 PS4 主模块')
        game = choices[0]
        modules = sorted(n for n in files if n.startswith(game + '_')
                         and n.endswith('.prx') and present(n))
        return dict(game=game, platform='ps4', modules=['eboot.bin', *modules])
    if any(n in files for n in BASE):
        missing = [n for n in BASE if not present(n)]
        if missing:
            raise ValueError('Xbox 360 缺少 ' + '、'.join(missing))
        patches = [n for n in TU if present(n)]
        packages = [n for n in files if n.startswith('tu_11lk1v7_')
                    and n.endswith(('00084', '00085')) and present(n)]
        if len(patches) == len(TU):
            update = '补丁三件齐全，需核对版本'
        elif packages:
            update = '发现更新包，需核对版本'
        else:
            update = '缺少完整 TU 1.01'
        return dict(game='sdoj', platform='xbox360', modules=list(BASE),
                    update=update, patches=patches, packages=sorted(packages))
    raise ValueError('目录中未识别到目标主机版文件')


def inspect(path):
    if path.is_dir():
        result = console(path)
    elif path.suffix.lower() == '.zip':
        result = arcade(path)
    else:
        raise ValueError('请指定街机 ZIP 或已导出的主机版数据目录')
    return dict(source=path.name, **result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, nargs='+')
    rows = []
    for path in parser.parse_args().source:
        try:
            rows.append(inspect(path))
        except (OSError, ValueError, BadZipFile) as err:
            rows.append(dict(source=path.name, error=str(err)))
    print(json.dumps(rows, ensure_ascii=False, indent=2))
    return int(any('error' in r for r in rows))


if __name__ == '__main__':
    sys.exit(main())
