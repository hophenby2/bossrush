"""为用户的原版 Len'en ZIP 制作本机 Wine 启动应用，不修改原始脚本或存档。"""
import argparse
import hashlib
from pathlib import Path, PurePosixPath
import plistlib
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

ROOT=Path(__file__).resolve().parents[2]
TOOL=Path(__file__).resolve().parent


def prepare(archive,dist):
    with ZipFile(archive) as z:
        names=[n for n in z.namelist() if re.fullmatch(r'(?:[^/]+/)?Le0[123]\.exe',n,re.I)]
        if len(names)!=1:raise ValueError('未识别到唯一的 Le01.exe、Le02.exe 或 Le03.exe')
        entry=names[0]
        base=entry[:-8]
        code='Le0'+entry[-5]
        app=dist/(code+'.app')
        if app.exists():raise FileExistsError(f'{app} 已存在，请用 --out 指定新的输出目录')
        app.parent.mkdir(parents=True,exist_ok=True)
        with tempfile.TemporaryDirectory(dir=dist) as td:
            tmp=Path(td)/(code+'.app')
            contents=tmp/'Contents'
            resource=contents/'Resources'
            game=resource/'game'
            mac=contents/'MacOS'
            mac.mkdir(parents=True)
            game.mkdir(parents=True)
            for name in z.namelist():
                if not name.startswith(base) or name.endswith('/'):continue
                part=PurePosixPath(name[len(base):])
                if part.is_absolute() or '..' in part.parts or ':' in name or '\\' in name:raise ValueError(name)
                if name==entry:
                    path=game/(code+'.exe')
                elif str(part).lower()=='dat.led':path=game/'dat.led'
                elif part.parts[0].lower() in ('text_dat','text_img') and part.suffix.lower() in ('.png','.txt'):
                    path=game/part
                else:continue
                path.parent.mkdir(parents=True,exist_ok=True)
                with path.open('xb') as f,z.open(name) as src:shutil.copyfileobj(src,f)
            if not (game/'dat.led').is_file():raise ValueError('缺少原包的 dat.led')
            digest=hashlib.sha256((game/(code+'.exe')).read_bytes()).hexdigest()
            info=dict(CFBundleName=code,CFBundleDisplayName=code+' (Wine)',CFBundleExecutable=code,
                      CFBundleIdentifier='local.bossrush.'+code.lower(),CFBundlePackageType='APPL',LSUIElement=True)
            (contents/'Info.plist').write_bytes(plistlib.dumps(info))
            shell=mac/code
            shell.write_text((TOOL/'launch.zsh').read_text().replace('@GAME@',code),encoding='utf8')
            shell.chmod(0o755)
            shutil.copyfile(TOOL/'game.sb',resource/'game.sb')
            subprocess.run(['codesign','--force','--sign','-',tmp],check=True)
            tmp.rename(app)
            print(app,digest)
    return app,code


def smoke(app,code):
    with tempfile.TemporaryDirectory(prefix='br-le-test-') as td:
        work=Path(td).resolve()
        probe=work/'window.exe'
        subprocess.run(['x86_64-w64-mingw32-g++','-std=c++17','-municode','-static','-O2',
                        TOOL/'window.cpp','-o',probe],check=True)
        # Read only the isolated prefix's D3D9 diagnostics. No global input or screen capture.
        with tempfile.TemporaryFile() as trace:
            proc=subprocess.run([app/'Contents/MacOS'/code,'--window-test',work],stderr=trace,timeout=300)
            trace.seek(0)
            presents=draws=0
            for line in trace:
                line=line.lower()
                if b':trace:d3d9:' not in line:continue
                if b'_present ' in line:presents+=1
                if b'_drawprimitive' in line or b'_drawindexedprimitive' in line:draws+=1
            print(f'Direct3D 9 Present={presents} draw={draws}',flush=True)
            proc.check_returncode()
            if presents<600 or draws<600:raise RuntimeError('没有观察到持续的 Direct3D 9 绘制或画面提交')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    parser.add_argument('--out',type=Path,default=ROOT/'macos/dist')
    parser.add_argument('--smoke',action='store_true')
    args=parser.parse_args()
    app,code=prepare(args.archive,args.out.resolve())
    if args.smoke:smoke(app,code)
