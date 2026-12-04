#!/usr/bin/env python3
"""只读导出Le04副事件底框与音效；词条文字在运行时绘制，不导出文字图片。"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import struct
import subprocess
import wave

ROOT = Path(__file__).resolve().parents[1]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def louder_wav(data):
    # 调用音量已是1；离线增益约6dB并使用峰值限幅，保留采样率、声道、长度与起音时点。
    with wave.open(io.BytesIO(data), 'rb') as source:
        params = source.getparams()
        assert params.sampwidth == 2 and params.comptype == 'NONE'
        pcm = source.readframes(params.nframes)
    result = subprocess.run([
        'ffmpeg', '-v', 'error', '-f', 's16le', '-ar', str(params.framerate),
        '-ac', str(params.nchannels), '-i', 'pipe:0',
        '-af', 'volume=2,alimiter=limit=0.98:level=0:latency=1',
        '-f', 's16le', '-c:a', 'pcm_s16le', 'pipe:1',
    ], input=pcm, capture_output=True, check=True).stdout
    assert len(result) == len(pcm), '增益处理不能改变音效长度'
    output = io.BytesIO()
    with wave.open(output, 'wb') as target:
        target.setparams(params)
        target.writeframes(result)
    return output.getvalue()


class Archive:
    """该发行包的DXA6目录。只取未压缩的四段原始WAV，不解包游戏其他内容。"""
    def __init__(self, path):
        self.path = path
        with path.open('rb') as f:
            raw = f.read(48)
            # DXA6的两个64位地址高位为零，首个数据地址为48；由头部恢复12字节异或流。
            self.key = raw[12:16] + raw[28:32] + raw[20:24]
            magic, version, size, self.start, tail, self.files, self.dirs, codepage = struct.unpack('<HHI5Q', self.decode(raw))
            assert magic == 0x5844 and version == 6 and self.start == 48
            assert tail + size == path.stat().st_size
            f.seek(tail)
            self.table = self.decode(f.read(size))
        self.encoding = f'cp{codepage}'
        self.entries = {}
        self.walk(0, '')

    def decode(self, data, phase=0):
        return bytes(v ^ self.key[(phase + i) % 12] for i, v in enumerate(data))

    def walk(self, address, prefix):
        _, _, count, first = struct.unpack_from('<4Q', self.table, self.dirs + address)
        for i in range(count):
            row = struct.unpack_from('<8Q', self.table, self.files + first + i * 64)
            offset = row[0] + 4 + struct.unpack_from('<H', self.table, row[0])[0] * 4
            name = self.table[offset:self.table.index(b'\0', offset)].decode(self.encoding)
            path = prefix + name
            if row[1] & 16:
                self.walk(row[5], path + '/')
            else:
                self.entries[path] = row

    def read(self, name):
        row = self.entries[name]
        assert row[7] == 0xffffffffffffffff, f'仅支持本次原始未压缩素材：{name}'
        with self.path.open('rb') as f:
            f.seek(self.start + row[5])
            data = self.decode(f.read(row[6]), row[6])
        assert len(data) == row[6]
        return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', required=True, type=Path, help='Le04.exe所在目录，保持只读')
    parser.add_argument('--output', type=Path, default=ROOT / 'Resources/UI/le04_tags')
    args = parser.parse_args()
    source, output = args.source.resolve(), args.output.resolve()
    assert source != output and source not in output.parents
    output.mkdir(parents=True, exist_ok=True)
    records = []

    def write(name, data, origin, **extra):
        (output / name).write_bytes(data)
        records.append({'file': name, 'source': origin, 'sha256': sha(data), **extra})

    for i in range(3):
        name = f'sub_event_waku_{i:02d}.png'
        write(name, (source / 'text_img/cell_eff' / name).read_bytes(), 'text_img/cell_eff/' + name)
    archive = Archive(source / 'dat.led')
    for i in range(4):
        name = f'sub_event_{i:02d}.wav'
        data = archive.read('se/' + name)
        assert data[:4] == b'RIFF'
        write(name, louder_wav(data), 'dat.led/se/' + name,
              source_sha256=sha(data), gain=2, peak_limit=0.98)
    manifest = {
        'source': str(source), 'version': 'Le04 1.20f CN',
        'exe_sha256': sha((source / 'Le04.exe').read_bytes()),
        'archive_sha256': sha((source / 'dat.led').read_bytes()),
        'files': records,
        'note': '复制3张底框；4段原始WAV增加约6dB增益并限幅至0.98，补偿限幅延迟且保留长度。不复制词条文字图片，原始目录只读。',
    }
    (output / 'sources.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    print(f'已导出3种原版底框和4段增益音效：{output}')


if __name__ == '__main__':
    main()
