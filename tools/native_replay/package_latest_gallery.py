#!/usr/bin/env python3
"""只打包指定的最后一轮走法；展示数据分块随Git保存，支持file://打开。"""
import argparse
import base64
import gzip
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import zipfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
PAYLOAD = re.compile(r"Uint8Array\.from\(atob\('([A-Za-z0-9+/=]+)'\),c=>c\.charCodeAt\(0\)\)")
CHUNK = 8 * 1024 * 1024
DECODER = r'''
 // 安全区无损差分编码；仅展开当前快照，避免同时创建全部整数数组。
 function decodeRegionSnapshot(regions,s){
  if(regions.encoding!=='rle-uvarint-v1')return s;
  if(regions._last?.[0]===s)return regions._last[1];
  const bytes=regions._binary??=Uint8Array.from(atob(regions.bytes),c=>c.charCodeAt(0));
  let at=s[5];const end=s[6],layers=[];
  function next(){let n=0,k=0,b;do{if(at>=end||k>28)throw Error('安全区编码被截断');b=bytes[at++];n+=(b&127)*2**k;k+=7;}while(b>=128);return n;}
  for(let layer=0;layer<3;layer++){
   const count=next(),runs=[];if(count>s[3]*s[4])throw Error('安全区区间数越界');let previous=0;
   for(let i=0;i<count;i++){const start=previous+next(),size=next();if(size<1||start+size>s[3]*s[4])throw Error('安全区区间越界');runs.push(start,size);previous=start+size;}
   layers.push(runs);
  }
  if(at!==end)throw Error('安全区快照长度不一致');
  const decoded=[...s.slice(0,5),layers];regions._last=[s,decoded];return decoded;
 }
'''


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def uvarints(values):
    """向量化无符号变长编码；游程起点改存相对前一区间末尾的间隔。"""
    values = np.asarray(values, dtype=np.uint32)
    lengths = np.ones(len(values), dtype=np.int64)
    for threshold in [1 << 7, 1 << 14, 1 << 21, 1 << 28]:
        lengths += values >= threshold
    offsets = np.cumsum(lengths) - lengths
    result = np.empty(int(lengths.sum()), dtype=np.uint8)
    for k in range(5):
        chosen = lengths > k
        result[offsets[chosen] + k] = ((values[chosen] >> (7 * k)) & 127) | ((lengths[chosen] > k + 1).astype(np.uint8) * 128)
    return result.tobytes()


def read_varint(data, at, end):
    result = shift = 0
    while True:
        assert at < end and shift <= 28, '安全区编码被截断'
        byte = data[at]
        at += 1
        result += (byte & 127) << shift
        if byte < 128:
            return result, at
        shift += 7


def unpack_snapshot(regions, snapshot, data):
    tick, x0, y0, width, height, at, end = snapshot
    layers = []
    for _ in range(3):
        count, at = read_varint(data, at, end)
        assert count <= width * height
        runs = []
        previous = 0
        for _ in range(count):
            gap, at = read_varint(data, at, end)
            size, at = read_varint(data, at, end)
            start = previous + gap
            assert size > 0 and start + size <= width * height
            runs.extend([start, size])
            previous = start + size
        layers.append(runs)
    assert at == end
    return [tick, x0, y0, width, height, layers]


def pack_regions(regions):
    blob = bytearray()
    snapshots = []
    for snapshot in regions['snapshots']:
        begin = len(blob)
        for runs in snapshot[5]:
            values = np.asarray(runs, dtype=np.uint32).reshape(-1, 2)
            previous = np.r_[np.uint32(0), values[:-1].sum(axis=1, dtype=np.uint32)]
            assert np.all(values[:, 0] >= previous)
            packed = values.copy()
            packed[:, 0] -= previous
            blob.extend(uvarints(np.r_[np.uint32(len(values)), packed.ravel()]))
        item = [*snapshot[:5], begin, len(blob)]
        snapshots.append(item)
        # 逐快照核对全部原始游程，不以抽样代替无损验证。
        assert unpack_snapshot(None, item, blob) == snapshot
    result = {k: v for k, v in regions.items() if k != 'snapshots'}
    result.update(encoding='rle-uvarint-v1', snapshots=snapshots,
                  bytes=base64.b64encode(blob).decode())
    return result


