#!/usr/bin/env python3
"""以原始MAIN.EXE执行全部对话，核对Lua请求顺序与跨场景游标。"""
import argparse,hashlib,json,sys,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--repo',type=Path,required=True);p.add_argument('--target',type=Path,required=True)
    p.add_argument('--hdi',type=Path,required=True);p.add_argument('--output-dir',type=Path,required=True)
    a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip()
    assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    assert hashlib.sha256(a.target.read_bytes()).hexdigest()=='077440a3c4e9ab52e72e9bae411276c47edc11995b5c2b83dfc83fbc039dc58b'
    a.output_dir.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='th04-dialog-')as raw:
        exe=Path(raw)/'lua-dialog'
        import shlex
        exe.write_text('#!/bin/sh\ncd '+shlex.quote(str(ROOT))+'\nexec luajit tools/official-six/check_th04_dialog.lua "$@"\n');exe.chmod(0o755)
        # 上游FAT入口固定另一份归档；保持CPU探针不变，显式提供本项目已核验归档的同名成员。
        fixture=Path(raw)/'assets';fixture.mkdir()
        export=Path(raw)/'export.lua'
        export.write_text("local A=dofile('mod/GAME/original/pc98/assets.lua');local a=A.new(4);for k in pairs(a.source)do if k:match('^a1/')then local f=assert(io.open(arg[1]..'/'..k:sub(4),'wb'));f:write(A.read(a,k));f:close()end end")
        subprocess.run(['luajit',str(export),str(fixture)],cwd=ROOT,check=True)
        sys.path.insert(0,str(src));import verify_dialog
        if not hasattr(verify_dialog.unicorn.unicorn,'_uc'):
            from unicorn.unicorn_py3.unicorn import uclib
            verify_dialog.unicorn.unicorn._uc=uclib
        verify_dialog.main_assets=lambda hdi:{f.name:f.read_bytes()for f in fixture.iterdir()}
        saved=sys.argv
        try:
            sys.argv=[str(src/'verify_dialog.py'),'--target',str(a.target),'--hdi',str(a.hdi),'--exe',str(exe),'--output-dir',str(a.output_dir)]
            verify_dialog.main()
        finally:sys.argv=saved
    receipt=json.loads((a.output_dir/'receipt.json').read_text())
    files=[src/'dialog.cpp',src/'dialog.hpp',src/'verify_dialog.py',ROOT/'mod/GAME/original/pc98/th04_dialog.lua',ROOT/'tools/official-six/check_th04_dialog.lua',Path(__file__)]
    receipt['upstream_commit']=head;receipt['sha256']={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files}
    receipt['asset_manifest_sha256']=hashlib.sha256((ROOT/'tools/official-six/pc98-raw-4-manifest.json').read_bytes()).hexdigest()
    receipt['limits']='原版CPU对照完整请求及游标；原始输入、等待、图形、音频调用由上游探针拦截。非完整原生会话、非物理PC-98显示验证。'
    (ROOT/'tools/official-six/verification-th04-dialog.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
