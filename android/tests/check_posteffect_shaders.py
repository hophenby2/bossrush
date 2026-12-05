#!/usr/bin/env python3
"""使用Vulkan/SPIR-V规则编译实际打包后的后处理shader，覆盖附加纹理绑定。"""
from pathlib import Path
import argparse
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from build import prepare_posteffect_shaders, prepare_shaders


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--glslc', required=True, type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='bossrush-shaders-') as temporary:
        target = Path(temporary) / 'shaders'
        shutil.copytree(ROOT / 'shaders', target)
        prepare_posteffect_shaders(target)
        prepare_shaders(target)
        sources = sorted(target.glob('*.frag')) + [target / 'common.vert']
        for source in sources:
            source.write_text('#version 450\n' + source.read_text(encoding='utf-8'), encoding='utf-8')
            subprocess.run([str(args.glslc), '--target-env=vulkan1.2', str(source),
                            '-o', str(source.with_suffix('.spv'))], check=True, capture_output=True)
        print(f'{len(sources)}个打包后shader通过Vulkan/SPIR-V编译（含词条底图与文字双纹理）')


if __name__ == '__main__':
    main()
