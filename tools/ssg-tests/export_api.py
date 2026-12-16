#!/usr/bin/env python3
"""同步供LuaJIT使用的C ABI声明；--check只检查，不写源码。"""
from pathlib import Path
import argparse
import re

ROOT=Path(__file__).resolve().parents[2]
def export(check=False):
    header=(ROOT/'native/ssg/bridge.h').read_text(encoding='utf-8')
    header=re.sub(r'#ifdef __cplusplus.*?#endif','',header,flags=re.S)
    header=re.sub(r'#[^\n]*','',header).replace('BRSSG_API','')
    path=ROOT/'mod/GAME/original/ssg/api.lua'
    text=path.read_text(encoding='utf-8');a=text.index('ffi.cdef[[\n')+len('ffi.cdef[[\n');b=text.index(']]end',a)
    expected=text[:a]+header+text[b:]
    if check:
        assert text==expected,'秋霜玉FFI声明未同步，请执行 tools/ssg-tests/export_api.py'
    else:
        path.write_text(expected,encoding='utf-8')

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--check',action='store_true');a=p.parse_args();export(a.check)