def logical_digest(cards):
    """不依赖JSON排版的展示内容指纹，同时覆盖每层每个安全区区间。"""
    sha = hashlib.sha256()
    for key, card in sorted(cards.items()):
        ordinary = {k: v for k, v in card.items() if k != 'safety_regions'}
        sha.update(json.dumps([key, ordinary], sort_keys=True, ensure_ascii=False, separators=(',', ':')).encode())
        regions = card['safety_regions']
        meta = {k: v for k, v in regions.items() if k not in ['snapshots', 'bytes', 'encoding']}
        sha.update(json.dumps(meta, sort_keys=True, separators=(',', ':')).encode())
        packed = base64.b64decode(regions['bytes']) if 'encoding' in regions else None
        for item in regions['snapshots']:
            snapshot = unpack_snapshot(regions, item, packed) if packed is not None else item
            sha.update(struct.pack('<5d', *snapshot[:5]))
            for runs in snapshot[5]:
                sha.update(struct.pack('<I', len(runs)))
                sha.update(np.asarray(runs, dtype='<u4').tobytes())
    return sha.hexdigest()


def build(source, out, summary):
    manifest = json.loads((source / 'manifest.json').read_text())
    assert len(manifest['rows']) == 10 and manifest['kernel_sha256'] == summary['kernel_sha256']
    assert not out.exists(), '请先保存或移走已有交付目录，不能混入旧文件'
    out.mkdir(parents=True)
    rows = []
    for original in manifest['rows']:
        filename = original['file']
        assert Path(filename).name == filename
        src = source / filename
        assert digest(src) == original['sha256']
        html = src.read_text()
        match = PAYLOAD.search(html)
        assert match and len(PAYLOAD.findall(html)) == 1
        data = json.loads(gzip.decompress(base64.b64decode(match[1])))
        cards = data['cards']
        assert all(c['kernel_sha256'] == manifest['kernel_sha256'] for c in cards.values())
        content_sha = logical_digest(cards)
        for card in cards.values():
            card['safety_regions'] = pack_regions(card['safety_regions'])
        assert logical_digest(cards) == content_sha
        packed = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode(), compresslevel=6, mtime=0)
        payload_sha = hashlib.sha256(packed).hexdigest()
        text = base64.b64encode(packed).decode()
        slug = Path(filename).stem
        folder = out / 'data' / slug
        folder.mkdir(parents=True)
        scripts = ["<script>window.__REFUGE_PACKED_PARTS__=[];</script>"]
        assets = []
        for number, offset in enumerate(range(0, len(text), CHUNK)):
            # 路线内容变化时使用新文件名，避免静态服务或浏览器复用上一轮缓存。
            asset = folder / f'{payload_sha[:16]}-{number:03}.js'
            asset.write_text("window.__REFUGE_PACKED_PARTS__.push('" + text[offset:offset + CHUNK] + "');\n")
            relative = asset.relative_to(out).as_posix()
            scripts.append('<script src="' + relative + '"></script>')
            assets.append(dict(file=relative, bytes=asset.stat().st_size, sha256=digest(asset)))
        html = html[:match.start(1)-1] + "window.__REFUGE_PACKED_PARTS__.join('')" + html[match.end(1)+1:]
        anchor = '<script>\n(async()=>{'
        assert anchor in html
        html = html.replace(anchor, '\n'.join(scripts) + '\n' + anchor, 1)
        anchor = ' function decodeBodies(card){'
        assert anchor in html
        html = html.replace(anchor, DECODER + anchor, 1)
        anchor = 'const [tick,x0,y0,w,h,layers]=snapshot'
        assert anchor in html
        html = html.replace(anchor, 'const [tick,x0,y0,w,h,layers]=decodeRegionSnapshot(regions,snapshot)', 1)
        html = html.replace('数据与原贴图已内嵌，可保存本页离线查看。', '数据与原贴图在同目录data文件夹；请保留整个文件夹离线查看。')
        target = out / filename
        target.write_text(html)
        rows.append(dict(file=filename, title=original['title'], bytes=target.stat().st_size,
                         sha256=digest(target), source_html_sha256=original['sha256'],
                         logical_data_sha256=content_sha, payload_sha256=payload_sha,
                         assets=assets))
        print(filename, '压缩展示数据', round(len(packed) / 1024**2, 2), 'MiB', flush=True)
    index = (source / 'index.html').read_text()
    index = index.replace('<a href="../../index.html">全部记录入口</a>', '<a href="README.zh-CN.txt">离线查看说明</a>')
    assert '../../' not in index
    (out / 'index.html').write_text(index)
    portable = {k: summary[k] for k in ['schema', 'kernel_sha256', 'source_fingerprint', 'seed_base', 'start_area', 'start_areas', 'prediction', 'score_formula', 'human_difficulty_calibration_passed', 'validation', 'scores', 'native']}
    (out / 'results.json').write_text(json.dumps(portable, ensure_ascii=False, indent=2) + '\n')
    shutil.copy2(ROOT / 'tools/threat_v2/WEIGHTED_REGIONS.zh-CN.md', out / 'METHOD.zh-CN.md')
    (out / 'README.zh-CN.txt').write_text('最后一轮走法交互图\n\n保持完整目录结构，用浏览器打开index.html。data目录保存全部走位、弹场、贴图与分级安全区；不需要原作、游戏安装目录或本地临时数据。\n也可把整个目录交给任意静态HTTP服务，入口仍是index.html。\n\n七张移植宿主完整时限，另含神德、无双、荷取三条原版闭环。只包含内核' + summary['kernel_sha256'] + '的最后一轮记录，不包含历史版本。\n\n安全区为原求解器导出的15/60/120帧预测，压缩不改变区间；评分仍有未校准项，详见results.json。\n')
    (out / '.nojekyll').touch()
    files = [dict(file=p.relative_to(out).as_posix(), bytes=p.stat().st_size, sha256=digest(p))
             for p in sorted(out.rglob('*')) if p.is_file()]
    release = dict(schema=1, kernel_sha256=summary['kernel_sha256'], source_delivery_sha256=manifest['delivery_sha256'],
                   scope='latest_only', cards=7, runs=10, acceleration_assumed=0,
                   storage='全部展示数据与原贴图随data/*.js分块保存；file://和静态HTTP使用同一份数据',
                   scores=manifest['scores'], rows=rows, files=files, total_bytes=sum(f['bytes'] for f in files))
    (out / 'manifest.json').write_text(json.dumps(release, ensure_ascii=False, indent=2) + '\n')
    verify(out)


