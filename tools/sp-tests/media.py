"""Read the user's SP 1.01a images and effects via the shipped ph3sx renderer."""
from pathlib import Path, PurePosixPath
import hashlib
import io
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from zipfile import ZipFile

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'bsm-tests'))
from pcm import normalize_wav

# Only launch the known release in the disposable game directory. No player data.
INPUTS={
    'th_sp.exe':'7a91108310734e6af5c77ccee14e63fbf080c554baba5914c9a34a4fa29fa9a0',
    'script/img/img.dat':'7f0cfc6e244ae622392a37215124c09b733caede346fa33ad62306c4ea4fc086',
    'script/se/se.dat':'5c52be5193adb6306c25110628ceb48138536d20bff94d0d49cffd614cf2addc',
}
D3D='2f23182ec6f4889397ac4bf03d62536136c5bdba825c7d2c4ef08c827f3a8a1c'
DEF="""package.script.main = script/Package.dnh
window.title = BR local resource import
screen.width = {size}
screen.height = {size}
"""


def checked(data,expected,name):
    if hashlib.sha256(data).hexdigest()!=expected:
        raise ValueError(f'不匹配的文件版本 {name}')
    return data


def local_name(name,extensions):
    path=PurePosixPath(name.lower())
    if (not path.parts or path.is_absolute() or '..' in path.parts or ':' in name or '\\' in name
            or path.suffix not in extensions or any(c in name for c in '\r\n\t\0')):
        raise ValueError(name)
    return path.as_posix()


def prepare(archive,directx,work):
    dll=directx/'D3DCompiler_43.dll'
    (work/'D3DCompiler_43.dll').write_bytes(checked(dll.read_bytes(),D3D,dll.name))
    with ZipFile(archive) as z:
        base=next(n[:-len('th_sp.exe')] for n in z.namelist() if n.endswith('/th_sp.exe'))
        for name,digest in INPUTS.items():
            target=work/name
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(checked(z.read(base+name),digest,name))
        (work/'license.txt').write_bytes(z.read(base+'license.txt'))
        for n in z.namelist():
            if n.startswith(base+'resource/') and n.lower().endswith(('.png','.fx')):
                name=n[len(base):]
                local_name(name,{'.png','.fx'})
                target=work/name
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(z.read(n))
    (work/'out').mkdir()
    (work/'wave.def').write_text('EXPORTS\nDirectSoundCreate8=DirectSoundCreate8@12 @11\n')
    compiler=['i686-w64-mingw32-g++','-static','-std=c++17','-O2']
    subprocess.run([*compiler,HERE/'launch.cpp','-o','launch.exe'],cwd=work,check=True)
    subprocess.run([*compiler,'-shared',HERE/'wave.cpp','wave.def','-ldxguid','-o','dsound.dll'],
                   cwd=work,check=True)


def run(work,task):
    sound=task=='sounds'
    (work/'th_dnh.def').write_text(DEF.format(size=320 if sound else 2048))
    shutil.copyfile(HERE/(task+'.dnh'),work/'script/Package.dnh')
    env=os.environ.copy()
    overrides=('dsound=n;' if sound else 'dsound=b;')+'d3dx9_43=b;d3dcompiler_43=n;mscoree,mshtml,winedbg.exe='
    env.update(BR_SP_OFFLINE='1' if sound else '0',WINEPREFIX=str(work.parent/'wine'),
               WINEDLLOVERRIDES=overrides,WINEDEBUG='-all',MVK_CONFIG_LOG_LEVEL='0')
    parameters=dict(USER_HOME=Path.home(),DATA_ROOT=work.parent,RESOURCES=work,
                    PREFERENCES=Path.home()/'Library/Preferences',TEMP_ROOT=Path(tempfile.gettempdir()).resolve(),
                    WINE_SERVER='/private/tmp/.wine-'+str(os.getuid()))
    cmd=['/usr/bin/sandbox-exec']
    for k,v in parameters.items():cmd+=['-D',f'{k}={v}']
    cmd+=['-f',HERE.parent/'lenen-tests/game.sb',shutil.which('wine') or 'wine','launch.exe']
    print('ph3sx',task,flush=True)
    subprocess.run(cmd,cwd=work,env=env,check=True,timeout=1950)


def rows(work,task,expected):
    lines=re.split(r'[\0\r\n]+',(work/(task+'.txt')).read_text(encoding='utf-16').strip('\0\r\n'))
    if len(lines)!=expected:raise ValueError(f'{task} 只读到 {len(lines)} / {expected} 项')
    for index,line in enumerate(lines):
        i,*fields,name=line.split('|')
        if i!=str(index):raise ValueError(line)
        yield index,*map(int,fields),name


def textures(work):
    from PIL import Image
    for i,width,height,name in rows(work,'textures',441):
        if not (0<width<=8192 and 0<height<=8192):raise ValueError(name)
        combined=Image.new('RGBA',(width,height)) if max(width,height)>2048 else None
        tile=0
        for y in range(0,height,2048):
            for x in range(0,width,2048):
                filename=work/'out'/f'{i}_{tile}.png'
                with Image.open(filename) as img:
                    img.load()
                    if (img.size!=(min(2048,width-x),min(2048,height-y)) or
                            img.mode!='RGBA' or img.format!='PNG'):
                        raise ValueError((name,width,height,img.size,img.mode))
                    if combined is not None:combined.paste(img,(x,y))
                tile+=1
        if combined is not None:
            out=io.BytesIO()
            combined.save(out,format='PNG')
            data=out.getvalue()
        else:data=filename.read_bytes()
        path=local_name(name,{'.png','.bmp'})
        # Keep the BMP variant separate when the game includes both extensions.
        yield 'img/'+path+('.png' if path.endswith('.bmp') else ''),data


def sounds(work):
    for i,n,rate,channels,name in rows(work,'sounds',48):
        b=(work/'out'/f'se{i}.wav').read_bytes()
        kind,c,hz,bps,align,bits=struct.unpack_from('<HHIIHH',b,20)
        if (kind not in (1,3) or c!=channels or c not in (1,2) or hz!=rate or rate<8000
                or align*8!=c*bits or bps!=hz*align or n<=0 or not b.startswith(b'RIFF')
                or b[36:40]!=b'data' or len(b)<44+n*align):
            raise ValueError(name)
        # The streaming player submits whole one-second blocks. Respect the declared frame count.
        if len(b)!=44+n*align:
            if name.lower()!='st4intro.wav' or len(b)>44+(n+2*rate)*align:
                raise ValueError(name)
            b=bytearray(b[:44+n*align])
            struct.pack_into('<I',b,4,len(b)-8)
            struct.pack_into('<I',b,40,len(b)-44)
        yield 'se/'+local_name(name,{'.wav'}),normalize_wav(bytes(b))


def render(archive,directx):
    if sys.platform!='darwin':
        raise RuntimeError('原包导入工具使用 macOS 上的 Wine，其他打包机可使用已生成的 Resources/SP')
    with tempfile.TemporaryDirectory(prefix='br-sp-') as d:
        work=Path(d).resolve()/'game'
        work.mkdir()
        prepare(archive,directx,work)
        run(work,'sounds')
        assets=dict(sounds(work))
        run(work,'textures')
        assets.update(textures(work))
        if len(assets)!=489:raise ValueError('资源名重复')
        return assets
