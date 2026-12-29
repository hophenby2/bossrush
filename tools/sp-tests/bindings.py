"""从 ph3sx 的函数注册表和本机 DNH 包校验或生成解释器绑定。"""
import argparse
from pathlib import Path
import re
from import_game import ROOT, OUT


def script_names():
    names=set()
    with (OUT/'script.bin').open('rb') as pack:
        while header:=pack.readline():
            key,size=header.decode().strip().split('\t')
            data=pack.read(int(size))
            if key.endswith('.dnh') and not key.startswith('title/scene'):
                names.update(re.findall(r'\b[a-zA-Z_]\w*\b',data.decode()))
    return names


def tables(engine):
    src=engine/'source'
    files=[*(src/'TouhouDanmakufu/Common').glob('*Script*.cpp'),
           *(src/'GcLib/directx').glob('*Script*.cpp'),src/'GcLib/gstd/ScriptClient.cpp']
    names=script_names()
    functions=set()
    constants=set()
    for f in files:
        code=f.read_text(errors='ignore')
        for name,arity in re.findall(r'^\s*\{\s*"(\w+)"\s*,\s*\w+::\w+(?:<[^>]*>)?\s*,\s*(-?\d+)',code,re.M):
            if name in names:functions.add((name,int(arity)))
        constants.update(set(re.findall(r'^\s*constant\("(\w+)"',code,re.M))&names)
    # The shipped version includes this legacy item API.
    functions.add(('ObjItem_SetAutoCollectEnable',2))
    root=ROOT/'native/bsm'
    base=(root/'bindings.inc').read_text()+(root/'hsob.inc').read_text()
    existing=set(re.findall(r'PH3_\w+\((\w+)',base))
    extra=sorted({name for name,_ in functions}-constants-existing)
    yield root/'sx/extra.inc',(
        ''.join(f'SX_CONST({k})\n' for k in sorted(constants-existing))+
        ''.join(f'SX_FUNC({k})\n' for k in extra))
    yield root/'sx/functions.inc',(
        ''.join(f'SX_CONST({k})\n' for k in sorted(constants))+
        ''.join(f'SX_FUNC({k},{n})\n' for k,n in sorted(functions)))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('engine',type=Path)
    parser.add_argument('--write',action='store_true',help='更新注册表，省略时只校验')
    args=parser.parse_args()
    for path,expected in tables(args.engine):
        if args.write:path.write_bytes(expected.encode())
        if path.read_bytes()!=expected.encode():raise SystemExit(f'{path.name} 与输入不匹配')
        print(path.name,len(expected.splitlines()))
