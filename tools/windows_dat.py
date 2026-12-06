"""生成Sub原生可读的UTF-8/ZipCrypto资源包；构建记录不混入运行目录。"""
from pathlib import Path
import hashlib
import os
import shutil
import subprocess
import tempfile
import zipfile
import zlib

PASSWORD='9961'


def seven_zip():
    executable=shutil.which('7z') or shutil.which('7za')
    if not executable:raise RuntimeError('生成加密DAT需要安装7-Zip，并将7z加入PATH')
    return executable


def run_zip(*args,cwd=None):
    result=subprocess.run([seven_zip(),*map(str,args)],cwd=cwd,capture_output=True,
                          encoding='utf-8',errors='replace')
    if result.returncode:raise RuntimeError('7-Zip处理失败：\n'+result.stdout+result.stderr)


def source_hash(files,generated):
    parts=[]
    for name in sorted(set(files)|set(generated)):
        if not name.endswith('.lua') or name in {'windows/package.lua','windows/resources.lua'}:continue
        data=generated[name] if name in generated else files[name].read_bytes()
        data=data.decode('utf-8-sig').replace('\r\n','\n').encode('utf-8')
        parts.append(f'{name}:{len(data)}:{hashlib.sha256(data).hexdigest()}')
    return hashlib.sha256('\n'.join(parts).encode('utf-8')).hexdigest()


def create_dat(target,files,generated):
    target=Path(target).resolve();target.parent.mkdir(parents=True,exist_ok=True)
    assert not set(files)&set(generated),'生成资源不能覆盖来源文件'
    for name in set(files)|set(generated):
        path=Path(name)
        assert not path.is_absolute() and '..' not in path.parts and ':' not in name
    if target.exists():target.unlink()
    with tempfile.TemporaryDirectory(prefix='dat-stage-',dir=target.parent) as temporary:
        stage=Path(temporary)
        assert stage.resolve().is_relative_to(target.parent)
        for name,source in files.items():
            destination=stage/name;destination.parent.mkdir(parents=True,exist_ok=True)
            try:os.link(source,destination)
            except OSError:shutil.copy2(source,destination)
        for name,data in generated.items():
            destination=stage/name;destination.parent.mkdir(parents=True,exist_ok=True)
            destination.write_bytes(data)
        names=sorted(set(files)|set(generated))
        (stage/'files.lst').write_text('\n'.join(names)+'\n',encoding='utf-8')
        run_zip('a','-tzip','-mem=ZipCrypto','-p'+PASSWORD,'-mx=6','-mcu=on','-scsUTF-8',target,'@files.lst',cwd=stage)
        run_zip('t','-p'+PASSWORD,target)
        with zipfile.ZipFile(target) as archive:
            assert set(archive.namelist())==set(names),'DAT文件清单不符'
            for name in names:
                info=archive.getinfo(name);assert info.flag_bits&1,('资源未加密',name)
                data=(stage/name).read_bytes()
                assert info.file_size==len(data) and info.CRC==zlib.crc32(data),('资源CRC与输入不一致',name)
        return {'files':len(names),'encrypted':True,'encryption':'ZipCrypto','encoding':'UTF-8',
                'sha256':hashlib.file_digest(target.open('rb'),'sha256').hexdigest(),'bytes':target.stat().st_size}


def extract_dat(dat,destination):
    with zipfile.ZipFile(dat) as archive:
        for info in archive.infolist():
            path=Path(info.filename)
            assert not path.is_absolute() and '..' not in path.parts and ':' not in info.filename
            if not info.is_dir():assert info.flag_bits&1,('未加密的DAT成员',info.filename)
    run_zip('x','-y','-p'+PASSWORD,'-o'+str(Path(destination).resolve()),dat)
