#!/usr/bin/env python3
"""编译引擎原迭代器函数体与正式FFI模块，核对泛型for及回调变更。"""
from pathlib import Path
import argparse,platform,shlex,shutil,subprocess,tempfile

ROOT=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output',type=Path)
args=parser.parse_args()
temporary=None
if args.output:out=args.output.resolve();out.mkdir(parents=True,exist_ok=True)
else:temporary=tempfile.TemporaryDirectory(prefix='bossrush-iteration-access-');out=Path(temporary.name)
engine=ROOT/'android/.cache/LuaSTG-x/frameworks/LSTG'
def function(source,signature):
    start=source.index(signature);brace=source.index('{',start);depth=1;end=brace+1
    while depth:
        depth+=(source[end]=='{')-(source[end]=='}');end+=1
    return source[start:end]+'\n'
source=(engine/'Object/GameObjectManager.cpp').read_text(encoding='utf-8-sig')
(out/'iteration_methods.inc').write_text('\n'.join(function(source,s) for s in [
    'int GameObjectManager::NextObject(int groupId, int id)',
    'int GameObjectManager::NextObject(lua_State* L)',
    'int GameObjectManager::FirstObject(int groupId)']))
wrapper=(engine/'LuaWrapper/LW_Object.cpp').read_text(encoding='utf-8-sig')
(out/'iteration_factory.inc').write_text(function(wrapper,'LUA_REGISTER_FUNC_DEF(lstg, ObjList)'))
flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','luajit'],text=True))
subprocess.run([shutil.which('clang++') or 'c++','-std=c++17','-O2',
    '-dynamiclib' if platform.system()=='Darwin' else '-shared','-fPIC',
    '-I'+str(out),'-I'+str(ROOT/'android/native'),str(Path(__file__).with_name('object_iteration_access_fixture.cpp')),
    '-o',str(out/'android_iteration_fixture.so'),*flags],check=True)
subprocess.run([shutil.which('luajit'),'android/tests/check_object_iteration_access.lua',str(out)],cwd=ROOT,check=True)
