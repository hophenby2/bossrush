"""烘焙雪莲华 fanse_dam 材质：反转RGB，保留Alpha；不修改源弹图。"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]


def export(root=ROOT):
    source = root/'Resources/th38/bullet.png'
    image = Image.open(source).convert('RGBA')
    channels = image.split()
    inverse = Image.merge('RGBA', (*[c.point([255-v for v in range(256)])
                                    for c in channels[:3]], channels[3]))
    target = source.with_name('bullet_inverse.png')
    inverse.save(target, optimize=True)
    evidence = {
        'source': 'THasl_Data/resources.assets: xuelianhua/texiao/fanse_dam',
        'shader': 'Custom/fanse_dam', 'shader_path_id': 1771,
        'pixel_shader': 'sample r0; mad o0, r0, (-1,-1,-1,1), (1,1,1,0)',
        'rgb': '1 - texture.rgb', 'alpha': 'texture.a',
        'vertex_color': False, 'blend': ['SrcAlpha', 'OneMinusSrcAlpha'],
        'atlas': source.relative_to(root).as_posix(),
        'atlas_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
        'inverse': target.relative_to(root).as_posix(),
        'inverse_rgba_sha256': hashlib.sha256(inverse.tobytes()).hexdigest(),
    }
    (root/'mod/GAME/th38/bullet_inverse_sources.json').write_text(
        json.dumps(evidence, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    return evidence


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    print(json.dumps(export(parser.parse_args().root), ensure_ascii=False))
