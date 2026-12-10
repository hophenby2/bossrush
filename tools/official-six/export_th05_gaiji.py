#!/usr/bin/env python3
"""从用户原ZUN.COM的独立-G成员导出原8192字节外字数据。"""
import argparse,hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--zun',type=Path,required=True);a=p.parse_args();raw=a.zun.read_bytes();child=raw[0x2488:0x4541];assert len(child)==8377 and hashlib.sha256(child).hexdigest()=='b27d83dffa8d2bc9716a5e8cf135b95e181e67b1e34bb8cbbf28aa057153f6d8'
    font=child[0xb9:0x20b9];assert len(font)==8192
    target=ROOT/'mod/GAME/original/5/gaiji.lua';target.write_text('-- 原ZUN.COM -G成员的独立外字位图；不包含执行代码。\nreturn {format=1,sha256="'+hashlib.sha256(font).hexdigest()+'",hex="'+font.hex()+'"}\n')
    (ROOT/'tools/official-six/th05-gaiji-source.json').write_text(json.dumps(dict(source='ZUN.COM/-G',zun_sha256=hashlib.sha256(raw).hexdigest(),child_sha256=hashlib.sha256(child).hexdigest(),offset=0x2488+0xb9,size=len(font),font_sha256=hashlib.sha256(font).hexdigest()),ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
