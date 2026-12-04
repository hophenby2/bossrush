"""用PyTexturePacker合并原生自机/精灵散图；仅处理已核对加载路径的无损素材。"""
import hashlib
import io
import json
import shutil
import time
import zlib
from pathlib import Path
from importlib.metadata import distribution, PackageNotFoundError
from PIL import Image, __version__ as pillow_version
from optimization_cache import write_cache

from atlas_policy import select_groups, MAX_RGBA_RATIO
PACKER_LOCK = json.loads(Path(__file__).with_name('texture_packer.lock.json').read_text(encoding='utf-8'))
POLICY_VERSION = 'atlas-v5-usage-lifecycle-fixed-maxrects-' + PACKER_LOCK['commit']


def packer_identity():
    try:
        package = distribution(PACKER_LOCK['distribution'])
    except PackageNotFoundError as exc:
        raise RuntimeError('图集构建需要安装requirements-assets.txt固定的lyonDan/PyTexturePacker版本') from exc
    origin = json.loads(package.read_text('direct_url.json') or '{}')
    if package.version != PACKER_LOCK['version'] or origin.get('vcs_info',{}).get('commit_id') != PACKER_LOCK['commit']:
        raise RuntimeError('PyTexturePacker来源提交不符，请按requirements-assets.txt重新安装Git依赖')
    return dict(PACKER_LOCK)


def zip_cost(path):
    data = path.read_bytes()
    if path.suffix == '.webp':
        return len(data)
    compressor = zlib.compressobj(6, zlib.DEFLATED, -15)
    return len(compressor.compress(data) + compressor.flush())


def create_packer(width):
    from PyTexturePacker import Packer
    packer=Packer.create(max_width=width,max_height=1024,enable_rotated=False,
        trim_mode=0,border_padding=2,shape_padding=2,extrude=2,
        reduce_border_artifacts=False,atlas_format='json')
    # 固定候选画布；1.2版自动初始尺寸只试2的幂，非方形上限还会交换宽高。
    packer._init_atlas_list=lambda _: [packer.ATLAS_TYPE(width,1024,width,1024,
        border_padding=2,shape_padding=2,inner_padding=0)]
    return packer


def choose_width(physicals,dimensions,references):
    # 先只用矩形模拟MaxRects，不反复读图/编码；避免默认扩展策略产生L形大空洞。
    from PyTexturePacker.Rect import Rect
    import math
    sizes=[dimensions[references[p][0]] for p in physicals]
    area=sum((w+6)*(h+6)for w,h in sizes)
    minimum=max(w for w,h in sizes)+10
    widths={minimum,256,384,512,640,768,896,1024}
    for factor in (.5,.75,1,1.25,1.5,2):widths.add(int(math.ceil(math.sqrt(area)*factor/8))*8)
    best=None
    for width in sorted(w for w in widths if minimum<=w<=1024):
        packer=create_packer(width)
        rectangles=[]
        for name,(w,h)in zip(physicals,sizes):
            rect=Rect(0,0,w+4,h+4);rect.image_path=name;rectangles.append(rect)
        try:pages=packer._pack(rectangles)
        except AssertionError:continue
        if len(pages)!=1:continue
        used=sum((max(r.right for r in page.image_rect_list))*(max(r.bottom for r in page.image_rect_list))for page in pages)
        score=(used+len(pages)*min(16384,area*.025),len(pages),width)
        if best is None or score<best[0]:best=score,width
    # 面积够小不代表形状能塞进单页，例如两张512宽贴图加上挤边后无法并排。
    # 回退到1024多页布局，仍由后面的显存/包体收益门槛决定是否采用。
    return best[1] if best is not None else 1024


def prepare_atlases(destination, paths, variants, dimensions, cache, game_root):
    identity = packer_identity()
    try:
        from PyTexturePacker import Packer
    except ImportError as exc:
        raise RuntimeError('图集构建需要安装android/requirements-assets.txt中的PyTexturePacker') from exc
    started = time.perf_counter()
    plans,selection,references=select_groups(game_root,paths,variants,dimensions)
    frames = {}
    report = {'packer':identity, 'groups':[], 'logical_images':0, 'textures_before':0, 'textures_after':0,
              'zip_bytes_before':0, 'zip_bytes_after':0, 'pixel_exact':True, 'selection':selection, 'decisions':[], 'rgba_bytes_before':0, 'rgba_bytes_after':0}
    for plan in plans:
        physicals = plan['members']
        group=hashlib.sha256('\n'.join(sorted(physicals)).encode()).hexdigest()[:16]
        digest = hashlib.sha256((POLICY_VERSION+'-pillow'+pillow_version).encode())
        for name in physicals:
            digest.update(name.encode());digest.update(hashlib.sha256((destination/name).read_bytes()).digest())
        key = digest.hexdigest()
        cached = cache/key;metadata = cached/'atlas.json'
        if not metadata.exists():
            cached.mkdir(parents=True, exist_ok=True)
            for stale in cached.glob('page*'):
                if stale.is_file():stale.unlink()
            width=choose_width(physicals,dimensions,references)
            packer = create_packer(width)
            packer.pack([str(destination/p) for p in physicals], 'page%d', str(cached), str(destination))
            data = {'pages':[], 'frames':{}, 'packing_width':width, 'rgba_before':sum(dimensions[references[p][0]][0]*dimensions[references[p][0]][1]*4 for p in physicals)}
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
            data['rgba_after']=sum(p['size'][0]*p['size'][1]*4 for p in data['pages'])
            data['zip_before'] = sum(zip_cost(destination/p) for p in physicals)
            data['zip_after'] = sum(zip_cost(cached/p['file']) for p in data['pages'])
            write_cache(metadata,(json.dumps(data,ensure_ascii=False,indent=2)+'\n').encode())
        data = json.loads(metadata.read_text())
        # 不为减少文件数接受明显的包体倒退；大图、字体和特化纹理继续走原路径。
        reason=None
        if len(data['pages'])>=len(physicals):reason='no-texture-reduction'
        elif data['rgba_after']>data['rgba_before']*MAX_RGBA_RATIO:reason='rgba-overhead-exceeds-200-percent'
        elif data['zip_after']>=data['zip_before']:reason='no-package-saving'
        report['decisions'].append({'group':group,**plan,'accepted':reason is None,'reason':reason,
            'textures_after':len(data['pages']),'packing_width':data['packing_width'],'rgba_before':data['rgba_before'],'rgba_after':data['rgba_after'],
            'zip_before':data['zip_before'],'zip_after':data['zip_after']})
        if reason:continue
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
        report['rgba_bytes_before']+=data['rgba_before'];report['rgba_bytes_after']+=data['rgba_after']
        report['zip_bytes_before']+=data['zip_before'];report['zip_bytes_after']+=data['zip_after']
    report['prepare_seconds']=round(time.perf_counter()-started,3)
    return frames,report


def manifest(frames):
    return 'return {\n'+''.join('  ['+json.dumps(k,ensure_ascii=False)+']={'+
        ','.join(json.dumps(v,ensure_ascii=False) for v in row)+'},\n' for k,row in sorted(frames.items()))+'}\n'
