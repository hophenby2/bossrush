#!/usr/bin/env python3
"""导出MAIN内已单独核对的BMP生成掩码，不导出原程序代码。"""
import argparse,hashlib,json,struct
from pathlib import Path
from th05_original_machine import MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();raw=a.main.read_bytes();assert hashlib.sha256(raw).hexdigest()==MAIN_SHA;header=struct.unpack_from('<H',raw,8)[0]*16
    metadata=json.loads((a.repo/'config/main_sprite_resources.json').read_text());lines=['-- 原TH05 MAIN内的独立BMP掩码；仅资源字节，不含执行代码。','return {']
    for row in metadata['resources']:
        if row['name']not in('pointnum','sparks'):continue
        data=raw[header+row['start']:header+row['end']];assert hashlib.sha256(data).hexdigest()==row['original_pixel_table_sha256'];lines.append(row['name']+'="'+data.hex()+'",')
    lines.append('}');(ROOT/'mod/GAME/original/pc98/th05_graphics_masks.lua').write_text('\n'.join(lines)+'\n')
if __name__=='__main__':main()
