"""从 Xbox 360 光盘的 SD 图形包导出五面关底使用的图片与只读表。"""
import argparse
import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
VOLUME = 0xFD90000


def read_disc(stream, wanted):
    def read(pos, size):
        stream.seek(VOLUME + pos)
        return stream.read(size)

    if read(65536, 20) != b"MICROSOFT*XBOX*MEDIA":
        raise ValueError("找不到此版本的 XDVDFS 文件系统")
    sector, size = struct.unpack("<II", read(65556, 8))
    for part in wanted.split("/"):
        directory = read(sector * 2048, size)
        todo, visited = [0], set()
        while todo:
            p = todo.pop()
            if p in visited:
                raise ValueError("光盘目录循环引用")
            visited.add(p)
            left, right, sector, size, _, n = struct.unpack_from("<HHIIBB", directory, p)
            if directory[p+14:p+14+n] == part.encode("ascii"):
                break
            todo.extend(i * 4 for i in (left, right) if i)
        else:
            raise ValueError(wanted)
    return read(sector * 2048, size)


def decode(block):
    size, tokens, pos = struct.unpack_from(">III", block)
    buf = bytearray()
    for j in range(tokens):
        if block[12 + (j >> 3)] & (128 >> (j & 7)):
            pair = struct.unpack_from(">H", block, pos)[0]
            pos += 2
            d, n = pair >> 5, (pair & 31) + 3
            if not 0 < d <= len(buf):
                raise ValueError("无效的 LZ 回指")
            start = len(buf) - d
            if d >= n:
                buf.extend(buf[start:start+n])
            else:
                buf.extend((buf[start:] * ((n+d-1)//d))[:n])
        else:
            buf.append(block[pos])
            pos += 1
    if len(buf) != size or pos != len(block) or size != 131092:
        raise ValueError("SD 纹理页长度不匹配")
    pixels = np.frombuffer(buf, dtype=">u2", offset=16, count=65536).reshape(256, 256)
    channels = [((pixels >> shift) & 31) * 255 // 31 for shift in (10, 5, 0)]
    rgba = np.stack(channels + [(pixels >> 15) * 255], axis=2)
    return Image.fromarray(np.rot90(rgba.astype("uint8")))


def vector(values):
    return "{" + ",".join(map(str, values)) + "}"


def export(iso):
    src = json.loads((HERE / "source.json").read_text("utf8"))
    with iso.open("rb") as stream:
        for key in ("module", "image"):
            data = read_disc(stream, src[key])
            if hashlib.sha256(data).hexdigest() != src[key + "_sha256"]:
                raise ValueError("来源版本不匹配 " + src[key])
    out = ROOT / "Resources/futari15"
    out.mkdir(parents=True, exist_ok=True)
    pages = {}
    atlas = Image.new("RGBA", (2048, 2048))
    x = y = 1
    row = 0
    code = ["-- tools/futari15/export.py 从 Xbox 360 版只读表和 cg_v154.bin 生成。", "return {"]
    for key in ("sine", "near", "eye", "joint", "arm"):
        code.append(key + "=" + vector(src[key]) + ",")
    code.append("layouts={")
    for parts in src["layouts"]:
        code.append("{")
        for site, part in parts.items():
            code.append("    " + vector([int(site, 16), *part]) + ",")
        code.append("},")
    code += ["},", "poses={"]
    for name, frames in src["poses"].items():
        key = name if name.startswith("rider") else "[0x" + name + "]"
        code.append("    " + key + "={" + ",".join(map(vector, frames)) + "},")
    code += ["},", "sprites={"]
    for name, (page, u, v, w, h) in sorted(src["sprites"].items(), key=lambda it: -it[1][4]):
        if page not in pages:
            index, fmt, size, offset = struct.unpack_from("<HH", data, 16+12*page) + struct.unpack_from(">II", data, 20+12*page)
            if index != page or fmt != 2:
                raise ValueError("纹理页索引或格式不匹配")
            pages[page] = decode(data[offset:offset+size])
        if x + w >= atlas.width:
            x, y, row = 1, y+row+2, 0
        if u+w > 256 or v+h > 256 or y+h >= atlas.height:
            raise ValueError("贴图边界错误 " + name)
        atlas.paste(pages[page].crop((u, v, u+w, v+h)), (x, y))
        code.append("    [" + name + "]=" + vector([x, y, w, h]) + ",")
        row, x = max(row, h), x+w+2
    code += ["}", "}", ""]
    atlas.crop((0, 0, atlas.width, y+row+1)).save(out / "ultra.png")
    (ROOT / "mod/GAME/futari15/tables.lua").write_bytes("\n".join(code).encode("utf8"))
    print(len(pages), "页，", len(src["sprites"]), "张图片")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("iso", type=Path)
    export(parser.parse_args().iso)
