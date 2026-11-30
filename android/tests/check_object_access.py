#!/usr/bin/env python3
"""提取真实属性分支，核对 FFI 调用及稳定 luaID；仅运行本机 Windows 夹具。"""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--out',type=Path,required=True)
p.add_argument('--luajit',type=Path,required=True)
p.add_argument('--vcvars',type=Path,required=True)
a=p.parse_args()
out=a.out.resolve();out.mkdir(parents=True,exist_ok=False)
engine=ROOT/'android/.cache/LuaSTG-x/frameworks/LSTG'
source=(engine/'Object/GameObjectManager.cpp').read_text(encoding='utf-8-sig')
read=source[source.index('int GameObjectManager::GetAttr('):source.index('int GameObjectManager::SetAttr(')]
write=source[source.index('int GameObjectManager::SetAttr('):source.index('int GameObjectManager::BindNode(')]
properties={'rot':'ROT','omiga':'OMEGA','timer':'TIMER','vx':'VX','vy':'VY','ax':'AX','ay':'AY',
    'hide':'HIDE','bound':'BOUND','navi':'NAVI','colli':'COLLI','hscale':'HSCALE','vscale':'VSCALE','dx':'DX','dy':'DY','ani':'ANI'}
def cases(text):
    rows=[]
    for enum in properties.values():
        start=text.index('case GameObjectProperty::'+enum+':')
        end=text.index('case GameObjectProperty::',start+5)
        rows.append(text[start:end])
    return '\n'.join(rows)
(out/'old_get_cases.inc').write_text(cases(read),encoding='utf-8')
(out/'old_set_cases.inc').write_text(cases(write),encoding='utf-8')
enums=','.join(properties.values())+',LAYER,IMG,_KEY_NOT_FOUND=-1,UNKNOWN=_KEY_NOT_FOUND'
lookup=','.join('{"'+k+'",GameObjectProperty::'+v+'}' for k,v in {**properties,'layer':'LAYER','img':'IMG'}.items())
(out/'selected_properties.inc').write_text('enum class GameObjectProperty {'+enums+'};\n'
    'static std::unordered_map<std::string,GameObjectProperty> propertyMap={'+lookup+'};\n'
    'static GameObjectProperty GameObjectPropertyHash(const char* s){auto it=propertyMap.find(s);'
    'return it==propertyMap.end()?GameObjectProperty::UNKNOWN:it->second;}\n',encoding='utf-8')
compat=(ROOT/'android/native/compat.cpp').read_text(encoding='utf-8')
kernel=compat[compat.index('static void androidProjectBullet('):compat.index('// 移植弹体一次提交最终')]
(out/'project_kernel.inc').write_text(kernel,encoding='utf-8')
render=compat[compat.index('static void androidSubmitObjectSprite('):compat.index('// 保持 AndroidRenderSprite 的精度')]
(out/'render_kernel.inc').write_text(render,encoding='utf-8')
reference_commit='be80cddc28aa68d6a0292e81176ef22cf64b4095'
old_compat=subprocess.check_output(['git','show',reference_commit+':android/native/compat.cpp']).decode('utf-8')
entry=old_compat[old_compat.index('LUA_REGISTER_FUNC_DEF(lstg, AndroidRenderObjectSprite)'):old_compat.index('LUA_REGISTER_FUNC_DEF(lstg, GetSuperPause)')]
(out/'old_render_entry.inc').write_text(entry,encoding='utf-8')
headers=ROOT/'android/.cache/LuaJIT-c4b1e2f73a2e10fbcc637fcec474f639c38daafe/src'
exports=out/'exports.txt'
cmd=out/'exports.cmd'
cmd.write_text('@echo off\ncall "'+str(a.vcvars)+'" >nul\ndumpbin /exports "'+str(a.luajit.parent/'lua51.dll')+'" > "'+str(exports)+'"\n',encoding='utf-8')
subprocess.run(['cmd','/d','/c',str(cmd)],check=True)
names=re.findall(r'^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]+\s+(lua\w+)(?:\s*=.*)?\s*$',exports.read_text(),re.M)
assert len(names)>80,'Lua DLL 导出表不完整'
definition=out/'lua51.def';definition.write_text('LIBRARY lua51.dll\nEXPORTS\n'+'\n'.join(names)+'\n')
cmd=out/'build.cmd'
cmd.write_text('@echo off\ncall "'+str(a.vcvars)+'" >nul\n'
    'lib /nologo /def:"'+str(definition)+'" /machine:x64 /out:"'+str(out/'lua51.lib')+'"\n'
    'if errorlevel 1 exit /b 1\n'
    'cl /nologo /std:c++17 /O2 /utf-8 /LD /DLUA_BUILD_AS_DLL /I"'+str(headers)+'" /I"'+str(out)+'" '
    '/I"'+str(ROOT/'android/native')+'" /Fo:"'+str(out/'fixture.obj')+'" "'+str(ROOT/'android/tests/object_access_fixture.cpp')+'" '
    '/link "'+str(out/'lua51.lib')+'" /OUT:"'+str(out/'android_object_fixture.dll')+'" /IMPLIB:"'+str(out/'fixture.lib')+'"\n',encoding='utf-8')
