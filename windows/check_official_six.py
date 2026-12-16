#!/usr/bin/env python3
"""在独立临时目录检查六作与秋霜玉的 Sub 原生接口，不载入玩家存档或回放。"""
import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def prepare(work, engine, dll_dir):
    shutil.copy2(engine, work/'LuaSTGSub.exe')
    for dll in ('d3dcompiler_47.dll', 'xaudio2_9redist.dll'):
        shutil.copy2(dll_dir/dll, work/dll)
    for folder in ('mod/GAME/original', 'Resources/OriginalAudio', 'Resources/Original/16', 'Resources/SSG'):
        shutil.copytree(ROOT/folder, work/folder)
    white = Path('Resources/th43/effect/white.png')
    (work/white.parent).mkdir(parents=True)
    shutil.copy2(ROOT/white, work/white)
    shutil.copy2(ROOT/'windows/tests/official_six.lua', work/'core.lua')
    shutil.copy2(ROOT/'windows/tests/ssg.lua', work/'ssg.lua')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--engine', type=Path, default=ROOT/'windows/build/source_mesh/bin/LuaSTGSub.exe')
    parser.add_argument('--dll-dir', type=Path, default=ROOT/'windows/build/official-sub/build/bin')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='bossrush-six-') as folder:
        work = Path(folder)
        prepare(work, args.engine, args.dll_dir)
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 0
        outcome = subprocess.run([str(work/'LuaSTGSub.exe')], cwd=work, startupinfo=startup, timeout=180)
        result = work/'six-result.txt'
        if not result.exists() or outcome.returncode:
            for log in work.rglob('*.log'):
                print(log.read_text(encoding='utf-8', errors='replace')[-4000:])
            outcome.check_returncode()
            raise RuntimeError('Sub 退出时没有写出六作验证结果')
        message = result.read_text(encoding='utf-8')
        if message != 'OK':
            raise RuntimeError(message)
        print('六作与秋霜玉 Sub 接口检查通过，覆盖 194 个音效槽、TH16 图元及 PC-98 三作的双层画面和 PCM。')


if __name__ == '__main__':
    main()
