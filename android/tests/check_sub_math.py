#!/usr/bin/env python3
"""本机编译旧数学 C 入口，与锁定 Sub 源码和新兼容层对照；不使用 ADB。"""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--luajit', type=Path, required=True)
parser.add_argument('--out', type=Path, required=True)
parser.add_argument('--sub-engine', type=Path, default=ROOT/'windows/build/official-sub')
parser.add_argument('--vcvars', type=Path)
args = parser.parse_args()
if os.name != 'nt':
    parser.error('旧 C 入口对照夹具当前使用 Windows 编译器；不是安卓原生检查')
out = args.out.resolve()
out.mkdir(parents=True, exist_ok=False)
engine = args.sub_engine.resolve()
lock = json.loads((ROOT/'windows/engine.lock.json').read_text(encoding='utf-8'))
head = subprocess.check_output(['git','-C',str(engine),'rev-parse','HEAD'], text=True).strip()
if head != lock['commit']:
    raise RuntimeError('参考 Sub 源码没有对应 windows/engine.lock.json')
for relative in ['engine/embedded-script/luastg/math.lua','engine/embedded-script/luastg/GameObject.lua']:
    expected=subprocess.check_output(['git','-C',str(engine),'show','HEAD:'+relative]).decode('utf-8').replace('\r\n','\n')
    if (engine/relative).read_text(encoding='utf-8')!=expected:
        raise RuntimeError('参考 Sub 数学脚本存在本地修改：'+relative)
vcvars = args.vcvars
if not vcvars:
    vswhere = Path(os.environ['ProgramFiles(x86)'])/'Microsoft Visual Studio/Installer/vswhere.exe'
    installation = subprocess.check_output([str(vswhere),'-latest','-property','installationPath'],text=True).strip()
    vcvars = Path(installation)/'VC/Auxiliary/Build/vcvars64.bat'
source = ROOT/'android/tests/native_math_reference.c'
script = out/'build-reference.cmd'
script.write_text('@echo off\ncall "'+str(vcvars)+'" >nul\nif errorlevel 1 exit /b 1\n'
    'cl /nologo /O2 /utf-8 /LD /Fo:"'+str(out/'reference.obj')+'" "'+str(source)+'" '
    '/link /OUT:"'+str(out/'android_math_reference.dll')+'" /IMPLIB:"'+str(out/'reference.lib')+'"\n', encoding='utf-8')
with (out/'build.log').open('wb') as log:
    subprocess.run(['cmd','/d','/c',str(script)],stdout=log,stderr=subprocess.STDOUT,check=True)

kernel = ctypes.WinDLL('kernel32',use_last_error=True)
kernel.SetProcessAffinityMask.argtypes = [ctypes.c_void_p,ctypes.c_size_t]
kernel.SetProcessAffinityMask.restype = ctypes.c_int
def run_lua(name, *words):
    process = subprocess.Popen([str(args.luajit.resolve()),*map(str,words)],cwd=ROOT,
                               stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    if not kernel.SetProcessAffinityMask(int(process._handle),1):
        process.terminate()
        raise ctypes.WinError(ctypes.get_last_error())
    raw = process.communicate(timeout=120)[0]
    (out/(name+'.log')).write_bytes(raw)
    text = raw.decode('utf-8','replace')
    if process.returncode:
        raise RuntimeError(text[-3000:])
    return text

text = run_lua('contracts','android/tests/check_sub_math.lua',engine,out)
summary = {line.split('=',1)[0]:float(line.split('=',1)[1])
           for line in (out/'sub-math-result.lua').read_text().splitlines()}
summary.update(scope='本机 Windows x64 数学接口及弹幕逻辑桩对照，不是 Android 原生运行',
               reference_sub_commit=head,process_affinity=1,runtime_runs=[])
# 交替后端并固定本进程的一个逻辑处理器，减少 P/E 核迁移造成的耗时波动。
for index,mode in enumerate(['native','sub','reference','sub','native','reference']):
    result = run_lua('runtime-'+str(index)+'-'+mode,'tools/th39-tests/profile_math_backend.lua',mode,out,out)
    match = re.search(r'MATH_BACKEND=(\w+) FRAMES=(\d+) UPDATE_MS=([\d.]+) PEAK=(\d+) JIT=(\w+)',result)
    if not match:
        raise RuntimeError('没有生成实际弹幕脚本的数学后端结果')
    summary['runtime_runs'].append(dict(mode=match[1],frames=int(match[2]),update_ms=float(match[3]),peak=int(match[4]),jit=match[5]))
summary['new_matches_sub_trajectory'] = ((out/'math-sub-trajectory.txt').read_bytes()==
                                          (out/'math-reference-trajectory.txt').read_bytes())
assert summary['new_matches_sub_trajectory'],'新接口与 Sub 数学路径的发弹或轨迹不同'
summary['sha256'] = {str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in
    [ROOT/'android/lua/sub_math.lua',ROOT/'android/lua/compat.lua',source,
     ROOT/'mod/GAME/th39/runtime.lua',ROOT/'tools/th39-tests/profile_math_backend.lua']}
(out/'result.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(text.strip())
print(json.dumps(summary['runtime_runs'],ensure_ascii=False))
print('PASS 新数学入口与 Sub 源码的 1800 帧弹数及轨迹一致；'+str(out/'result.json'))
