#!/usr/bin/env python3
"""将科技树正式 SVG 源栅格化为透明 PNG；支持圆框和灯泡所用的圆、圆弧、矩形及折线。"""
import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[1] / 'Resources/UI/tech_tree'
SCALE = 4


def render(path):
    svg = ET.parse(path).getroot()
    size = int(svg.attrib['width'])
    image = Image.new('RGBA', (size * SCALE, size * SCALE))
    for element in svg:
        a = element.attrib
        opacity = float(a.get('opacity', 1))
        width = float(a.get('stroke-width', 0))

        def color(key):
            value = a.get(key, 'none')
            if value == 'none':
                return None
            rgb = ImageColor.getrgb(value)
            return (*rgb, round(255 * opacity * float(a.get(key + '-opacity', 1))))

        layer = Image.new('RGBA', image.size)
        draw = ImageDraw.Draw(layer)
        kind = element.tag.rsplit('}', 1)[-1]
        if kind == 'circle':
            x, y, r = (float(a[k]) for k in ('cx', 'cy', 'r'))
            r += width / 2
            box = tuple(v * SCALE for v in (x-r, y-r, x+r, y+r))
            draw.ellipse(box, fill=color('fill'), outline=color('stroke'), width=max(1, round(width * SCALE)))
        elif kind == 'rect':
            x, y, w, h = (float(a[k]) for k in ('x', 'y', 'width', 'height'))
            box = tuple(v * SCALE for v in (x, y, x+w, y+h))
            draw.rounded_rectangle(box, radius=float(a.get('rx', 0)) * SCALE,
                                   fill=color('fill'), outline=color('stroke'), width=max(1, round(width * SCALE)))
        elif kind == 'polyline':
            values = list(map(float, re.findall(r'-?\d+(?:\.\d+)?', a['points'])))
            points = [(values[i] * SCALE, values[i+1] * SCALE) for i in range(0, len(values), 2)]
            draw.line(points, fill=color('stroke'), width=max(1, round(width * SCALE)), joint='curve')
        elif kind == 'path':
            values = list(map(float, re.findall(r'-?\d+(?:\.\d+)?', a['d'])))
            assert len(values) == 9 and values[2] == values[3] and values[4:7] == [0, 0, 1], path
            x1, y1, r, _, _, _, _, x2, y2 = values
            start = math.degrees(math.atan2(y1-256, x1-256))
            stop = math.degrees(math.atan2(y2-256, x2-256))
            stop = start + (stop-start) % 360
            r += width / 2
            box = tuple(v * SCALE for v in (256-r, 256-r, 256+r, 256+r))
            draw.arc(box, start, stop, fill=color('stroke'), width=max(1, round(width * SCALE)))
        else:
            raise ValueError(f'未支持的 SVG 图元：{kind}')
        image = Image.alpha_composite(image, layer)
    image.resize((size, size), Image.Resampling.LANCZOS).save(path.with_suffix('.png'))


if __name__ == '__main__':
    for name in ('frame_small', 'frame_big', 'bulb'):
        render(ROOT / (name + '.svg'))
