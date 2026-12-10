#!/usr/bin/env python3
"""以thtk独立条目提取验证TH11/12/16导出纹理，避免同一个解码器自比。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
from PIL import Image,ImageChops
from export_modern_textures import format_table
ROOT=Path(__file__).resolve().parents[2]
def check(a,game):
    meta=json.loads((ROOT/f'tools/official-six/th{game}-textures-manifest.json').read_text());rows=[];maximum=0;pixels=0
    provenance=json.loads((a.inputs/'sources.json').read_text())['games'][str(game)];assert meta['format_table']==format_table(provenance,game)
    for archive,info in meta['archives'].items():
        source=a.inputs/f'th{game}'/(archive+'.anm');assert hashlib.sha256(source.read_bytes()).hexdigest()==info['anm_sha256']
        with tempfile.TemporaryDirectory(prefix='th16-thtx-reference-')as raw:
            directory=Path(raw);subprocess.run([str(a.thanm),'-uu','-x'+str(game),str(source)],cwd=directory,check=True,capture_output=True)
            for row in info['textures']:
                output=ROOT/f'Resources/Original/{game}/{archive}_{row["index"]}.png';assert hashlib.sha256(output.read_bytes()).hexdigest()==row['png_sha256']
                with Image.open(output)as im:
                    actual=im.convert('RGBA');assert list(actual.size)==row['size']
                    if not row['embedded']:assert not actual.getbbox();continue
                    name=Path(row['name']);reference=directory/name.parent/(name.stem+'@'+archive+'@'+str(row['index'])+name.suffix)
                    with Image.open(reference)as expected:
                        w,h=row['defined_size'];expected=expected.convert('RGBA').crop((0,0,w,h))
                        if game==12 and row['format']==7:
                            # 原EXE 4A2338[7]为D3DFMT_A8；thtk的旧作提取器把同一字节存为灰度PNG。
                            red,green,blue,alpha=expected.split();assert not ImageChops.difference(red,green).getbbox()and not ImageChops.difference(red,blue).getbbox()and alpha.getextrema()==(255,255)
                            expected=Image.new('RGBA',(w,h),(255,255,255,0));expected.putalpha(red)
                        if row['format']==6:
                            # thtk输出源RGBA，D3DX目标A8R3G3B2另需高位量化。
                            q=bytearray(expected.tobytes())
                            for n in range(0,len(q),4):
                                for c,bits in((0,3),(1,3),(2,2)):
                                    value=q[n+c]>>(8-bits);q[n+c]=value*255//((1<<bits)-1)
                            expected=Image.frombytes('RGBA',(w,h),bytes(q))
                        delta=ImageChops.difference(actual.crop((0,0,w,h)),expected);errors=[hi for _,hi in delta.getextrema()]
                        if row['format']==3:
                            # thtk将565通道低位补零；运行纹理按UNORM展开。比较保留下来的全部原始分量。
                            left,right=actual.crop((0,0,w,h)).tobytes(),expected.tobytes()
                            assert all((left[n]>>(3 if n%4!=1 else 2))==(right[n]>>(3 if n%4!=1 else 2))for n in range(len(left))if n%4!=3),(archive,row['index'],'RGB565有效位不同')
                            assert errors[3]==0
                        else:
                            limit=1 if row['format']==6 else 0;assert max(errors)<=limit,(game,archive,row['index'],row['defined_size'],errors,actual.getpixel((0,0)),expected.getpixel((0,0)))
                        maximum=max(maximum,max(errors));pixels+=w*h;rows.append(dict(archive=archive,index=row['index'],pixels=w*h,max_channel_error=max(errors)))
        print(archive,len(info['textures']),flush=True)
    receipt=dict(source_commit=meta['source_commit'],textures=sum(len(i['textures'])for i in meta['archives'].values()),embedded=len(rows),defined_pixels=pixels,max_channel_error=maximum,reference='thanm -uu -x<game>：每条独立纹理且忽略拼合偏移；RGBA4444/32/A8逐字节相同。TH12格式7按原EXE D3DFMT_A8恢复提取器灰度通道为alpha；RGB565全部原始5/6/5分量一致，thtk补零低位与UNORM位扩展的RGBA8差最多7；A8R3G3B2扩展每通道差不超过1。',scope='仅验证有效矩形的像素及条目尺寸；不含D3DX低分辨率滤波、边缘未初始化内存及GPU采样。',records=rows,
      decoder_sha256=hashlib.sha256((ROOT/'tools/official-six/anm_textures.py').read_bytes()).hexdigest(),manifest_sha256=hashlib.sha256((ROOT/f'tools/official-six/th{game}-textures-manifest.json').read_bytes()).hexdigest())
    (ROOT/f'tools/official-six/verification-th{game}-textures.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print(f'TH{game}独立纹理对照通过',len(rows),'条，',pixels,'有效像素，最大通道差',maximum)
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--thanm',type=Path,required=True);ap.add_argument('--games',default='16');a=ap.parse_args()
    for game in map(int,a.games.split(',')):
        assert game in(11,12,16);check(a,game)
if __name__=='__main__':main()
