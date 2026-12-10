#!/usr/bin/env python3
"""导出TH02原关卡/BGM标题的CP932字节。"""
import argparse,hashlib,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();source=a.repo/'src/main/shiftjis/main.hpp';pairs=dict(re.findall(rb'^#define\s+(\w+)\s+"([^"]*)"',source.read_bytes(),re.M))
    groups={'stage':[pairs[f'STAGE{i}_TITLE'.encode()]for i in range(1,6)]+[pairs[b'EXTRA_TITLE']],'bgm':[pairs[f'BGM_TITLE_{i:02}'.encode()]for i in range(2,14)]}
    rows=['-- 原main.hpp的CP932标题字节；export_th02_titles.py生成。','-- SHA256 '+hashlib.sha256(source.read_bytes()).hexdigest(),'return{']
    for key,values in groups.items():rows.append(key+'={'+','.join('"'+''.join('\\%03d'%b for b in raw)+'"'for raw in values)+'},')
    rows.append('}');(ROOT/'mod/GAME/original/2/title_text.lua').write_text('\n'.join(rows)+'\n')
if __name__=='__main__':main()
