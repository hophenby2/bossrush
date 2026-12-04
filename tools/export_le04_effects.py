#!/usr/bin/env python3
"""只读导出Le04词条效果的原图和声音，不改像素、采样或原作目录。"""
import argparse
import hashlib
import json
from pathlib import Path
from export_le04_tags import Archive

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--output', type=Path, default=ROOT/'Resources/UI/le04_effects')
    args = parser.parse_args()
    data = (args.source/'Le04.exe').read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    assert digest == json.loads((ROOT/'Resources/UI/le04_tags/sources.json').read_text())['exe_sha256']
    archive = Archive(args.source/'dat.led')
    args.output.mkdir(parents=True, exist_ok=True)
    records = []
    for origin, name in [('img/bullet/b018.png', 'support_laser.png'),
                         ('img/eff/low_visibility.png', 'low_visibility.png'),
                         ('img/eff/bom_seal.png', 'bom_seal.png'),
                         ('se/bom_get.wav', 'bomb_ready.wav'), ('se/seal_00.wav', 'bomb_seal.wav'),
                         ('se/laser_2.wav', 'support_warning.wav'), ('se/laser_3.wav', 'support_fire.wav')]:
        content = archive.read(origin)
        (args.output/name).write_bytes(content)
        records.append({'file': name, 'source': 'dat.led/'+origin,
                        'sha256': hashlib.sha256(content).hexdigest()})
    manifest = {'version': 'Le04 1.20f CN', 'source': str(args.source), 'source_exe_sha256': digest,
                'functions': {'laser_slices': '0x60fb3b (8列，15×380)',
                              'laser_texture': '0x5a352b (默认直线激光b018)',
                              'sound_slots': '0x41f69c / 0x41f6ab (laser_2 / laser_3)',
                              'bomb_seal_texture': '0x408e33 / 0x4130e4 (type82，50×320透明笼子)'},
                'files': records, 'note': '原目录只读；完整原图与原始WAV；不依赖本机原作目录。'}
    (args.output/'sources.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n')
    print('已导出援护激光、视野遮罩、Bomb笼子原图与声音')


if __name__ == '__main__': main()
