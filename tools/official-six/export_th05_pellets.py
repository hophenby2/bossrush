#!/usr/bin/env python3
"""从已固定原MAIN导出192字节BMP生成的移位掩码；不导出指令。"""
import argparse,hashlib,struct
from pathlib import Path
from th05_original_machine import MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);a=p.parse_args();raw=a.main.read_bytes();assert hashlib.sha256(raw).hexdigest()==MAIN_SHA
    header=struct.unpack_from('<H',raw,8)[0]*16;at=header+0x209d0+0xe4a;top=raw[at:at+128];bottom=raw[at+128:at+192];assert len(top)==128 and len(bottom)==64
    text='-- TH05原BMP编译的8方向移位掩码；原MAIN身份与常量区范围由导出工具固定。\nreturn {top_base=0x0e4a,bottom_base=0x0eca,\n'
    for name,data,width in(('top',top,16),('bottom',bottom,8)):
        text+=name+'={\n'
        for i in range(0,len(data),width):text+='    '+','.join(str(v)for v in data[i:i+width])+',\n'
        text+='},\n'
    text+='}\n';(ROOT/'mod/GAME/original/pc98/th05_pellet_masks.lua').write_text(text)
    print('TH05小玉掩码',hashlib.sha256(top+bottom).hexdigest(),len(top+bottom),'字节')
if __name__=='__main__':main()
