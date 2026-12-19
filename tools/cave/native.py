"""仅使用独立 Windows 检查目录，隐藏窗口并保存截图。"""
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

root=Path(__file__).resolve().parents[2]
folder=root/'windows/build'
folder.mkdir(exist_ok=True,parents=True)
work=Path(tempfile.mkdtemp(prefix='cave-check-',dir=folder))
print(work,flush=True)
runpy.run_path(str(root/'tools/th3x-tests/native_engine.py'))['prepare'](work)
shutil.copy2(Path(__file__).with_suffix('.lua'),work/'native_test.lua')
startup=subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow=subprocess.SW_HIDE
for key in sys.argv[1:] or ['v15_160','black_216','steam_192']:
    subprocess.run([str(work/'LuaSTGSub.exe')],cwd=work,env=dict(os.environ,CAVE_KEY=key),
                   check=True,timeout=150,startupinfo=startup)
    errors=(work/'native-boot.log').read_text('utf8')
    if errors:raise RuntimeError(errors)
    text=(work/(key+'.log')).read_text('utf8')
    print(key,text,flush=True)
    if not text.splitlines()[-1].startswith('结束 '):raise RuntimeError(key)
