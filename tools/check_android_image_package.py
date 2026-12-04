#!/usr/bin/env python3
"""直接解码真实APK，核对全部逻辑图片的尺寸、Alpha、核心像素与透明图路径。"""
import argparse
import io
import json
from pathlib import Path
import re
import sys
import zipfile
import numpy as np
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'android'))
from image_policy import noncore_category
from asset_policy import include_asset, native_font_images


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk',type=Path)
    p.add_argument('--root',type=Path,default=Path(__file__).resolve().parents[1])
    p.add_argument('--output',type=Path)
    p.add_argument('--windows',action='store_true',help='检查Windows ZIP及其逻辑文件名/贴图别名')
    p.add_argument('--transparent-webp',action='store_true',help='验收已修正原生Alpha解码的透明WebP')
    a=p.parse_args()
    counts={'core_exact':0,'noncore_exact':0,'noncore_lossy_opaque':0,'noncore_lossy_transparent':0}
    with zipfile.ZipFile(a.apk) as z:
        prefix=next(n[:-len('core.lua')] for n in z.namelist() if n.endswith('/core.lua')) if a.windows else 'assets/game/'
        mapping='windows/asset_aliases.lua' if a.windows else 'asset_variants.lua'
        aliases=dict(re.findall(r'\["(.*?)"\]="(.*?)"',z.read(prefix+mapping).decode()))
        atlases={}
        if prefix+'asset_atlases.lua' in z.namelist():
            atlases={name:json.loads('['+row+']') for name,row in re.findall(
                r'\["([^"]+)"\]=\{([^}]+)\}',z.read(prefix+'asset_atlases.lua').decode())}
        logical={n[len(prefix):] for n in z.namelist() if n.startswith(prefix)}|set(aliases) if a.windows else set(re.findall(r'"(.*?)"',z.read(prefix+'asset_index.lua').decode()))
        if not a.windows:
            for image in native_font_images(a.root):
                path=image.relative_to(a.root).as_posix()
                assert prefix+path in z.namelist(), ('位图字体内嵌引用缺失', path)
                assert path not in aliases, ('位图字体图片不能依赖Lua别名', path)
        for folder in ('THlib','Resources','mod'):
            for source in (a.root/folder).rglob('*.png'):
                path=source.relative_to(a.root).as_posix()
                if not a.windows and not include_asset(path):
                    assert path not in logical, ('冗余资源仍在逻辑清单', path)
                    continue
                assert path in logical,('逻辑文件枚举遗漏',path)
                target=aliases.get(path,path)
                assert target not in aliases,('资源别名不能形成链',path,target)
                packed=z.read(prefix+target)
                with Image.open(source) as original,Image.open(io.BytesIO(packed)) as decoded:
                    x,y=original.convert('RGBA'),decoded.convert('RGBA')
                    if path in atlases:
                        _,left,top,width,height=atlases[path]
                        y=y.crop((left,top,left+width,top+height))
                    assert original.size==y.size,('尺寸变化',path)
                    assert x.getchannel('A').tobytes()==y.getchannel('A').tobytes(),('Alpha变化',path)
                    opaque=x.getchannel('A').getextrema()==(255,255)
                    webp=decoded.format=='WEBP'
                    if not opaque:
                        assert decoded.format=='PNG' or a.transparent_webp and webp,('透明图解码路径未启用',path)
                        if not webp and path not in atlases:
                            assert source.read_bytes()[8:33]==packed[8:33],('透明图PNG头变化',path)
                    exact=x.tobytes()==y.tobytes()
                    if noncore_category(path) is None:
                        assert exact,('核心图片不是无损',path)
                        counts['core_exact']+=1
                    elif exact:
                        counts['noncore_exact']+=1
                    else:
                        x=np.asarray(x).astype('int16');y=np.asarray(y).astype('int16')
                        if opaque or webp:
                            error=(x[:,:,:3].astype('float32')-y[:,:,:3])*(x[:,:,3:4]/255)
                            mse=float(np.mean(error**2))
                            assert 10*np.log10(255**2/mse)>=36,('非核心有损误差过大',path)
                            counts['noncore_lossy_opaque' if opaque else 'noncore_lossy_transparent']+=1
                        else:
                            assert int(np.max(np.abs(x[:,:,:3]-y[:,:,:3])))<=4,('非核心透明RGB误差超过4级',path)
                            counts['noncore_lossy_transparent']+=1
    if a.output:a.output.write_text(json.dumps(counts,ensure_ascii=False,indent=2)+'\n')
    print(('Windows' if a.windows else 'APK')+'全量图片校验通过：',counts)


if __name__=='__main__':main()
