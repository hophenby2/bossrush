#!/usr/bin/env python3
"""全部上游震动状态与完整像素范围核对。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_playfield_shake');rows=list(module.fixtures());files=[src/'playfield_shake_checks.cpp',src/'playfield_shake.cpp']
    with tempfile.TemporaryDirectory(prefix='th04-shake-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-I',str(src),*map(str,files),'-o',str(exe)],check=True)
        fixture=tmp/'fixtures.txt';fixture.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));trace=tmp/'oracle.txt';subprocess.run([str(exe),str(fixture),str(trace)],check=True);subprocess.run([str(exe)],check=True)
        got=subprocess.check_output(['luajit','tools/official-six/check_th04_shake.lua',str(fixture)],cwd=ROOT,text=True);want=trace.read_text();assert want.split()==got.split(),'震动全部状态/有序移动不同'
    files +=[src/'verify_playfield_shake.py',ROOT/'mod/GAME/original/pc98/th04_shake.lua',ROOT/'tools/official-six/check_th04_shake.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),pixel_cases=72,pixel_comparisons=72*640*400,trace_sha256=hashlib.sha256(want.encode()).hexdigest(),scope='CPU全部上游状态向量及72组索引/RGBA完整像素来源不变量，覆盖先横后纵、滚动和空出边缘保留；非实际EGC/Metal设备。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-shake.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04震动对照通过',len(rows),'组，18432000像素范围')
if __name__=='__main__':main()