with (out/'build.log').open('wb') as log:
    subprocess.run(['cmd','/d','/c',str(cmd)],stdout=log,stderr=subprocess.STDOUT,check=True)
order_check=subprocess.run([str(a.luajit),'android/tests/check_source_draw_order.lua',str(out)],cwd=ROOT,
    stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=60)
(out/'source-draw-order.log').write_bytes(order_check.stdout)
if order_check.returncode:raise RuntimeError(order_check.stdout.decode('utf-8','replace'))
print(order_check.stdout.decode('utf-8','replace').strip(),flush=True)
kernel32=ctypes.WinDLL('kernel32',use_last_error=True)
kernel32.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
kernel32.SetProcessAffinityMask.restype=ctypes.c_int
runs=[]
for i,mode in enumerate(['old','ffi','ffi','old','old','ffi']):
    proc=subprocess.Popen([str(a.luajit),'android/tests/check_object_access.lua',str(out),mode],cwd=ROOT,
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    assert kernel32.SetProcessAffinityMask(int(proc._handle),1)
    raw=proc.communicate(timeout=180)[0];(out/(str(i)+'-'+mode+'.log')).write_bytes(raw)
    text=raw.decode('utf-8','replace')
    if proc.returncode:raise RuntimeError(text[-3000:])
    row={'mode':mode}
    for name,value in re.findall(r'([A-Z_]+)=([\d.]+)',text):row[name]=float(value)
    runs.append(row)
    print(text.strip(),flush=True)
assert len({r['CHECKSUM'] for r in runs})==1,'属性读写循环的最终数值改变'
assert all(r['STOPS']>0 for r in runs if r['mode']=='ffi'),'FFI 热路径未生成编译轨迹'
runtime=[]
for i,mode in enumerate(['old','ffi','ffi','old']):
    proc=subprocess.Popen([str(a.luajit),'tools/th39-tests/profile_object_access.lua',str(out),mode,str(out)],cwd=ROOT,
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    assert kernel32.SetProcessAffinityMask(int(proc._handle),1)
    raw=proc.communicate(timeout=180)[0];(out/('runtime-'+str(i)+'-'+mode+'.log')).write_bytes(raw)
    text=raw.decode('utf-8','replace')
    if proc.returncode:raise RuntimeError(text[-3000:])
    match=re.search(r'OBJECT_BACKEND=(\w+) FRAMES=(\d+) UPDATE_MS=([\d.]+) PEAK=(\d+)',text)
    assert match,'实际弹幕脚本没有生成记录'
    runtime.append(dict(mode=mode,frames=int(match[2]),update_ms=float(match[3]),peak=int(match[4])))
    print(match[0],flush=True)
assert (out/'objects-old-trajectory.txt').read_bytes()==(out/'objects-ffi-trajectory.txt').read_bytes(),'真实弹幕脚本的弹数或轨迹改变'
result={'scope':'本机 x64 实际 Lua C 元方法与正式 FFI 内核；组件为存储桩，不是 Android 整帧实测',
    'reference_render_commit':reference_commit,
    'runs':runs,'runtime':runtime,'trajectories_equal':True,'sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in
    [ROOT/'android/lua/object_access.lua',ROOT/'android/native/object_access.inc',ROOT/'android/native/compat.cpp']}}
(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print('PASS '+str(out/'result.json'))
