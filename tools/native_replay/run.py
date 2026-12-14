#!/usr/bin/env python3
"""在私有 Wine 目录中，从选定面连续播放已校验版本的原版录像。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import time
from analyze import EXE_SHA256, digest
from replay_file import read

HERE = Path(__file__).resolve().parent


def acp_alias(name):
    # Wine 的 ACP1252；五个未定义字节保持同值控制字符，而非替换为问号。
    return ''.join(bytes([c]).decode('cp1252') if c not in [0x81, 0x8d, 0x8f, 0x90, 0x9d] else chr(c)
                   for c in name.encode('cp932'))


def config(game, source, config_path=None):
    if game in [6, 7]:
        b = bytearray(56)
        struct.pack_into('<9h', b, 0, 0, 1, 2, 4, -1, -1, -1, -1, 3)
        struct.pack_into('<I', b, 20, 0x102 if game == 6 else 0x70002)
        options, axes = (24, 32) if game == 6 else (28, 24)
        struct.pack_into('<HH', b, axes, 600, 600)
        b[options:options + 8] = bytes([2, 3, 0, 0, 0, 3, 1, 0])
        if game == 6:
            struct.pack_into('<I', b, 52, 1)  # 原版默认的 D3D 硬件贴图混合，不能用全零选项。
            b[30] = 0  # 使用已核对的原版内部时钟分支；D3D 观察器仍强制真正的窗口化。
    else:
        p = config_path or source / f'th{game:02}.cfg'
        b = bytearray(p.read_bytes())
        if game == 8:
            assert len(b) == 60, 'TH08 配置格式不符'
            b[0x1f] = b[0x20] = 0
            b[0x22] = 1
        else:
            assert len(b) == 52, 'TH10 配置格式不符'
            b[0x1d], b[0x1e], b[0x20], b[0x21] = 1, 0, 0, 0
    return b


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('replay', type=Path)
    p.add_argument('--game-dir', type=Path, required=True, help='原版 exe 与 DAT 的只读来源')
    p.add_argument('--run-dir', type=Path, required=True, help='新建的独立运行目录，不能已有数据')
    p.add_argument('--wine-prefix', type=Path, required=True, help='任务自用 Wine prefix，不能用游戏原目录')
    p.add_argument('--prefix-template', type=Path, help='prefix 不存在时从此复制，保留符号链接')
    p.add_argument('--clock-scale', type=int, default=8, choices=range(1, 17))
    p.add_argument('--probe-frames', type=int, default=0, help='仅6/7/8；探针绝不生成完整播放证明')
    p.add_argument('--scene',action='store_true',help='记录已适配的6/10选段弹场，未适配形状拒绝')
    p.add_argument('--start-stage',type=int,default=1,choices=range(1,7),help='原版关卡选择；TH10四面须从三面或更早进入')
    p.add_argument('--stop',help='TH10选段结束，例如4:13400；不声称完整回放')
    p.add_argument('--config',type=Path,help='原目录无配置时使用独立的已知配置来源')
    p.add_argument('--full-scene', action='store_true', help='从开头记录整份录像的逐帧弹场')
    args = p.parse_args()
    if args.full_scene:
        if args.start_stage != 1 or args.stop or args.probe_frames or os.environ.get('NATIVE_CONTROL_RANGE'):
            p.error('全程弹场只接受从一面开始的原样回放')
        args.scene = True
    meta = read(args.replay)
    game = meta['game']
    assert game in [6,10] or args.full_scene or not args.scene,'该作尚未适配原版弹场记录'
    assert game in [6,10] or args.start_stage==1,'本作未适配关卡选择'
    assert game!=10 or args.start_stage!=4,'TH10四面起播有原版bug，须从三面或更早进入'
    assert game==10 or not args.stop,'按计数器结束选段仅支持TH10'
    source = args.game_dir.resolve()
    original = source / f'th{game:02}.exe'
    assert digest(original) == EXE_SHA256[game], '只接受地址表明确核实过的原版程序'
    assert meta['difficulty'] == 3, '本专项对照 Lunatic'
    assert args.probe_frames >= 0 and not (game == 10 and args.probe_frames)
    prefix = args.wine_prefix.resolve()
    assert prefix != source and source not in prefix.parents, '运行状态必须与原文件分开'
    if not prefix.exists():
        assert args.prefix_template and (args.prefix_template / 'system.reg').exists(), '缺少可用的独立 Wine 环境'
        shutil.copytree(args.prefix_template, prefix, symlinks=True)
    assert (prefix / 'system.reg').exists()
    run = args.run_dir.resolve()
    run.mkdir(parents=True, exist_ok=False)
    (run / 'replay').mkdir()
    replay_copy = run / f'replay/th{game}_01.rpy'
    shutil.copy2(args.replay, replay_copy)
    (run / original.name).symlink_to(original)
    assets = [f for f in source.iterdir() if f.name.startswith('紅魔郷') and f.suffix.upper() == '.DAT'] if game == 6 else [source / f'th{game:02}.dat', source / 'thbgm.dat']
    for f in assets:
        assert f.is_file()
        (run / f.name).symlink_to(f)
        if game == 6:
            alias = run / acp_alias(f.name)
            if alias.name != f.name:
                alias.symlink_to(f)
    cfg = config(game, source,args.config)
    cfg_name = '東方紅魔郷.cfg' if game == 6 else f'th{game:02}.cfg'
    (run / cfg_name).write_bytes(cfg)
    if game == 6:
        (run / acp_alias(cfg_name)).write_bytes(cfg)
    cc = shutil.which('i686-w64-mingw32-g++')
    assert cc and shutil.which('wine'), '需要本地 MinGW 32 位工具链与 Wine'
    observer = HERE.parent / 'th10_replay/wine_observer.cpp' if game == 10 else HERE / 'wine_observer.cpp'
    # vector/异常处理可能引入winpthread；全部静态链接运行时，不能依赖运行目录碰巧有DLL。
    common = [cc, '-std=c++17', '-O2', '-static']
    subprocess.run(common + [str(HERE / 'wine_launcher.cpp'), '-o', str(run / 'replay-launcher.exe')], check=True)
    subprocess.run(common + ['-shared', f'-DNATIVE_GAME={game}', str(observer), '-o', str(run / 'observer.dll'),
                            '-ldxguid', '-ldinput8', '-ld3d9' if game == 10 else '-ld3d8', '-luser32', '-lwinmm', '-lws2_32'], check=True)
    env = dict(os.environ, WINEPREFIX=str(prefix), WINEDEBUG='-all',
               WINEDLLOVERRIDES='d3dx9_31=b;mscoree,mshtml,winemenubuilder.exe=')
    # 正常绘制仍在不可见窗口中进行；不要把省略 GPU 绘制的残留画面当截图。
    env.pop('NATIVE_REPLAY_SKIP_DRAW', None)
    env.pop('NATIVE_REPLAY_PROBE_FRAMES', None)
    env['NATIVE_REPLAY_CLOCK_SCALE'] = str(args.clock_scale)
    for option in ('NATIVE_REPLAY_SCENE', 'NATIVE_TH10_SCENE', 'NATIVE_REPLAY_STOP'):
        env.pop(option, None)
    if args.scene:
        env['NATIVE_REPLAY_SCENE'] = env['NATIVE_TH10_SCENE'] = '2' if args.full_scene else '1'
    env['NATIVE_REPLAY_START_STAGE']=str(args.start_stage)
    if args.stop:env['NATIVE_REPLAY_STOP']=args.stop
    if args.probe_frames:
        env['NATIVE_REPLAY_PROBE_FRAMES'] = str(args.probe_frames)
    provenance = dict(game=game, replay_sha256=meta['sha256'], executable_sha256=digest(original),
                      observer_sha256=digest(run / 'observer.dll'), observer_source_sha256=digest(observer),
                      clock_scale=args.clock_scale if game != 10 else 'original replay Ctrl fast-forward',
                      rendering='normal original rendering in hidden window', probe_frames=args.probe_frames,
                      source=str(source), wine_prefix=str(prefix), input_source='original replay manager')
    provenance['observer_sources'] = {f.name: digest(f) for f in [observer, HERE / 'profiles.hpp', HERE / 'game_profile.hpp']}
    if args.scene:
        extra = HERE.parent/'th10_replay/native_scene.hpp' if game == 10 else HERE/'full_field.hpp'
        if game == 6:
            provenance['observer_sources']['native_scene6.hpp'] = digest(HERE/'native_scene6.hpp')
        provenance['observer_sources'][extra.name]=digest(extra)
        if game==10:provenance['observer_sources']['native_control.hpp']=digest(HERE.parent/'th10_replay/native_control.hpp')
    provenance.update(scene=args.scene,full_scene=args.full_scene,start_stage=args.start_stage,stop=args.stop)
    if os.environ.get('NATIVE_CONTROL_RANGE'):
        provenance.update(input_source='任务进程内按帧接收输入；非原录像输入复现',control_range=os.environ['NATIVE_CONTROL_RANGE'])
        provenance['initial_position_request']=os.environ.get('NATIVE_CONTROL_INITIAL_POSITION')
    (run / 'native-run.json').write_text(json.dumps(provenance, ensure_ascii=False, indent=2))
    start = time.monotonic()
    with (run / 'wine-run.log').open('w') as log:
        subprocess.run(['wine', 'replay-launcher.exe', original.name], cwd=run, env=env,
                       stdout=log, stderr=subprocess.STDOUT, check=True, timeout=1800)
    terminal = run / ('native-range-complete.json' if args.stop else 'native-probe.json' if args.probe_frames else 'native-complete.json')
    assert terminal.is_file(), '没有原版正常结束事件；不能当作完整录像'
    assert digest(original) == EXE_SHA256[game] and digest(replay_copy) == meta['sha256']
    provenance['wall_seconds'] = time.monotonic() - start
    (run / 'native-run.json').write_text(json.dumps(provenance, ensure_ascii=False, indent=2))
    print(terminal.read_text())


if __name__ == '__main__':
    main()
