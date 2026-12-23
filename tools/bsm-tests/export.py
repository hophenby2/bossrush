"""Import Book of Star Mythology 1.00 from an unpacked installation (read only)."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import posixpath
import re
import struct
import zlib

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'Resources/BSM'
NATIVE = ROOT / 'native/bsm'
REV = '5c92f28e17b6ef3721a3ac4caa9de3af3164b51e'


def clean(s):
    return '\n'.join(line.strip() for line in re.sub(
        r'"(?:[^"\\]|\\.)*"|/\*.*?\*/|//[^\n]*',
        lambda m: '' if m[0].startswith('/') else m[0], s, flags=re.S
    ).splitlines() if line.strip()) + '\n'


def archive(data):
    if not data.startswith(b'ArchiveFile'):
        raise ValueError('invalid ph3 archive')
    count, compressed, length = struct.unpack_from('<i?i', data, 11)
    raw = data[20:20+length]
    index = io.BytesIO(zlib.decompress(raw) if compressed else raw)

    def integer():
        return struct.unpack('<I', index.read(4))[0]

    def string():
        return index.read(integer()*2).decode('utf-16-le')
    for _ in range(count):
        size = integer()
        start = index.tell()
        name = string()+string()
        method, raw, packed, offset = struct.unpack('<4I', index.read(16))
        entry = zlib.decompress(data[offset:offset+packed]) if method else data[offset:offset+raw]
        if len(entry) != raw or index.tell()-start != size:
            raise ValueError(name)
        yield 'img/'+name.replace('\\', '/'), entry


def registry(source, scripts):
    files = [source/'GcLib/gstd/ScriptClient.cpp', source/'GcLib/directx/DxScript.cpp', source/'GcLib/directx/ScriptManager.cpp']
    files += sorted((source/'TouhouDanmakufu/Common').glob('*Script.cpp'))
    used = set(re.findall(r'\b\w+\b', '\n'.join(scripts.values())))
    functions = {}
    constants = set()
    for path in files:
        for name, callback, argc in re.findall(
                r'\{\s*"(\w+)"\s*,\s*([^,\n]+?)\s*,\s*(\d+)\s*\}',
                path.read_text('cp932', errors='replace')):
            if name not in used:
                continue
            if 'constant<' in callback:
                constants.add(name)
            else:
                functions[name] = int(argc)
    with (NATIVE/'bindings.inc').open('w') as f:
        print('// Generated from ph3 open function tables by tools/bsm-tests/export.py', file=f)
        for name in sorted(constants):
            print(f'PH3_CONST({name})', file=f)
        for name, n in sorted(functions.items()):
            print(f'PH3_FUNC({name}, {n})', file=f)


def shotdata(path, text):
    image = re.search(r'shot_image\s*=\s*"([^"]+)"', text, re.I)[1]
    image = posixpath.normpath(posixpath.join(posixpath.dirname(path), image)).lower()
    for body in re.findall(r'\bShotData\s*\{(.*?)\n?\}', text, re.S | re.I):
        fields = dict(re.findall(r'(\w+)\s*=\s*(\([^)]+\)|\S+)', body))
        def nums(key, default=''):
            return list(map(int, re.findall(r'-?\d+', fields.get(key, default))))
        x, y, r, b = nums('rect', '0 0 0 0')
        radius = max(3, min(abs(r-x), abs(b-y))//3-3)
        frames = re.findall(r'animation_data\s*=\s*\(([^)]+)\)', body)
        yield ' '.join(map(str, [int(path.startswith('player/')), fields['id'], image,
            x, y, r, b, *nums('delay_rect', '0 0 0 0'), *([*nums('collision', str(radius)),0,0][:3]),
            fields.get('alpha',255), int(fields.get('render','').startswith('ADD')),
            int(fields.get('fixed_angle','').lower()=='true'), nums('angular_velocity','0')[0],
            *[i for fr in frames for i in re.findall('-?\\d+', fr)]]))


def main(game, source):
    base = game/'script/th_bsm'
    files = {}
    scripts = {}
    shots = []
    signature = hashlib.sha256()
    for folder in ('lib','stg','player','system','se','music','title','img'):
        for path in sorted((base/folder).rglob('*')):
            if not path.is_file() or path.suffix.lower() not in ('.dat','.dnh','.png','.wav','.ogg','.txt','.mqo'):
                continue
            name = path.relative_to(base).as_posix().lower()
            data = path.read_bytes()
            signature.update(name.encode()+b'\0'+hashlib.sha256(data).digest())
            if name == 'img/img.dat':
                files.update(archive(data))
            elif path.suffix.lower()=='.dnh':
                text = clean(data.decode('cp932'))
                if 'shot_image' in text:
                    shots.extend(shotdata(name, text))
                else:
                    scripts[name] = text
            else:
                files[name] = data
    assets = []
    sizes = []
    for name, data in files.items():
        name = name.lower()
        if name.startswith('/') or '..' in name.split('/') or '\\' in name:
            raise ValueError(name)
        if name.endswith('.dnh'):
            scripts[name] = clean(data.decode('cp932'))
        if name.endswith(('.png','.ogg','.wav')):
            p = OUT/name
            p.parent.mkdir(parents=True, exist_ok=True)
            if not p.is_file() or p.read_bytes()!=data:
                p.write_bytes(data)
            assets.append(name)
            if name.endswith('.png'):
                width,height=struct.unpack_from('>2I',data,16)
                sizes.append(f'{width} {height} {name}')
    # Practice enters the second section at the existing mid-boss handoff.
    # In stage 2 this call is nested in CHAPTER_3_MBOSS, before WaitRoad(1050).
    for stage in range(1, 6):
        key = f'stg/stage{stage}/road0{stage}.dnh'
        code = scripts[key]
        start = code.index('CHAPTER_1();')
        after = code.index('CHAPTER_MBOSS(pathBoss);', start)+len('CHAPTER_MBOSS(pathBoss);')
        if stage == 2:
            after = code.index('CHAPTER_3_MBOSS(pathBoss);', start)+len('CHAPTER_3_MBOSS(pathBoss);')
        setup = 'middleBossKilled = true;\n'
        if stage == 2:
            setup += re.search(r'CHAPTER_MBOSS\(pathBoss\);\n(WaitRoad\(\d+\);)', code)[1]
        scripts[key.replace('.dnh', '_after.dnh')] = code[:start]+setup+code[after:]
    music=scripts['title/lib/musicdata.dnh']
    loops={int(i):(int(start),int(end)) for i,start,end in re.findall(
        r'case\((\d+)\)\s*\{ return\(\[(\d+),(\d+)\]',music)}
    rows=[]
    for i,name in re.findall(r'case\((\d+)\)\s*\{ return\(musicDir ~ "(.*?)"',music):
        if 2<=int(i)<=14:
            track=files['music/'+name]
            rate=struct.unpack_from('<I',track,track.index(b'\x01vorbis')+12)[0]
            start,end=loops[int(i)]
            rows.append(f'["{name}"]={{{start}/{rate},{end}/{rate}}},')
    (ROOT/'mod/GAME/original/bsm/music.lua').write_text('-- title/lib/MusicData.dnh\nreturn {\n'+'\n'.join(rows)+'\n}\n')
    registry(source, scripts)
    ffi=ROOT/'mod/GAME/original/bsm/api.lua'
    lua=ffi.read_text()
    declarations=(NATIVE/'bridge.h').read_text().split('#endif\n\n')[1].replace('BSM_PUBLIC ','')
    ffi.write_text(lua[:lua.index('typedef struct')]+declarations+lua[lua.index(']]end'):])
    with (OUT/'script.bin').open('wb') as f:
        for name, data in sorted(dict(scripts, sizes='\n'.join(sorted(sizes)), shots='\n'.join(shots), assets='\n'.join(sorted(assets))).items()):
            blob = data.encode()
            f.write(f'{name}\t{len(blob)}\n'.encode()+blob)
    manifest = dict(engine='https://github.com/james7132/Danmakufu-ph3/tree/'+REV,
                    version='Book of Star Mythology 1.00', input_sha256=signature.hexdigest(),
                    scripts=len(scripts), shots=len(shots), assets=len(assets))
    (NATIVE/'source_manifest.json').write_text(json.dumps(manifest, indent=2)+'\n')
    print(manifest)


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('game', type=Path)
    parser.add_argument('source', type=Path, help='ph3 open source/ directory')
    args = parser.parse_args()
    main(args.game, args.source)
