#!/usr/bin/env python3
"""编译正式节点索引的对照夹具；不依赖玩家数据，不代替安卓运行。"""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[2]
with tempfile.TemporaryDirectory(prefix='bossrush-object-iteration-') as folder:
    output=Path(folder)/'check'
    subprocess.run([shutil.which('clang++') or 'c++','-std=c++17','-O2','-Wall','-Wextra',
        '-I',str(ROOT/'android/native'),str(Path(__file__).with_name('object_iteration_fixture.cpp')),
        '-o',str(output)],check=True)
    subprocess.run([str(output)],check=True)
