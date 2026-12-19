"""python -m tools.cave.export。原版程序、开发机路径和调试器均不进入运行包。"""
import argparse
import hashlib
from pathlib import Path
import struct
import ctypes as ct
from .graph import Graph,ROOT
from .emit import generate
from .textures import pack

def export(g):
    g.start()
    n=generate(g)
    cfg=g.cfg.copy()
    cfg.pop('actors')
    cfg['files']=n
    cfg['spawn']=0x115b0 if g.pc else 0x958a0 if g.ver=='v15' else 0x95870
    # 仅保留只读游戏表。跳转表按实际分支取值，不导出程序段。
    slices=[(0x1040c0,0x104108),(0x104550,0x107e00),(0x108000,0x108b00),(0x10a000,0x1166d8),
            (0x131b00,0x133800),(0x152000,0x153000),(0x161000,0x173300)] if g.pc else [
            (0xc800,0xf800),(0x62550,0x64200),(0x250100,g.cfg['gfx']),
            (0x310000 if g.ver=='v15' else 0x310a00,0x312a00),
            (0x351000,0x353100) if g.ver=='v15' else (0x344000,0x346100)]
    for p in sorted(g.tables):
        if slices[-1][1]==p:slices[-1]=(slices[-1][0],p+4)
        else:slices.append((p,p+4))
    result=['-- 由 tools/cave/export.py 生成，数据与控制器使用同一模块。','return {']
    result+=['%s=%d,'%item for item in cfg.items()]
    result.append('external={'+','.join(map(str,sorted(g.ext)))+'},')
    if not g.pc:
        start=0x8870 if g.ver=='v15' else 0x83d0
        result.append('weights={')
        for i in range(24,36):
            row=struct.unpack_from('>22f',g.img,start+i*88)
            result.append('{'+','.join(str(x) for x in row)+'},')
        result.append('},')
    result+=['tables={']
    for lo,hi in slices:
        for p in range(lo,hi,256):
            data=g.img[p:min(p+256,hi)]
            if any(data):result.append('[%d]="%s",'%(p,data.hex()))
    result.append('}}\n')
    (ROOT/'mod/GAME/cave'/g.ver/'data.lua').write_text('\n'.join(result),'utf8',newline='\n')
    print(g.ver,len(g.nodes),n)

def mapped_game(path):
    from ctypes import wintypes as w
    win=ct.WinDLL('kernel32',use_last_error=True)
    win.OpenProcess.restype=w.HANDLE
    win.OpenProcess.argtypes=(w.DWORD,w.BOOL,w.DWORD)
    win.ReadProcessMemory.argtypes=(w.HANDLE,w.LPCVOID,w.LPVOID,ct.c_size_t,w.LPVOID)
    win.QueryFullProcessImageNameW.argtypes=(w.HANDLE,w.DWORD,w.LPWSTR,ct.POINTER(w.DWORD))
    win.CloseHandle.argtypes=(w.HANDLE,)
    proc=win.OpenProcess(0x1010,0,int((path/'pid').read_text()))
    try:
        f=ct.create_unicode_buffer(1024)
        length=w.DWORD(len(f))
        assert win.QueryFullProcessImageNameW(proc,0,f,ct.byref(length)) and Path(f.value)==path/'xenia.exe'
        buf=ct.create_string_buffer(0x354000)
        for i in range(32,46):
            if win.ReadProcessMemory(proc,(1<<i)+0x88000000,buf,len(buf),None) and buf.raw[0x7116c:0x71170]==bytes.fromhex('4e800020'):
                return buf.raw
        raise ValueError('未找到已加载的游戏模块')
    finally:win.CloseHandle(proc)

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('version',choices=['v15','black','steam'])
    ap.add_argument('source',type=Path,help='Steam 原作目录或 Xbox 360 光盘与 DLC 所在目录')
    ap.add_argument('--session',type=Path,help='已在独立 Xenia 工作目录加载相应模块的调试会话')
    ap.add_argument('--textures',type=Path,help='从 unpack.c 构建的本地动态库')
    args=ap.parse_args()
    if args.version=='steam':
        import pefile
        image=pefile.PE(str(args.source/'dat12.bin'),fast_load=True).get_memory_mapped_image()
        art=args.source
    else:
        image=mapped_game(args.session)
        if args.textures:
            if args.version=='v15':
                from tools.futari15.export import read_disc
                with next(args.source.glob('*.iso')).open('rb') as f:art=read_disc(f,'media/Rom/cg_v154.bin')
            else:art=next(args.source.rglob('cg_black.bin')).read_bytes()
    graph=Graph(args.version,image)
    export(graph)
    if args.textures:pack(graph,art,args.textures)
