#!/usr/bin/env python3
"""从原CP932奖金文字定义导出准确字节；不转写或翻译原文本。"""
import argparse,hashlib,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();source=a.repo/'src/main/shiftjis/bonus_d.hpp'
    pairs=re.findall(rb'shiftjis_t\s+(BONUS_\w+)\[\]\s*=\s*"([^"]*)";',source.read_bytes());assert len(pairs)==13
    rows=['-- 原CP932 bonus_d.hpp字节；由export_th02_bonus.py生成。','-- SHA256 '+hashlib.sha256(source.read_bytes()).hexdigest(),'return{']
    for name,raw in pairs:rows.append(name.decode()+'="'+''.join('\\%03d'%n for n in raw)+'",')
    rows.append('}');(ROOT/'mod/GAME/original/2/bonus_text.lua').write_text('\n'.join(rows)+'\n');print('TH02奖金标签导出',len(pairs))
if __name__=='__main__':main()
