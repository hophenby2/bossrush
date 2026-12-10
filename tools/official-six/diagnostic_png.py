"""无损压缩已结束条目的原生诊断截图，保留全部 RGBA 像素。"""
from __future__ import annotations
import hashlib
import io
import os
from pathlib import Path
import struct
from PIL import Image


def compact(path: Path):
    """核对两份图像的解码像素后，原子替换较小的 PNG。"""
    raw = path.read_bytes()
    with Image.open(io.BytesIO(raw)) as source:
        rgba = source.convert('RGBA')
        pixels = rgba.tobytes()
        size = rgba.size
    stream = io.BytesIO()
    output = rgba.convert('RGB') if rgba.getextrema()[3] == (255, 255) else rgba
    output.save(stream, format='PNG', optimize=True, compress_level=9)
    packed = stream.getvalue()
    with Image.open(io.BytesIO(packed)) as check:
        if check.size != size or check.convert('RGBA').tobytes() != pixels:
            raise ValueError('Diagnostic PNG compression changed pixels: ' + str(path))
    replaced = len(packed) < len(raw)
    if replaced:
        temp = path.with_name(path.name + '.compact-tmp')
        try:
            temp.write_bytes(packed)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)
    return {'path': str(path), 'before_bytes': len(raw),
            'after_bytes': len(packed) if replaced else len(raw),
            'before_sha256': hashlib.sha256(raw).hexdigest(),
            'after_sha256': hashlib.sha256(packed if replaced else raw).hexdigest(),
            'rgba_sha256': hashlib.sha256(struct.pack('<II', *size) + pixels).hexdigest()}
