#!/usr/bin/env python3
"""在独立数据目录检查原生封包的索引、枚举、加密与卸载重载。"""
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import tempfile
import zipfile
from windows_dat import create_dat

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--engine',type=Path,default=ROOT/'LuaSTGSub.exe')
    args=parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='bossrush-archive-') as temporary:
        work=Path(temporary)
        shutil.copy2(args.engine,work/'LuaSTGSub.exe')
        for name in ['d3dcompiler_47.dll','xaudio2_9redist.dll']:shutil.copy2(ROOT/name,work/name)
        create_dat(work/'a.dat',{}, {'目录/甲.txt':'中文\0尾'.encode(),
            'shared.txt':b'A','Case.txt':b'case','empty.txt':b''})
        create_dat(work/'b.dat',{}, {'shared.txt':b'B'})
        with zipfile.ZipFile(work/'plain.zip','w',compression=zipfile.ZIP_DEFLATED) as archive:
            archive.writestr('folder/',b'');archive.writestr('folder/plain.txt',b'plain')
        with zipfile.ZipFile(work/'empty.zip','w'):pass
        shutil.copy2(ROOT/'windows/tests/archive_index.lua',work/'core.lua')
        startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
        process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
        try:process.wait(timeout=30)
        except subprocess.TimeoutExpired:
            process.kill();process.wait()
            raise RuntimeError((work/'engine.log').read_text(encoding='utf-8',errors='replace')[-2500:])
        assert process.returncode==0,process.returncode
        data=json.loads((work/'result.json').read_text());assert data['ok'],data
        print('原生封包检查通过：中文/二进制/空文件、斜线与大小写、枚举、覆盖优先级、卸载重载、密码及空包')


if __name__=='__main__':main()
