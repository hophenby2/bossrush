#!/usr/bin/env python3
"""实际依赖分组、特殊采样排除、显存上限、逐像素合图与跨目录缓存。"""
from pathlib import Path
import hashlib,json,shutil,sys,tempfile
from unittest.mock import patch
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from texture_atlas import prepare_atlases,choose_width
from atlas_policy import select_groups,MAX_RGBA_RATIO
from PyTexturePacker import Packer

# 有共同生命周期的大方图可能必须分成多页，不能让它中止整个构建。
assert choose_width(['a','b','c','d'],{x:(512,512) for x in 'abcd'},{x:[x] for x in 'abcd'})==1024

with tempfile.TemporaryDirectory() as temporary:
    root=Path(temporary);source=root/'source';(source/'android').mkdir(parents=True)
    dependency=source/'loader.lua';dependency.write_text('LoadImage -> Render')
    destination=root/'packed';backup=root/'backup'
    paths=[];dimensions={};originals={};rows=[]
    for i in range(12):
        # 名称不同却共同使用的4张应合；同名前缀却独立使用的4张不应合。
        name=('Resources/player/'+['a.png','b2.png','unrelated_name.png','random.png'][i]) if i<4 else 'Resources/player/same_'+str(i)+'.png'
        target=destination/name;target.parent.mkdir(parents=True,exist_ok=True)
        image=Image.new('RGBA',(160,160),(35+i*12,100,140,192));image.putpixel((0,0),(91,43,127,0))
        image.save(target,compress_level=0)
        paths.append(name);dimensions[name]=list(image.size);originals[name]=image.tobytes()
        rows.append({'path':name,'pool':'global','contract':'sprite','uses':['actual/animation' if i<4 else 'independent/'+str(i)]})
    usage={'version':2,'sources':{'loader.lua':hashlib.sha256(dependency.read_bytes()).hexdigest()},'excluded':{paths[6]:'重复UV'},'images':rows}
    (source/'android/atlas_usage.json').write_text(json.dumps(usage))
    paths.append('Resources/elsewhere/shared.png');variants={paths[-1]:paths[5]}
    (source/'android/atlas_observations.json').write_text(json.dumps({'version':1,'source_hashes':usage['sources'],'frames':20,'textures':[{'path':paths[7],'unsafe':{'custom-sampler':True}}]}))
    groups,selection,_=select_groups(source,paths[:],variants,dimensions)
    assert len(groups)==1 and set(groups[0]['members'])==set(paths[:4])
    assert selection['excluded_logical']['repeat-or-native-uv']==1
    assert selection['excluded_logical']['runtime-special-sampling']==1
    shutil.copytree(destination,backup)
    frames,report=prepare_atlases(destination,paths[:],variants,dimensions,root/'cache',source)
    locked=json.loads((Path(__file__).resolve().parents[1]/'texture_packer.lock.json').read_text(encoding='utf-8'))
    assert report['packer']==locked,'图集报告没有记录指定Git来源和固定提交'
    assert report['logical_images']==4 and report['textures_after']<4 and report['pixel_exact']
    assert report['rgba_bytes_after']<=report['rgba_bytes_before']*MAX_RGBA_RATIO
    for name in paths[4:12]:assert (destination/name).is_file(),'无关联资源、激光及特殊采样应保留散图'
    for name,(page,x,y,w,h) in frames.items():
        with Image.open(destination/page) as image:assert image.convert('RGBA').crop((x,y,x+w,y+h)).tobytes()==originals[name]
        assert [w,h]==dimensions[name] and not (destination/name).exists()
    again=root/'again';shutil.copytree(backup,again)
    with patch.object(Packer,'create',side_effect=AssertionError('换目录不应重做图集')):
        cached,other=prepare_atlases(again,list(reversed(paths)),{paths[-1]:paths[5]},dimensions,root/'cache',source)
    assert cached==frames and other['zip_bytes_after']==report['zip_bytes_after']
    dependency.write_text('改为重复UV')
    groups,selection,_=select_groups(source,paths[:],{},dimensions)
    assert not groups and selection['evidence_error'].startswith('stale-evidence:')

# 共享帧不能把两个互不同时使用的角色串成一组，也不能跨global/stage池。
with tempfile.TemporaryDirectory() as temporary:
    root=Path(temporary);(root/'android').mkdir()
    rows=[];dimensions={}
    for i in range(12):
        name='image'+str(i)+'.png';dimensions[name]=[48,48]
        uses=['actor/a'] if i<4 else ['actor/a','actor/b'] if i<6 else ['actor/b']
        rows.append({'path':name,'pool':'stage' if i>=10 else 'global','contract':'sprite','uses':uses})
    (root/'android/atlas_usage.json').write_text(json.dumps({'version':2,'sources':{},'images':rows}))
    paths=[r['path'] for r in rows]
    groups,_,_=select_groups(root,paths,{},dimensions)
    assert groups
    for group in groups:
        members=[r for r in rows if r['path'] in group['members']]
        assert len({r['pool'] for r in members})==1
        assert set.intersection(*(set(r['uses']) for r in members))
    reverse,_,_=select_groups(root,list(reversed(paths)),{},dimensions)
    assert reverse==groups,'文件扫描顺序不能影响分组'
print('实际依赖分组、同名不误合、特殊采样/别名/过期证据排除、显存上限、隐藏RGB与跨目录缓存检查通过')
