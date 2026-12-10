#!/usr/bin/env python3
"""按TH04上游固定来源导出FREECG98字模，不依赖本机字符ROM。"""
import argparse,hashlib,json,struct
from pathlib import Path
from urllib.request import urlopen
ROOT=Path(__file__).resolve().parents[2]
URL='https://raw.githubusercontent.com/joncampbell123/dosbox-x/997f616e0886a835fc3660f2b935688f17f20d42/contrib/fonts/FREECG98.BMP'
SHA='91d75314ac4f940ab13b3c33fb260ef1713865d025a94f09f6814a72e47dfa87'
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--input',type=Path);a=p.parse_args()
    data=a.input.read_bytes()if a.input else urlopen(URL,timeout=40).read();assert hashlib.sha256(data).hexdigest()==SHA,'FREECG98与上游固定哈希不一致'
    assert data[:2]==b'BM'and struct.unpack_from('<I',data,14)[0]==40 and struct.unpack_from('<iiHHI',data,18)==(2048,2048,1,1,0)
    offset=struct.unpack_from('<I',data,10)[0];bitmap=data[offset:offset+524288];assert len(bitmap)==524288
    output=ROOT/'mod/GAME/original/4/font_bitmap.lua';output.write_text('-- DOSBox-X FREECG98固定字模；来源和许可沿上游字体发行，见pc98-font-manifest.json。\nreturn {format=1,bitmap="'+bitmap.hex()+'"}\n')
    report=dict(source_url=URL,source_sha256=SHA,source_size=len(data),bitmap_sha256=hashlib.sha256(bitmap).hexdigest(),output=str(output.relative_to(ROOT)),output_sha256=hashlib.sha256(output.read_bytes()).hexdigest(),exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),scope='与N0zoM1z0/th04 port64/prepare_assets.py相同的FREECG98字模；保留底部向上2048×2048单色BMP像素。')
    (ROOT/'tools/official-six/pc98-font-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('PC-98字模导出',len(bitmap),'字节')
if __name__=='__main__':main()
