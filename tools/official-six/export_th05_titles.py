#!/usr/bin/env python3
"""生成TH05舞/雪原BGM标题，逐字节核对MAIN与title_bank.c。"""
import argparse,hashlib,re
from pathlib import Path
from th05_original_machine import MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--main',type=Path,required=True);a=p.parse_args();raw=a.main.read_bytes();assert hashlib.sha256(raw).hexdigest()==MAIN_SHA
    strings=re.findall(r'"([^"\n]+)"',(a.repo/'src/main/boss/mai_yuki/title_bank.c').read_text());titles=[s for s in strings if 'Crimson Dead' in s or 'Judas Kiss' in s];assert len(titles)==2
    lines=['-- TH05 mai_yuki/title_bank.c；已核对原MAIN CP932字节。','return {']
    for name,s in zip(('yuki','mai'),titles):
        data=s.encode('cp932');assert raw.count(data+b'\0')==1;lines.append("    "+name+"='"+''.join('\\%03d'%v for v in data)+"',")
    lines.append('}');(ROOT/'mod/GAME/original/pc98/th05_titles.lua').write_text('\n'.join(lines)+'\n')
if __name__=='__main__':main()
