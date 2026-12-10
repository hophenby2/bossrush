#!/usr/bin/env python3
"""从TH05已核对源码生成结算CP932字节串，并逐项核实原MAIN数据。"""
import argparse,hashlib,re
from pathlib import Path
from th05_original_machine import MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--main',type=Path,required=True);a=p.parse_args()
    data=a.main.read_bytes();assert hashlib.sha256(data).hexdigest()==MAIN_SHA
    source=a.repo/'src/main/stage/bonus_strings.cpp';rows=re.findall(r'const char near bonus_(\w+)_text\[\] = "([^"]*)";',source.read_text());assert len(rows)==21
    body=['-- TH05 bonus_strings.cpp；CP932内容逐项核对原MAIN.EXE。','return {']
    for name,text in rows:
        raw=text.encode('cp932');assert data.count(raw+b'\0')==1,(name,len(raw))
        body.append('    '+name+"='"+''.join('\\%03d'%b for b in raw)+"',")
    body.append('}');(ROOT/'mod/GAME/original/pc98/th05_bonus_text.lua').write_text('\n'.join(body)+'\n')
if __name__=='__main__':main()
