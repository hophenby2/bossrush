#!/usr/bin/env python3
"""校验用户提供的 PBG 包，导入原始脚本、逐像素贴图和声音。"""
import argparse
import hashlib
import importlib.util
import io
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('pbg_archive', ROOT / 'native/ssg/upstream/tools/extract_enemy_dat.py')
archive = importlib.util.module_from_spec(spec)
spec.loader.exec_module(archive)

def main():
    p = argparse.ArgumentParser()
    p.add_argument('package', type=Path)
    a = p.parse_args()
    target = ROOT / 'Resources/SSG'
    target.mkdir(parents=True, exist_ok=True)
    records, images = [], []
    for name in ('ENEMY.DAT', 'GRAPH.DAT', 'MUSIC.DAT', 'SOUND.DAT'):
        source = a.package / name
        raw = source.read_bytes()
        entries = archive.unpack_archive(raw)
        rec = {'archive': name, 'sha256': hashlib.sha256(raw).hexdigest(), 'entries': []}
        for i, (data, info) in enumerate(entries):
            if name == 'ENEMY.DAT':
                path = f'data/{i:02d}.bin'
                (target / 'data').mkdir(exist_ok=True)
                (target / path).write_bytes(data)
            elif name == 'GRAPH.DAT':
                path = f'graph/{i:02d}.png'
                image = Image.open(io.BytesIO(data))
                if image.mode != 'P':
                    raise ValueError(f'原始贴图不是索引色：{i}')
                key = image.getpixel((0, 0))
                rgba = image.convert('RGBA')
                rgba.putalpha(Image.frombytes('L', image.size, bytes(0 if x == key else 255 for x in image.tobytes())))
                (target / 'graph').mkdir(exist_ok=True)
                rgba.save(target / path)
                info['size'] = list(image.size)
                info['transparent_index'] = key
                info['rgba_sha256'] = hashlib.sha256(rgba.tobytes()).hexdigest()
                images.append('Resources/SSG/' + path)
            elif name == 'SOUND.DAT':
                path = f'sound/{i:02d}.wav'
                if not data.startswith(b'RIFF'):
                    raise ValueError(f'非 WAV 音效：{i}')
                (target / 'sound').mkdir(exist_ok=True)
                (target / path).write_bytes(data)
            else:
                path = f'music/{i:02d}.mid'
                if not data.startswith(b'MThd'):
                    raise ValueError(f'非 MIDI 乐曲：{i}')
                (target / 'music').mkdir(exist_ok=True)
                (target / path).write_bytes(data)
            info.update({'path': path, 'sha256': hashlib.sha256(data).hexdigest()})
            rec['entries'].append(info)
        records.append(rec)
    (ROOT / 'tools/ssg-tests/assets_manifest.json').write_text(json.dumps(records, ensure_ascii=False, indent=2) + '\n')
    core = ROOT / 'android/core_images.json'
    existing = json.loads(core.read_text())
    core.write_text(json.dumps(sorted(set(existing + images)), ensure_ascii=False, indent=2) + '\n')
    print('已校验并导入：' + ', '.join(f"{r['archive']} {len(r['entries'])} 项" for r in records))

if __name__ == '__main__':
    main()
