#!/usr/bin/env python3
"""导出ReC98固定小图元，并在日文MAIN中核对完整原位移表。"""
import argparse,hashlib,json,struct
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--rec98',type=Path,required=True);p.add_argument('--main',type=Path,required=True);a=p.parse_args();exe=a.main.read_bytes();assert hashlib.sha256(exe).hexdigest()=='9e9a323781e793738c8e3a5b575d99c0cb6a71bac8c3d581178976b4977f0a92'
    result={};proof=[]
    for name in ('sparks','pellet','pointnum','bombpart'):
        source=a.rec98/'th02/sprites'/f'{name}.bmp';image=Image.open(source).convert('1');width,height=image.size;assert width%8==0 and height==8
        cels=[]
        for cel in range(width//8):cels.append([sum((1<<(7-x))for x in range(8)if image.getpixel((cel*8+x,y)))for y in range(8)])
        shifts=b''.join(struct.pack('<H',(b>>shift|b<<(16-shift))&65535)for shift in range(8)for cel in cels for b in cel)
        # Bomb粒子原代码保留未位移字节，其余包含全部8种任意x位置。
        expected=bytes(b for cel in cels for b in cel)if name in ('bombpart','pointnum')else shifts
        at=exe.find(expected);assert at>=0 and exe.find(expected,at+1)<0,(name,'原完整表未唯一匹配')
        result[name]=cels;proof.append(dict(name=name,source=str(source),source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),main_offset=at,bytes=len(expected),sha256=hashlib.sha256(expected).hexdigest()))
    target=ROOT/'mod/GAME/original/2/bitmaps.lua';target.write_text('-- 固定ReC98小图元；export_th02_bitmaps.py核对日文MAIN完整原位移表。\nreturn '+('{'+','.join(name+'={'+','.join('{'+','.join(map(str,c))+ '}'for c in cels)+'}'for name,cels in result.items())+'}')+'\n')
    (ROOT/'tools/official-six/th02-bitmaps-manifest.json').write_text(json.dumps(dict(passed=True,main_sha256=hashlib.sha256(exe).hexdigest(),tables=proof),ensure_ascii=False,indent=2)+'\n');print('TH02固定小图元完整表通过',sum(x['bytes']for x in proof),'字节')
if __name__=='__main__':main()
