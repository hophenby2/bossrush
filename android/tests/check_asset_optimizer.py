#!/usr/bin/env python3
"""核心登记、默认非核心压缩、PNG透明路径和缓存契约。"""
from pathlib import Path
import importlib.util
import struct
import sys
import tempfile
from unittest.mock import patch
import numpy as np
from PIL import Image, PngImagePlugin
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
spec=importlib.util.spec_from_file_location('asset_optimizer',Path(__file__).resolve().parents[1]/'asset_optimizer.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
with tempfile.TemporaryDirectory() as temp:
    root=Path(temp);opaque=root/'opaque.png';transparent=root/'transparent.png'
    im=Image.new('RGBA',(256,256),(21,128,240,255));im.save(opaque,compress_level=0)
    im.putpixel((20,20),(10,90,120,0))
    chunks=PngImagePlugin.PngInfo();chunks.add(b'gAMA',struct.pack('>I',45455))
    im.save(transparent,compress_level=0,pnginfo=chunks)
    variants,records=m.optimize_images([opaque,transparent],root/'cache')
    assert opaque in variants and transparent in variants
    assert variants[transparent].suffix=='.png','禁用透明WebP时保留PNG预乘路径'
    for source in (opaque,transparent):
        with Image.open(source) as a,Image.open(variants[source]) as b:assert a.convert('RGBA').tobytes()==b.convert('RGBA').tobytes()
    assert [c for k,c in m.png_chunks(transparent.read_bytes()) if k!=b'IDAT']==[c for k,c in m.png_chunks(variants[transparent].read_bytes()) if k!=b'IDAT']
    again,other=m.optimize_images([opaque,transparent],root/'cache')
    assert variants==again and records==other
    copied=root/'another-snapshot/opaque.png';copied.parent.mkdir();copied.write_bytes(opaque.read_bytes())
    with patch.object(m,'zip_size',side_effect=AssertionError('仅目录改变不应重新编码')):
        reused,report=m.optimize_images([copied],root/'cache')
    assert reused[copied]==variants[opaque] and report[copied]==records[opaque]
    # 多个同内容资源同时请求空缓存，不得读到其他线程尚未写完的JSON或图片。
    copies=[]
    for i in range(20):
        duplicate=root/f'duplicate-{i}.png';duplicate.write_bytes(opaque.read_bytes());copies.append(duplicate)
    shared,report=m.optimize_images(copies,root/'parallel-cache')
    assert len(set(shared.values()))==1
    with Image.open(next(iter(shared.values()))) as packed:assert packed.convert('RGBA').tobytes()==Image.open(opaque).convert('RGBA').tobytes()
    background=root/'mod/BG/TH10/TH10_bg_test.png';background.parent.mkdir(parents=True)
    core=root/'THlib/item/item.png';core.parent.mkdir(parents=True)
    photo=Image.fromarray(np.random.default_rng(17).integers(0,256,(32,32,3),dtype=np.uint8)).resize((256,256),Image.Resampling.BICUBIC).convert('RGBA')
    photo.putalpha(Image.linear_gradient('L').resize((256,256)))
    photo.save(background);photo.save(core)
    lossy,report=m.optimize_images([background,core],root/'mixed-cache',root,True)
    assert report[background]['codec']=='png-rgb-step6' and report[background]['lossy']
    assert report[background]['max_rgb_error']==3 and report[background]['gpu_max_rgb_error']==4
    assert report[background]['format']=='png','非核心透明图也保持原生PNG混合路径'
    assert report[core]['core'] and not report[core]['codec'].startswith('webp-q')
    with Image.open(lossy[background]) as packed:assert packed.getchannel('A').tobytes()==photo.getchannel('A').tobytes()
    with Image.open(lossy.get(core,core)) as packed:assert packed.convert('RGBA').tobytes()==photo.tobytes()
    variants, report=m.optimize_images([background,core],root/'webp-alpha-cache',root,True,transparent_webp=True)
    for source in (background,core):
        with Image.open(variants.get(source,source)) as packed:
            assert packed.getchannel('A').tobytes()==photo.getchannel('A').tobytes()
            if source==core:assert packed.convert('RGBA').tobytes()==photo.tobytes()
    assert report[core]['core'] and not report[core]['lossy']
    assert m.optimize_images([background,core],root/'webp-alpha-cache',root,True,transparent_webp=True)==(variants,report)
    font_variants,font_report=m.optimize_images([core],root/'webp-alpha-cache',root,True,
        transparent_webp=True,png_only={core})
    assert font_report[core]['format']=='png', '原生位图字体内部的PNG引用不经过Lua别名'
    with Image.open(font_variants.get(core,core)) as packed:assert packed.convert('RGBA').tobytes()==photo.tobytes()
    from image_policy import noncore_category
    for path in ('THlib/UI/font/score_new.png','THlib/item/item.png','THlib/bullet/img/bullet5.png','Resources/Original/10/stgenm06_0.png','Resources/Original/8/eff09al_1.png'):
        assert noncore_category(path) is None,path
    for path in ('Resources/th39/scene/6bg-01.png','Resources/th38/background/unity/sky.png',
                 'Resources/ports/theis/res/background/stage1/sky.png',
                 'Resources/ports/dreamer/res/likedreamer/optimized/background/back1_02.png',
                 'Resources/th43/boss/Cirno/scbg1.png','unknown.png',
                 'THlib/bullet/img/new_bullet.png','Resources/UI/tech_tree/background.png'):
        assert noncore_category(path), path
    for path in ('Resources/th39/bosses.png','Resources/th38/bullet.png',
                 'Resources/ports/theis/res/bullet/theis_bullet1.png',
                 'Resources/ports/dreamer/res/likedreamer/stage/Bullet.png',
                 'Resources/th43/boss/Cirno/BossWalkImage.png'):
        assert noncore_category(path) is None, path
    opaque_bg=background.with_name('TH10_bg_opaque.png');photo.convert('RGB').save(opaque_bg)
    variants,report=m.optimize_images([opaque_bg],root/'opaque-cache',root,True)
    assert report[opaque_bg]['codec'].startswith('webp-q') and report[opaque_bg]['visible_rgb_psnr_db']>=36
    # 完全未知路径也参与有损压缩，不能再因目录/文件名未被识别而自动保真。
    new=root/'new_art.png';photo.save(new)
    variants,report=m.optimize_images([new],root/'new-cache',root,True)
    assert not report[new]['core'] and report[new]['lossy']
    with Image.open(variants[new]) as packed:assert packed.getchannel('A').tobytes()==photo.getchannel('A').tobytes()
    # 不启用有损时可以复用编码，但分类变化不能使缓存中的core/category字段过时。
    import image_policy
    original=image_policy.CORE_IMAGES
    _,before=m.optimize_images([new],root/'new-lossless-cache',root)
    try:
        image_policy.CORE_IMAGES=original|{'new_art.png'}
        _,after=m.optimize_images([new],root/'new-lossless-cache',root)
        assert not before[new]['core'] and after[new]['core'] and after[new]['category'] is None
    finally:
        image_policy.CORE_IMAGES=original
print('核心RGBA无损、新图默认非核心、透明PNG/Alpha/误差及缓存检查通过')
