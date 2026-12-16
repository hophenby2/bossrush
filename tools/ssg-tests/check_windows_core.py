#!/usr/bin/env python3
"""交叉编译 Windows x64 LuaJIT 测试程序，核对内嵌秋霜玉与上游对照库。"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import subprocess
from build_native import ROOT, inputs

# 通过与 Sub 相同的 ffi.C 调用主程序导出。全部读写留在本次测试目录。
HOST = r'''#include <lua.hpp>
#include <cstdio>
int main(int n,char** argv) {
    auto* L=luaL_newstate();luaL_openlibs(L);lua_newtable(L);
    for(int i=1;i<n;++i) { lua_pushstring(L,argv[i]);lua_rawseti(L,-2,i-1); }
    lua_setglobal(L,"arg");
    int result=luaL_dofile(L,argv[1]);
    if(result) std::fprintf(stderr,"%s\n",lua_tostring(L,-1));
    lua_close(L);
    return result;
}
'''
CALLBACKS = """local function read(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
print('弹池回调次数',dofile('ssg.lua')(read,false))
"""


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--luajit-src',type=Path,required=True,help='含 lua.hpp 和 Windows x64 lua51.dll 的目录')
    ap.add_argument('--out',type=Path,required=True)
    ap.add_argument('--cxx',default='x86_64-w64-mingw32-g++')
    ap.add_argument('--jobs',type=int,default=6)
    args=ap.parse_args()
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=False)
    jit=args.luajit_src.resolve()
    shutil.copy2(jit/'lua51.dll',out)
    for name in ('mod/GAME/original/ssg','Resources/SSG/data'):
        shutil.copytree(ROOT/name,out/name)
    shutil.copy2(ROOT/'mod/GAME/original/rogue_affix_bridge.lua',out/'mod/GAME/original')
    shutil.copy2(ROOT/'windows/tests/ssg.lua',out)
    for name in ('check_core.lua','check_differential.lua'):
        shutil.copy2(Path(__file__).with_name(name),out)
    (out/'main.cpp').write_text(HOST,encoding='utf-8')
    (out/'callbacks.lua').write_text(CALLBACKS,encoding='utf-8')
    for oracle in (False,True):
        work=out/('reference' if oracle else 'embedded')
        files,includes=inputs(work,oracle)
        if not oracle:files.append(out/'main.cpp')
        def compile_one(src):
            obj=work/(src.stem+'.o')
            subprocess.run([args.cxx,'-std=c++23','-O2','-fno-strict-aliasing','-DHATOYAMA_API_LIB',
                '-DWIN32','-DNDEBUG','-DNOMINMAX',*['-I'+str(p) for p in includes+[jit]],'-c',src,'-o',obj],check=True)
            return obj
        with ThreadPoolExecutor(args.jobs)as pool:
            objects=list(pool.map(compile_one,files))
        link=['-shared','-o','oracle.dll'] if oracle else ['lua51.dll','-o','ssg.exe']
        subprocess.run([args.cxx,'-static',*objects,*link],cwd=out,check=True)
    env=os.environ.copy()
    env.pop('BOSSRUSH_SSG_LIBRARY',None)
    launcher=[]
    if os.name!='nt':
        env.update(WINEPREFIX=str(out/'wine'),WINEDEBUG='-all',MVK_CONFIG_LOG_LEVEL='0',
                   WINEDLLOVERRIDES='mscoree,mshtml=')
        launcher=['wine']
    for cmd in (['callbacks.lua'],['check_core.lua','core.json'],
                ['check_differential.lua','oracle.dll','diff.json']):
        subprocess.run([*launcher,out/'ssg.exe',*cmd],cwd=out,env=env,check=True)
    core=json.loads((out/'core.json').read_bytes())
    diff=json.loads((out/'diff.json').read_bytes())
    assert core['cases']==224 and core['flows']==1344
    assert diff['passed'] and len(diff['routes'])==150
    print('Windows 核心逐帧对照通过',diff['frames'])


if __name__=='__main__':
    main()
