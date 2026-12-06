#!/usr/bin/env python3
"""验证资源复用、媒体变更及代码单包更新；可在隔离目录运行原生启动。"""
from pathlib import Path
import argparse
import base64
import hashlib
import io
import json
import shutil
import subprocess
import tempfile
import wave
import zipfile
from windows_dat import source_hash, PASSWORD,create_dat
from windows_split_dat import write_split_dat, resource_info

ROOT=Path(__file__).resolve().parents[1]


def payload(version):
    image=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=')
    audio=io.BytesIO()
    with wave.open(audio,'wb') as wav:
        wav.setparams((1,2,22050,0,'NONE','not compressed'));wav.writeframes(b'\0\0'*2205)
    generated={'logic.lua':('return '+json.dumps(version)).encode(),'core.lua':b'-- native fixture\n',
        'Resources/目录/Mixed.txt':'中文资源'.encode(),'Resources/pixel.png':image,'Resources/silent.wav':audio.getvalue(),
        'windows/asset_aliases.lua':b'return {}\n','launch.lua':b''}
    generated['launch.lua']='''function GameInit()
 local ok,message=xpcall(function()
  assert(lstg.DoFile('logic.lua')==EXPECTED_VERSION)
  assert(lstg.LoadTextFile('resources/目录/mixed.txt')=='中文资源')
  local file=assert(io.open('Resources/目录/Mixed.txt','rb'));assert(file:read('*a')=='中文资源');file:close()
  lstg.SetResourceStatus('global')
  lstg.LoadTexture('pixel','Resources/pixel.png');local w,h=lstg.GetTextureSize('pixel');assert(w==1 and h==1)
  lstg.LoadSound('silent','Resources/silent.wav')
 end,debug.traceback)
 local out=assert(io.open('result.json','wb'));out:write(cjson.encode({ok=ok,error=message,version=lstg.DoFile('logic.lua')}));out:close()
end
function FrameFunc() return true end
function RenderFunc() end
function GameExit() end
'''.encode('utf-8')
    files={'windows/archive.lua':ROOT/'windows/archive.lua','windows/assets.lua':ROOT/'windows/assets.lua'}
    names=sorted(set(files)|set(generated)|{'windows/file_index.lua','windows/resume-version.txt','windows/package.lua','windows/resources.lua'})
    generated['windows/file_index.lua']=('return '+json.dumps(names,ensure_ascii=False).replace('[','{').replace(']','}')).encode()
    generated['windows/resume-version.txt']=source_hash(files,generated).encode()
    return files,generated


def native(directory,engine,expected):
    shutil.copy2(engine,directory/'LuaSTGSub.exe')
    for name in ['d3dcompiler_47.dll','xaudio2_9redist.dll']:shutil.copy2(ROOT/name,directory/name)
    (directory/'launch').write_text('EXPECTED_VERSION='+json.dumps(expected)+'\n'+(ROOT/'launch').read_text(encoding='utf-8-sig'),encoding='utf-8')
    result=directory/'result.json'
    if result.exists():result.unlink()
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(directory/'LuaSTGSub.exe')],cwd=directory,startupinfo=startup)
    try:process.wait(timeout=30)
    except subprocess.TimeoutExpired:
        process.kill();process.wait();raise RuntimeError((directory/'engine.log').read_text(encoding='utf-8',errors='replace')[-2500:])
    assert process.returncode==0,process.returncode
    data=json.loads(result.read_text(encoding='utf-8'));assert data['ok'],data
    assert data['version']==expected,data


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--engine',type=Path,help='额外检查真实Sub启动、图片及音效解码')
    args=parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='bossrush-split-dat-') as temporary:
        directory=Path(temporary)
        files,generated=payload('6.12.06.8')
        code,resource,first=write_split_dat(directory,'6.12.06.8','500mb',files,generated)
        original=resource.read_bytes();assert len(first['update_files'])==2 and not first['resources_reused']
        _,same,rebuild=write_split_dat(directory,'6.12.06.8','500mb',files,generated)
        assert same.read_bytes()==original and len(rebuild['update_files'])==2,'同版本重建仍须交付首次资源包'
        if args.engine:native(directory,args.engine,'6.12.06.8')
        # 只改变代码与续玩指纹；资源DAT的版本、全部字节保持一致。
        for version in ['6.12.06.9','6.12.06.10']:
            files,generated=payload(version)
            newer,same,report=write_split_dat(directory,version,'500mb',files,generated)
            assert same==resource and same.read_bytes()==original and report['resources_reused']
            assert report['update_files']==[newer.name]
            with zipfile.ZipFile(newer) as archive:
                dependency=archive.read('windows/package.lua',pwd=PASSWORD.encode()).decode()
                assert resource.name in dependency
                assert not any(n.startswith('Resources/') for n in archive.namelist())
            if args.engine:native(directory,args.engine,version)
        generated['Resources/目录/Mixed.txt']='更新资源'.encode()
        newer,changed,report=write_split_dat(directory,'6.12.06.11','500mb',files,generated)
        assert changed!=resource and len(report['update_files'])==2 and not report['resources_reused']
        assert resource_info(changed)['fingerprint']!=resource_info(resource)['fingerprint']
        try:write_split_dat(directory,'6.12.06.12','500mb',files,generated,resource)
        except AssertionError as error:assert '内容或档位不符' in str(error)
        else:raise AssertionError('不能强制复用内容不同的资源包')
        # 独立输出目录也可显式复用上一版资源DAT。
        files,generated=payload('6.12.06.13')
        _,copied,report=write_split_dat(directory/'separate','6.12.06.13','500mb',files,generated,resource)
        assert copied.read_bytes()==original and report['resources_reused']
        assert hashlib.sha256(original).hexdigest()==first['resources']['sha256']
        with zipfile.ZipFile(resource) as archive:
            stale={n:archive.read(n,pwd=PASSWORD.encode()) for n in archive.namelist()}
        stale['Resources/目录/Mixed.txt']=b'wrong'
        damaged=directory/'damaged'/resource.name;create_dat(damaged,{},stale)
        try:write_split_dat(directory/'reject','6.12.06.14','500mb',files,generated,damaged)
        except AssertionError as error:assert '内容与当前输入不符' in str(error)
        else:raise AssertionError('不能只凭陈旧指纹复用错误的资源内容')
    print('分包检查通过：代码单包更新、资源变化双包、显式复用、资源字节不变'+('；原生三版本启动及图片/音效解码通过' if args.engine else ''))


if __name__=='__main__':main()
