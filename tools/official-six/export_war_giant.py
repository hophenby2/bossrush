#!/usr/bin/env python3
"""为PC98索引画面导出战记所用ball_huge6的原64像素加算贡献。"""
import hashlib
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
source = ROOT / 'THlib/bullet/img/v3_10/bullet_ball_huge.png'
# LoadImageGroup16: floor((COLOR.BLUE-1)*4*2/16) == 2。
image = Image.open(source).convert('RGBA').crop((128, 0, 192, 64))
rows = []
for y in range(64):
    values = []
    for x in range(64):
        r, g, b, a = image.getpixel((x, y))
        rgb = [round(c * a / 255) for c in (r, g, b)]
        value = rgb[0] + rgb[1] * 256 + rgb[2] * 65536
        if value:
            values.append(f'[{x}]={value}')
    rows.append('{' + ','.join(values) + '}')
target = ROOT / 'mod/GAME/original/pc98/rogue_giant.lua'
target.write_text('-- 自动生成；tools/official-six/export_war_giant.py\n-- PNG SHA256: '
                  + hashlib.sha256(source.read_bytes()).hexdigest() + '\nreturn{\n'
                  + ',\n'.join(rows) + '\n}\n')
