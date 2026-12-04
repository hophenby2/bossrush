#!/usr/bin/env python3
"""真实PyTexturePacker合图、挤出边缘、隐藏RGB、路径排除和热缓存检查。"""
from pathlib import Path
import json
import shutil
import sys
import tempfile
from unittest.mock import patch
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from texture_atlas import prepare_atlases
from PyTexturePacker import Packer

with tempfile.TemporaryDirectory() as temporary:
    root=Path(temporary);source=root/'source';source.mkdir()
    (source/'THlib').mkdir();(source/'THlib/native_player_visual_data.lua').write_text(
        'return {["unity"]={["lasers"]={["curve"]="test_laser"},["playerlasers"]={}}}')
    destination=root/'packed';backup=root/'backup';prefix='Resources/native_players/source/'
    paths=[];dimensions={};originals={}
    for i in range(7):
        name=prefix+('test_laser' if i==6 else 'test_'+str(i))+'.png'
        target=destination/name;target.parent.mkdir(parents=True,exist_ok=True)
        image=Image.new('RGBA',(40+i,60+i),(35+i*12,100,140,192));image.putpixel((0,0),(91,43,127,0))
        image.save(target,compress_level=0)
        paths.append(name);dimensions[name]=list(image.size);originals[name]=image.tobytes()
    paths.append('Resources/elsewhere/shared.png')
    variants={paths[-1]:paths[5]};shutil.copytree(destination,backup)
    frames,report=prepare_atlases(destination,paths[:],variants,dimensions,root/'cache',source)
    assert report['logical_images']==5 and report['textures_after']<5 and report['pixel_exact']
    assert (destination/paths[5]).is_file() and (destination/paths[6]).is_file(),'外部共用图片和激光保留独立文件'
    for name,(page,x,y,w,h) in frames.items():
        with Image.open(destination/page) as image:
            assert image.convert('RGBA').crop((x,y,x+w,y+h)).tobytes()==originals[name]
        assert [w,h]==dimensions[name] and not (destination/name).exists()
    again=root/'again';shutil.copytree(backup,again)
    with patch.object(Packer,'create',side_effect=AssertionError('换目录不应重做图集')):
        cached,other=prepare_atlases(again,paths[:],{paths[-1]:paths[5]},dimensions,root/'cache',source)
    assert cached==frames and other['zip_bytes_after']==report['zip_bytes_after']
print('图集实际合成、像素/隐藏RGB、排除条件、尺寸和跨目录缓存检查通过')
