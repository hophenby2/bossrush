"""Link ph3 directly into a Windows LuaJIT host and execute the shipped FFI declarations."""
import argparse
from pathlib import Path
import os
import shutil
import subprocess
import sys
from export import ROOT

sys.path.insert(0,str(ROOT/'tools/ssg-tests'))
from check_windows_core import HOST

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--luajit-src',type=Path,required=True)
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--sp',action='store_true')
    parser.add_argument('--hsob',action='store_true')
    parser.add_argument('--chapters',action='store_true')
    parser.add_argument('--cxx',default='x86_64-w64-mingw32-g++')
    args=parser.parse_args()
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=False)
    jit=args.luajit_src.resolve()
    shutil.copy2(jit/'lua51.dll',out)
    (out/'host.cpp').write_text(HOST)
    for name in ['mod/GAME/original/ssg/api.lua','mod/GAME/original/bsm/api.lua',
                 'Resources/SP/script.bin' if args.sp else 'Resources/HSOB/script.bin' if args.hsob else 'Resources/BSM/script.bin','tools/bsm-tests/check_core.lua']:
        (out/name).parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(ROOT/name,out/name)
    subprocess.run([args.cxx,'-std=c++17','-O2','-static','-DNOMINMAX','-Wno-deprecated-declarations',
                    '-I'+str(jit),'host.cpp',*sorted((ROOT/'native/bsm').rglob('*.cpp')),
                    'lua51.dll','-o','bsm.exe'],cwd=out,check=True)
    env=os.environ.copy()
    env.pop('BOSSRUSH_SSG_LIBRARY',None)
    env['BOSSRUSH_SP_TEST']='1' if args.sp else '0'
    env['BOSSRUSH_HSOB_TEST']='1' if args.hsob else '0'
    launcher=[]
    if os.name!='nt':
        launcher=['wine']
        env.update(WINEPREFIX=str(out/'wine'),WINEDEBUG='-all',MVK_CONFIG_LOG_LEVEL='0',WINEDLLOVERRIDES='mscoree,mshtml=')
    host=[*launcher,out/'bsm.exe','tools/bsm-tests/check_core.lua']
    subprocess.run(host,env=env,cwd=out,check=True)
    if args.chapters:
        for stage in range(1,9 if args.sp else 8 if args.hsob else 7):
            result=subprocess.run([*host,str(stage)],env=env,cwd=out,check=True,stdout=subprocess.PIPE)
            (out/f'win-stage{stage}.log').write_bytes(result.stdout)
            print(result.stdout.decode().strip(),flush=True)
