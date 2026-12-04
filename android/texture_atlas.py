"""用PyTexturePacker合并原生自机/精灵散图；仅处理已核对加载路径的无损素材。"""
from collections import defaultdict
from pathlib import Path
import hashlib
import io
import json
import re
import shutil
import time
import zlib
from PIL import Image, __version__ as pillow_version
from optimization_cache import write_cache

PREFIX = 'Resources/native_players/source/'


def zip_cost(path):
    data = path.read_bytes()
    if path.suffix == '.webp':
        return len(data)
    compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
    return len(compressor.compress(data) + compressor.flush())


def prepare_atlases(destination, paths, variants, dimensions, cache, game_root):
    try:
        from PyTexturePacker import Packer
    except ImportError as exc:
        raise RuntimeError('图集构建需要安装android/requirements-assets.txt中的PyTexturePacker') from exc
    started = time.perf_counter()
    # 曲激光直接交给原生UV绘制；自机光束还会重复采样，保留独立纹理。
    source = (game_root/'THlib/native_player_visual_data.lua').read_text(encoding='utf-8')
    excluded = {'43_marisa_laser'}
    laser_tables=re.findall(r'\["(?:lasers|playerlasers)"\]=\{([^{}]*)\}', source)
    assert len(laser_tables)>=2,'原生激光表格式变化，需要重新核对合图排除范围'
    for body in laser_tables:
        excluded.update(re.findall(r'=\s*"([^"]+)"', body))
    references = defaultdict(list)
    for logical in paths:
        references[variants.get(logical, logical)].append(logical)
    groups = defaultdict(list)
    for physical, logicals in references.items():
        if not all(p.startswith(PREFIX) and Path(p).stem not in excluded for p in logicals):
            continue
        size = dimensions.get(logicals[0])
        if not size or max(size) > 512:
            continue
        stem = Path(logicals[0]).stem
        group = stem.split('_')[0]
        groups[group].append(physical)
    frames = {}
    report = {'groups':[], 'logical_images':0, 'textures_before':0, 'textures_after':0,
              'zip_bytes_before':0, 'zip_bytes_after':0, 'pixel_exact':True}
    for group, physicals in sorted(groups.items()):
        physicals = sorted(physicals)
        if len(physicals) < 4:
            continue
        digest = hashlib.sha256(('atlas-v1-pytexturepacker1.2-pillow'+pillow_version).encode())
        for name in physicals:
            digest.update(name.encode());digest.update(hashlib.sha256((destination/name).read_bytes()).digest())
        key = digest.hexdigest()
        cached = cache/key;metadata = cached/'atlas.json'
        if not metadata.exists():
            cached.mkdir(parents=True, exist_ok=True)
            packer = Packer.create(max_width=1024, max_height=1024, enable_rotated=False,
                trim_mode=0, border_padding=2, shape_padding=2, extrude=2,
                reduce_border_artifacts=False, atlas_format='json')
            packer.pack([str(destination/p) for p in physicals], 'page%d', str(cached), str(destination))
            data = {'pages':[], 'frames':{}}
            for layout in sorted(cached.glob('page*.json')):
                packed = json.loads(layout.read_text())
                positions = packed['frames']
                right = max(f['frame']['x']+f['frame']['w']+4 for f in positions.values())
                bottom = max(f['frame']['y']+f['frame']['h']+4 for f in positions.values())
                png = cached/packed['meta']['image']
                with Image.open(png) as image:
                    page = image.convert('RGBA').crop((0,0,right,bottom))
                output = io.BytesIO();page.save(output,format='PNG',optimize=True)
                png.write_bytes(output.getvalue())
                output = io.BytesIO();page.save(output,format='WEBP',lossless=True,exact=True,method=6)
                webp = png.with_suffix('.webp');webp.write_bytes(output.getvalue())
                chosen = min((png,webp),key=zip_cost)
                page_path = '__atlases__/'+key[:20]+'-'+chosen.name
                data['pages'].append({'file':chosen.name,'path':page_path,'size':[right,bottom]})
                for physical, frame in positions.items():
                    assert not frame['rotated'] and not frame['trimed']
                    f=frame['frame'];x,y=f['x']+2,f['y']+2  # 1.2版JSON位置包含挤出的边缘。
                    with Image.open(destination/physical) as original:
                        assert page.crop((x,y,x+f['w'],y+f['h'])).tobytes()==original.convert('RGBA').tobytes(),physical
                    data['frames'][physical.replace('\\','/')] = [page_path,x,y,f['w'],f['h']]
                with Image.open(chosen) as decoded:
                    assert decoded.convert('RGBA').tobytes()==page.tobytes(),page_path
            data['zip_before'] = sum(zip_cost(destination/p) for p in physicals)
            data['zip_after'] = sum(zip_cost(cached/p['file']) for p in data['pages'])
            write_cache(metadata,(json.dumps(data,ensure_ascii=False,indent=2)+'\n').encode())
        data = json.loads(metadata.read_text())
        # 不为减少文件数接受明显的包体倒退；大图、字体和特化纹理继续走原路径。
        if data['zip_after'] >= data['zip_before']:
            continue
        for page in data['pages']:
            target=destination/page['path'];target.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(cached/page['file'],target)
            dimensions[page['path']]=page['size'];paths.append(page['path'])
        for physical, frame in data['frames'].items():
            for logical in references[physical]:
                frames[logical]=frame;variants[logical]=frame[0]
                report['logical_images']+=1
            (destination/physical).unlink()
        report['groups'].append(group)
        report['textures_before']+=len(physicals);report['textures_after']+=len(data['pages'])
        report['zip_bytes_before']+=data['zip_before'];report['zip_bytes_after']+=data['zip_after']
    report['prepare_seconds']=round(time.perf_counter()-started,3)
    return frames,report


def manifest(frames):
    return 'return {\n'+''.join('  ['+json.dumps(k,ensure_ascii=False)+']={'+
        ','.join(json.dumps(v,ensure_ascii=False) for v in row)+'},\n' for k,row in sorted(frames.items()))+'}\n'
