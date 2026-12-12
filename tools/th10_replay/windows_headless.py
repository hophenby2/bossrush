"""用 Windows 原版 TH10 1.00a 的空渲染设备连续回放，保留逐帧实测弹场。"""
import argparse
import csv
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parent / 'native_replay'
sys.path.insert(0, str(TOOLS))
from run import EXE_SHA256, config, digest, read
from analyze import load_frames


def build(folder):
    vswhere = Path(os.environ['ProgramFiles(x86)']) / 'Microsoft Visual Studio/Installer/vswhere.exe'
    root = subprocess.check_output([vswhere, '-latest', '-products', '*', '-requires',
                                    'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
                                    '-property', 'installationPath', '-utf8'], encoding='utf-8').strip()
    vc = Path(root) / 'VC/Auxiliary/Build/vcvars32.bat'
    if not vc.is_file():
        raise RuntimeError('需要 Visual Studio 的 x86 C++ 工具和 Windows SDK')
    cmd = folder / 'compile.cmd'
    cmd.write_text(r'''@echo off
call "%TH10_VC%" || exit /b 1
cl /nologo /O2 /MT /utf-8 /EHsc /std:c++17 "%TH10_SRC%\..\native_replay\wine_launcher.cpp" /Fe:replay-launcher.exe user32.lib || exit /b 1
cl /nologo /O2 /MT /utf-8 /EHsc /std:c++17 /LD /DTH10_HEADLESS_WINDOWS "%TH10_SRC%\wine_observer.cpp" /Fe:observer.dll dxguid.lib dinput8.lib d3d9.lib user32.lib winmm.lib ws2_32.lib
''', encoding='ascii')
    subprocess.run(['cmd.exe', '/d', '/c', 'compile.cmd'], cwd=folder, check=True,
                   env=dict(os.environ, TH10_VC=str(vc), TH10_SRC=str(HERE)))


def audit(folder, replay):
    meta = read(replay)
    assert digest(folder / 'th10.exe') == EXE_SHA256[10]
    assert digest(folder / 'replay/th10_01.rpy') == meta['sha256']
    done = json.loads((folder / 'native-complete.json').read_text())
    assert done['termination'] == 'returned_to_replay_menu'
    events = (folder / 'observer-events.tsv').read_text(encoding='cp932', errors='replace')
    assert '\tnull_device\t0\t0\t' in events
    trace, transitions = load_frames(folder / 'native-replay.tsv', 10)
    assert not transitions
    stages = {}
    inputs = {s['index']: s['inputs'] for s in meta['stages']}
    with (folder / 'native-scene-frames.tsv').open() as fp, (folder / 'native-scene.f64').open('rb') as data:
        rows = csv.DictReader(fp, delimiter='\t')
        for r in trace:
            stage, t = r['stage'], r['counter']
            assert t == stages.get(stage, 0) + 1, (stage, t, '计数器缺口')
            if t <= len(inputs[stage]):
                assert inputs[stage][t-1] == r['input'], (stage, t, '按键不同')
            else:
                assert r['input'] == 0, (stage, t, '超出录像的非零输入')
            stages[stage] = t
            row = next(rows)
            counter, x, y, n = struct.unpack('<4d', data.read(32))
            assert (stage, t, t, n) == (int(row['stage']), int(row['counter']), counter, int(row['bullets']))
            assert abs(x-r['x']) < 1e-5 and abs(y-r['y']) < 1e-5
            data.seek(int(n)*160, 1)
        assert next(rows, None) is None and data.tell() == data.seek(0, 2)
    assert list(stages) == list(inputs)
    result = dict(replay_sha256=meta['sha256'], executable_sha256=EXE_SHA256[10],
                  frames=len(trace), stages=stages, input_mismatches=0,
                  compared_inputs=sum(min(len(inputs[k]), v) for k, v in stages.items()),
                  extra_zero_frames={k:max(0,v-len(inputs[k])) for k,v in stages.items()},
                  unused_record_tail={k:max(0,len(inputs[k])-v) for k,v in stages.items()},
                  dead_frames=sum(r['state'] in (2, 4) for r in trace),
                  bomb_frames=sum(bool(r['input'] & 2) for r in trace), completion=done)
    (folder / 'audit.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('replay', type=Path)
    parser.add_argument('--game-dir', required=True, type=Path)
    parser.add_argument('--run-dir', required=True, type=Path)
    a = parser.parse_args()
    src, folder = a.game_dir.resolve(), a.run_dir.resolve()
    if src == folder or src in folder.parents:
        parser.error('运行目录不能在原作目录内')
    if digest(src / 'th10.exe') != EXE_SHA256[10] or read(a.replay)['game'] != 10:
        parser.error('必须使用已核实的日文 TH10 1.00a 和 TH10 录像')
    folder.mkdir(parents=True, exist_ok=False)
    build(folder)
    (folder / 'replay').mkdir()
    shutil.copy2(a.replay, folder / 'replay/th10_01.rpy')
    for name in ['th10.exe', 'th10.dat', 'thbgm.dat']:
        shutil.copy2(src / name, folder / name)
    (folder / 'th10.cfg').write_bytes(config(10, src))
    env = {k:v for k,v in os.environ.items() if not k.startswith('NATIVE_')}
    env['NATIVE_TH10_SCENE'] = '1'
    subprocess.run([folder / 'replay-launcher.exe', 'th10.exe'], cwd=folder, env=env, check=True,
                   creationflags=subprocess.CREATE_NO_WINDOW)
    audit(folder, a.replay)


if __name__ == '__main__':
    main()
