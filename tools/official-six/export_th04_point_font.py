#!/usr/bin/env python3
"""从原始MAIN离线提取分数数字字库，不在运行包内执行或读取EXE。"""
import argparse,hashlib,json,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);a=p.parse_args();raw=a.main.read_bytes();digest=hashlib.sha256(raw).hexdigest()
    assert len(raw)==156258 and digest=='077440a3c4e9ab52e72e9bae411276c47edc11995b5c2b83dfc83fbc039dc58b','TH04 MAIN身份不一致'
    at=6144+0x2134*16+0x098a;rows=[]
    for glyph in range(12):
        row=[raw[at+glyph*128+y*2]for y in range(8)];rows.append(row)
        for y,value in enumerate(row):
            for shift in range(8):assert struct.unpack_from('<H',raw,at+glyph*128+shift*16+y*2)[0]==value>>shift|((value<<(8-shift)&255)<<8)
    output=ROOT/'mod/GAME/original/4/point_font.lua';output.write_text('-- TH04原始MAIN数字字库，由export_th04_point_font.py提取；已核对全部预移位像素。\nreturn{\n'+''.join('    ['+str(i)+']={[0]='+','.join(map(str,row))+'},\n'for i,row in enumerate(rows))+'}\n')
    report=dict(main_sha256=digest,source_owner='N0zoM1z0/th04 port64/point_numbers.cpp Font',offset=at,glyphs=12,rows=8,output_sha256=hashlib.sha256(output.read_bytes()).hexdigest(),exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/th04-point-font-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04分数数字字库导出：12字形，全部预移位数据核对通过')
if __name__=='__main__':main()
