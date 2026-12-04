#!/usr/bin/env python3
"""源码快照目录改变时复用主仓库的原缓存，核对原文件字节和参数隔离。"""
from pathlib import Path
import hashlib
import json
import os
import sys
import tempfile
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import optimization_cache as cache

with tempfile.TemporaryDirectory() as temporary:
    root=Path(temporary);cache.PROJECT_ROOT=root/'original'
    snapshot=root/'snapshot';source=snapshot/'Resources/test.png';source.parent.mkdir(parents=True)
    source.write_bytes(b'original-pixels')
    stored=root/'cache';stored.mkdir()
    policy='lossless-test-v1';raw=source.read_bytes()
    old=hashlib.sha256(str(cache.PROJECT_ROOT/'Resources/test.png').encode()+raw+policy.encode()).hexdigest()
    (stored/(old+'.png')).write_bytes(b'compressed-pixels')
    (stored/(old+'.json')).write_bytes(json.dumps(
        {'format':'png','converted':True,'category':'旧版图片缓存'},ensure_ascii=False).encode('gbk'))
    key=cache.content_key(raw,policy)
    cache.reuse_path_cache(stored,key,source,raw,policy,snapshot)
    assert (stored/(key+'.png')).read_bytes()==b'compressed-pixels'
    migrated=json.loads((stored/(key+'.json')).read_text(encoding='utf-8'))
    assert migrated['converted'] and migrated['category']=='旧版图片缓存'
    other=cache.content_key(raw,policy+'-changed')
    cache.reuse_path_cache(stored,other,source,raw,policy+'-changed',snapshot)
    assert not (stored/(other+'.json')).exists(),'压缩参数变化不能误用旧缓存'
    different=cache.content_key(raw+b'changed',policy)
    cache.reuse_path_cache(stored,different,source,raw+b'changed',policy,snapshot)
    assert not (stored/(different+'.json')).exists(),'素材变化不能误用旧缓存'
    # 多个路径的相同音效必须完成一次编码后再共用容器，不能互相覆盖Vorbis随机序号。
    import numpy as np
    import soundfile as sf
    from audio_optimizer import optimize_audio
    audio=root/'audio';audio.mkdir()
    first=audio/'0.wav'
    sf.write(first,np.random.default_rng(42).uniform(-.3,.3,(22050,2)),22050,subtype='PCM_16')
    paths=[first]
    for i in range(1,8):
        p=audio/(str(i)+'.wav');p.write_bytes(first.read_bytes());paths.append(p)
    variants,records=optimize_audio(paths,root/'audio-cache',compression_level=1.0)
    assert len(variants)==8 and len(set(variants.values()))==1,'相同音效未共用完整编码产物'
    assert all(r['converted'] and r['frames']==22050 for r in records.values())
    encoded=next(iter(variants.values()))
    assert sf.info(encoded).frames==22050
    assert not list((root/'audio-cache').glob('*.json.*')),'编码完成后残留临时文件'
    from PIL import Image
    from asset_optimizer import optimize_images
    images=root/'images';images.mkdir()
    first=images/'0.png'
    Image.fromarray(np.random.default_rng(43).integers(0,256,(128,128,4),dtype=np.uint8)).save(first)
    paths=[first]
    for i in range(1,8):
        p=images/(str(i)+'.png');p.write_bytes(first.read_bytes());paths.append(p)
    variants,records=optimize_images(paths,root/'image-cache',images,transparent_webp=True)
    assert len(records)==8 and len(list((root/'image-cache').glob('*.json')))==1,'相同图片没有共用整笔缓存发布'
    target=stored/'concurrent.json';data=b'complete-cache'
    replace=cache.os.replace
    def concurrent_publish(temporary,path):
        path.write_bytes(data) # 模拟本线程检查后，另一线程先发布同一内容。
        raise PermissionError('模拟Windows目标文件仍被读取')
    cache.os.replace=concurrent_publish
    try:
        cache.write_cache(target,data)
        assert target.read_bytes()==data
        assert not list(stored.glob('concurrent.json.*')),'并发发布残留临时文件'
    finally:
        cache.os.replace=replace
    if os.name=='nt':
        import ctypes
        from ctypes import wintypes
        kernel=ctypes.WinDLL('kernel32',use_last_error=True)
        kernel.CreateFileW.argtypes=[wintypes.LPCWSTR,wintypes.DWORD,wintypes.DWORD,ctypes.c_void_p,
                                    wintypes.DWORD,wintypes.DWORD,wintypes.HANDLE]
        kernel.CreateFileW.restype=wintypes.HANDLE
        kernel.CloseHandle.argtypes=[wintypes.HANDLE]
        # 允许读共享，但不允许删除/替换，复现压缩线程读取刚发布缓存的窗口。
        handle=kernel.CreateFileW(str(target),0x80000000,1,None,3,0,None)
        assert handle!=ctypes.c_void_p(-1).value
        try:
            cache.write_cache(target,data)
            try:
                cache.write_cache(target,b'different-content')
            except PermissionError:
                pass
            else:
                raise AssertionError('不同内容的真实权限错误被吞掉')
            assert target.read_bytes()==data
        finally:
            kernel.CloseHandle(handle)
print('旧路径缓存迁移、参数隔离、并发同内容发布及Windows读锁检查通过')