def verify(out):
    manifest = json.loads((out / 'manifest.json').read_text())
    expected = {item['file'] for item in manifest['files']} | {'manifest.json'}
    assert expected == {p.relative_to(out).as_posix() for p in out.rglob('*') if p.is_file()}
    for item in manifest['files']:
        p = out / item['file']
        assert p.stat().st_size == item['bytes'] and digest(p) == item['sha256'], p
    for row in manifest['rows']:
        text = ''.join((out / a['file']).read_text().split("push('", 1)[1].split("');", 1)[0] for a in row['assets'])
        packed = base64.b64decode(text, validate=True)
        assert hashlib.sha256(packed).hexdigest() == row['payload_sha256']
        data = json.loads(gzip.decompress(packed))
        assert logical_digest(data['cards']) == row['logical_data_sha256']
        assert all(c['kernel_sha256'] == manifest['kernel_sha256'] for c in data['cards'].values())
        print('数据完整性通过', row['file'], flush=True)
    for path in out.glob('*.html'):
        html = path.read_text()
        assert not re.search(r'<(?:script|link)[^>]+(?:src|href)=["\']https?:', html, re.I)
        for ref in re.findall(r'(?:src|href)="([^"]+)"', html):
            if ref.startswith(('#', 'https://', 'http://', 'data:')):
                continue
            assert (out / ref.split('#')[0]).is_file(), (path, ref)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path)
    p.add_argument('--summary', type=Path, default=Path(__file__).with_name('direct_room_regions_20261211.json'))
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--zip', type=Path)
    p.add_argument('--verify-only', action='store_true')
    a = p.parse_args()
    if a.verify_only:
        verify(a.out)
        return
    assert a.source
    build(a.source, a.out, json.loads(a.summary.read_text()))
    if a.zip:
        a.zip.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(a.zip, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
            for path in sorted(a.out.rglob('*')):
                if path.is_file():
                    z.write(path, Path('refuge-routes-latest') / path.relative_to(a.out))
        with zipfile.ZipFile(a.zip) as z:
            assert z.testzip() is None
        a.zip.with_suffix(a.zip.suffix + '.sha256').write_text(digest(a.zip) + '  ' + a.zip.name + '\n')
        print('打包完成', a.zip, a.zip.stat().st_size, '字节', flush=True)


if __name__ == '__main__':
    main()
