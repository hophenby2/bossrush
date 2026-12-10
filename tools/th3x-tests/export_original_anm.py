"""导出原作 ANM 精灵、指令和像素；不重绘、不缩放原始图像。"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import shutil
import struct
import subprocess
import sys
import zlib

ROOT = Path(__file__).resolve().parents[2]

def run(args, cwd=None):
    p = subprocess.run([str(a) for a in args], cwd=cwd, capture_output=True)
    if p.returncode:
        raise RuntimeError(p.stderr.decode('utf-8', 'replace'))
    return p.stdout.decode('utf-8', 'replace')

def tool(directory, name):
    """沿用 Windows 工具目录，也接受 macOS/Linux 原生 thtk。"""
    for filename in (name + '.exe', name):
        path = directory / filename
        if path.is_file(): return path
    raise FileNotFoundError(f'{directory}: 缺少 {name} 或 {name}.exe')

def png(target, width, height, rgba):
    def chunk(name, data):
        return struct.pack('>I', len(data)) + name + data + struct.pack('>I', zlib.crc32(name + data) & 0xffffffff)
    stride = width * 4
    rows = b''.join(b'\0' + rgba[y*stride:(y+1)*stride] for y in range(height))
    target.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0))
                       + chunk(b'IDAT', zlib.compress(rows, 9)) + chunk(b'IEND', b''))

def read_png(source):
    raw = source.read_bytes(); pos = 8; packed = b''; palette = None; trans = b''
    while pos < len(raw):
        n, = struct.unpack_from('>I', raw, pos); tag = raw[pos+4:pos+8]; data = raw[pos+8:pos+8+n]; pos += n+12
        if tag == b'IHDR': width, height, bits, color, _, _, interlace = struct.unpack('>IIBBBBB', data)
        elif tag == b'IDAT': packed += data
        elif tag == b'PLTE': palette = [data[i:i+3] for i in range(0, len(data), 3)]
        elif tag == b'tRNS': trans = data
    assert bits in (1, 2, 4, 8) and interlace == 0, (source, bits, interlace)
    channels = {0:1, 2:3, 3:1, 4:2, 6:4}[color]; stride = (width * channels * bits + 7)//8
    bpp = max(1, (channels * bits + 7)//8)
    packed = zlib.decompress(packed); previous = bytearray(stride); pixels = bytearray()
    def paeth(a, b, c):
        p = a+b-c; da, db, dc = abs(p-a), abs(p-b), abs(p-c)
        return a if da <= db and da <= dc else b if db <= dc else c
    for y in range(height):
        off = y*(stride+1); filt = packed[off]; row = bytearray(packed[off+1:off+1+stride])
        for i in range(stride):
            a = row[i-bpp] if i >= bpp else 0; b = previous[i]; c = previous[i-bpp] if i >= bpp else 0
            row[i] = (row[i] + (0 if filt == 0 else a if filt == 1 else b if filt == 2 else (a+b)//2 if filt == 3 else paeth(a,b,c))) & 255
        for x in range(width):
            p = row[x*channels:(x+1)*channels] if bits == 8 else [(row[x*bits//8] >> (8-bits-x*bits%8)) & ((1<<bits)-1)]
            if color == 6: pixels.extend(p)
            elif color == 2: pixels.extend((*p, 255))
            elif color == 3: pixels.extend((*palette[p[0]], trans[p[0]] if p[0] < len(trans) else 255))
            elif color == 0:
                gray = p[0]*255//((1<<bits)-1)
                pixels.extend((gray, gray, gray, 255))
            elif color == 4: pixels.extend((p[0], p[0], p[0], p[1]))
        previous = row
    return width, height, pixels

def convert(source, target, width, height, fmt, key=None, alpha=None):
    raw = source.read_bytes()
    if raw.startswith(b'\x89PNG'):
        if alpha:
            width, height, rgba = read_png(source)
            aw, ah, pixels = read_png(alpha)
            assert (aw, ah) == (width, height)
            rgba[3::4] = pixels[0::4]
            png(target, width, height, rgba)
        else: shutil.copyfile(source, target)
        return
    if raw.startswith(b'BM'):
        # 红魔乡的 ANM 引用外置 BMP；调色板也取自原文件。
        off, = struct.unpack_from('<I', raw, 10)
        bw, bh, _, bits = struct.unpack_from('<iiHH', raw, 18)
        assert bw == width and abs(bh) == height and bits in (8, 24, 32)
        stride = ((width * bits + 31) // 32) * 4
        rgba = bytearray()
        for y in range(height):
            row = off + (height - 1 - y if bh > 0 else y) * stride
            for x in range(width):
                if bits == 8:
                    pos = 54 + raw[row + x] * 4
                else:
                    pos = row + x * (bits // 8)
                b, g, r = raw[pos:pos+3]
                rgba.extend((r, g, b, 0 if (r<<16 | g<<8 | b) == (key or 0) else 255))
    elif fmt == 1:
        assert len(raw) == width * height * 4, (source, len(raw), width, height)
        rgba = bytearray(raw)
        rgba[0::4], rgba[2::4] = raw[2::4], raw[0::4]
    elif fmt in (3, 5):
        stride = (width * 2 + 3)//4*4
        if len(raw) == stride*height and stride != width*2:
            raw = b''.join(raw[y*stride:y*stride+width*2] for y in range(height))
        assert len(raw) == width * height * 2, (source, len(raw), width, height, fmt)
        rgba = bytearray()
        for (p,) in struct.iter_unpack('<H', raw):
            if fmt == 5:
                rgba.extend(((p>>8 & 15)*17, (p>>4 & 15)*17, (p & 15)*17, (p>>12)*17))
            else:
                rgba.extend(((p>>11)*255//31, (p>>5 & 63)*255//63, (p & 31)*255//31, 255))
    elif fmt == 7:
        assert len(raw) == width * height
        rgba = bytearray(v for p in raw for v in (255, 255, 255, p))
    else:
        raise ValueError((source, fmt))
    png(target, width, height, rgba)

def lua(v):
    if v is None: return 'nil'
    if isinstance(v, bool): return str(v).lower()
    if isinstance(v, (float, int)): return repr(v)
    if isinstance(v, str): return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list): return '{' + ','.join(lua(x) for x in v) + '}'
    return '{' + ','.join('[' + lua(k) + ']=' + lua(x) for k, x in v.items()) + '}'

def entries(decl):
    starts = list(re.finditer(r'^entry (\w+) \{', decl, re.M))
    for i, m in enumerate(starts):
        yield decl[m.end():starts[i+1].start() if i+1 < len(starts) else len(decl)]

def parse(decl, assetdir, dest, game, archive, raw_anm=None):
    data = {'sprites': {}, 'scripts': {}, 'ids': {}}
    embedded = None
    if game in (11,12,16):
        sys.path.insert(0, str(ROOT/'tools/official-six'))
        from anm_textures import textures
        embedded = list(textures(raw_anm,8 if game==16 else 7))
    old_base = 0
    script_id = -1
    def sprite_id(value):
        value = int(value)
        return value - 0x100000000 if game == 7 and value >= 0x80000000 else value
    for index, entry in enumerate(entries(decl)):
        def prop(name, default=None):
            m = re.search(r'^    '+name+r': ([^,\r\n]+)', entry, re.M)
            return m.group(1) if m else default
        name = json.loads(prop('name'))
        texture = f'{archive}_{index}.png'
        source = assetdir / name
        if not source.exists():
            source = next((p for p in assetdir.rglob('*') if p.name.lower() == Path(name).name.lower()), source)
        if embedded is not None:
            meta, rgba = embedded[index]
            assert meta['name'] == name and meta['size'] == [int(prop('width')), int(prop('height'))]
            png(dest / texture, *meta['size'], rgba)
        elif name.startswith('@'):
            # 原作先创建空纹理，之后才由画面捕获填充；不能连同动画脚本一起跳过。
            png(dest / texture, int(prop('width')), int(prop('height')),
                bytes(int(prop('width')) * int(prop('height')) * 4))
        elif source.exists():
            alpha_name = prop('name2')
            alpha = next((p for p in assetdir.rglob('*') if p.name.lower() == Path(json.loads(alpha_name)).name.lower()), None) if alpha_name else None
            convert(source, dest / texture, int(prop('THTXWidth', prop('width'))),
                    int(prop('THTXHeight', prop('height'))), int(prop('THTXFormat', prop('format', '1'))),
                    int(prop('colorKey', '0'), 0), alpha)
        else:
            raise FileNotFoundError(source)
        # TH07/08 的 width/height 是逻辑尺寸；THTX 可以存放更高分辨率的同一张图。
        # 原作先按实际/逻辑尺寸换算 UV，再用逻辑尺寸画几何，不能直接截取左上角。
        logical_size = [int(prop('width')), int(prop('height'))]
        physical_size = list(struct.unpack_from('>II', (dest / texture).read_bytes(), 16))
        if game == 16 or game in (7, 8) and physical_size != logical_size:
            data.setdefault('texture_sizes', {})[index] = logical_size
        data.setdefault('textures', []).append(texture)
        for m in re.finditer(r'sprite(\d+): \{ x: ([\d.-]+), y: ([\d.-]+), w: ([\d.-]+), h: ([\d.-]+)', entry):
            sid = sprite_id(m[1]) + (old_base if game == 7 else 0)
            data['sprites'][sid] = [index, *[float(m[n]) for n in range(2, 6)]]
        # TH07 每个 entry 的编号独立，LoadAnm 返回 max(spriteId,scriptId)+1 供下一层累加。
        if game == 7: script_id = -1
        entry_max = max([0, *[sprite_id(v) for v in re.findall(r'sprite(\d+):', entry)]])
        for m in re.finditer(r'script (?:(-?\d+) )?script(\d+)\s*\{([^}]+)\}', entry):
            script_id = int(m[1]) if m[1] is not None else script_id+1
            data['ids'][script_id + (old_base if game == 7 else 0)] = int(m[2])
            if game == 7 and old_base:
                data.setdefault('sprite_bases', {})[int(m[2])] = old_base
            entry_max = max(entry_max, script_id)
            commands, labels, t = [], {}, 0
            for line in m[3].splitlines():
                line = line.strip()
                time = re.fullmatch(r'([+-]?\d+):(?:\s*//.*)?', line)
                if time:
                    t = t + int(time[1]) if time[1].startswith('+') else int(time[1]); continue
                if line.endswith(':'): labels[line[:-1]] = len(commands) + 1; continue
                ins = re.fullmatch(r'ins_?(-?\d+)\((.*)\);', line)
                if ins:
                    args = []
                    for a in ins[2].split(',') if ins[2] else []:
                        a = a.strip()
                        if a.startswith('['): args.append({'var': int(float(a[1:-1].rstrip('f')))})
                        elif re.fullmatch(r'sprite\d+', a): args.append(sprite_id(a[6:]))
                        elif re.fullmatch(r'script\d+', a): args.append(int(a[6:]))
                        elif a.startswith('0x'): args.append(int(a, 16))
                        elif re.fullmatch(r'[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?f?', a): args.append(float(a.rstrip('f')) if any(c in a for c in '.eEf') else int(a))
                        else: args.append(a)
                    commands.append([t, int(ins[1]), *args])
            for cmd in commands:
                for i, arg in enumerate(cmd):
                    if isinstance(arg, str) and arg in labels: cmd[i] = labels[arg]
            data['scripts'][int(m[2])] = commands
        if game == 7: old_base += entry_max + 1
    return data

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--source', type=Path, default=Path(r'E:\workspace\原作'))
    ap.add_argument('--thtk', type=Path, default=Path(r'E:\workspace\thtkGUI-th20tr\thtk\thtk-th20'))
    ap.add_argument('--cache', type=Path, default=Path(r'E:\workspace\.bossrush-validation\original-anm'))
    ap.add_argument('--games', default='6,7,8,95,10', help='要导出的作品编号；支持单独追加11、12、16')
    ap.add_argument('--archives', help='只追加指定ANM，例如text,pl00；保留同作已有清单')
    ap.add_argument('--register-core-images', action='store_true', help='登记新增三作已确认的子弹/敌机精灵为核心无损图')
    args = ap.parse_args()
    manifest_path = ROOT/'mod'/'GAME'/'original'/'manifest.json'
    original_manifest = manifest_path.read_bytes().decode('utf-8') if manifest_path.exists() else '{}\n'
    manifest = json.loads(original_manifest)
    requested_games = list(map(int, args.games.split(',')))
    requested_archives = {n+'.anm' for n in args.archives.split(',')} if args.archives else None
    core_images = set()
    thdat, thanm = tool(args.thtk, 'thdat'), tool(args.thtk, 'thanm')
    for game in requested_games:
        cache = args.cache / str(game); cache.mkdir(parents=True, exist_ok=True)
        dats = [p for p in args.source.rglob('*') if p.is_file() and
                (p.name.lower() == ('th095.dat' if game == 95 else f'th{game:02}.dat') if game != 6 else p.name.startswith('紅魔郷') and p.suffix == '.DAT')]
        selected = {}
        for dat in dats:
            names = []
            for line in run([thdat, '-l', game, dat]).splitlines()[1:]:
                fields = line.split()
                if fields: names.append(fields[0])
            assets = [n for n in names if n.lower().endswith(('.anm', '.bmp', '.png')) and not n.lower().startswith(('face', 'ascii', 'title', 'staff', 'result', 'slpl', 'player', 'pl00', 'pl01', 'pl02', 'pl03', 'music', 'text', 'front', 'select', 'ending', 'enemy_name'))]
            if requested_archives is not None:
                assets = [n for n in names if n in requested_archives]
            if not assets: continue
            run([thdat, '-C', cache, '-x', game, dat, *assets])
            for n in assets:
                if n.lower().endswith('.anm'): selected[n] = dat
        dest = ROOT/'Resources'/'Original'/str(game); dest.mkdir(parents=True, exist_ok=True)
        output = ROOT/'mod'/'GAME'/'original'/str(game); output.mkdir(parents=True, exist_ok=True)
        if requested_archives is None: manifest[str(game)] = {}
        else:
            if set(selected) != requested_archives: raise ValueError(f'缺少指定ANM：{requested_archives-set(selected)}')
            manifest.setdefault(str(game), {})
        for n, dat in selected.items():
            archive = Path(n).stem
            path = cache/n
            decl = run([thanm, '-l', game, path])
            (cache/(archive+'.decl')).write_text(decl, encoding='utf-8')
            if game != 6: run([thanm, '-x', game, path], cwd=cache)
            data = parse(decl, cache, dest, game, archive, path.read_bytes() if game in (11,12,16) else None)
            if args.register_core_images:
                actor = (game in (11, 12) and (archive in ('bullet', 'enemy','ascii','front','text') or archive.startswith('stgenm') or re.fullmatch(r'pl\d\d(?:sub)?',archive))
                         or game == 16 and (archive in ('bullet', 'enemy', 'effect', 'pl04sub')
                                            or re.fullmatch(r'st\d+enm\d*', archive) or re.fullmatch(r'pl\d\d(?:sub)?',archive)))
                if actor:
                    core_images.update(f'Resources/Original/{game}/{name}' for name in data['textures'])
            (cache/(archive+'.json')).write_text(json.dumps(data), encoding='utf-8')
            data['game'], data['archive'] = game, archive
            (output/(archive+'.lua')).write_text('-- 原作 ANM 自动导出；由 tools/th3x-tests/export_original_anm.py 生成。\nreturn '+lua(data)+'\n', encoding='utf-8', newline='\n')
            manifest[str(game)][archive] = {'source': dat.name, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                                       'sprites': len(data['sprites']), 'scripts': len(data['scripts'])}
        print(game, len(selected), 'ANM', flush=True)
    # 单独追加作品时保留其他作品已核对过的清单字节与混合换行，不重写旧资源记录。
    merged = original_manifest
    for game in requested_games:
        key = str(game)
        body = json.dumps(manifest[key], ensure_ascii=False, indent=2)
        block = '  '+json.dumps(key)+': '+body.replace('\n', '\n  ')
        pattern = re.compile(r'^  "'+key+r'": \{.*?^  \}', re.M | re.S)
        if pattern.search(merged): merged = pattern.sub(lambda _: block, merged, count=1)
        else:
            prefix = merged.rstrip()[:-1].rstrip()
            merged = prefix + (',' if prefix.strip() != '{' else '') + '\n' + block + '\n}\n'
    manifest_path.write_bytes(merged.encode('utf-8'))
    if args.register_core_images:
        core_path = ROOT/'android'/'core_images.json'
        old_core = json.loads(core_path.read_text(encoding='utf-8'))
        merged_core = list(old_core)
        for path in sorted(core_images - set(old_core)):
            at = next((i for i, known in enumerate(merged_core) if known > path), len(merged_core))
            merged_core.insert(at, path)
        core_path.write_text(json.dumps(merged_core, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')

if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    main()
