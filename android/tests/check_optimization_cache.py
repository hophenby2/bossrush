#!/usr/bin/env python3
"""源码快照目录改变时复用主仓库的原缓存，核对原文件字节和参数隔离。"""
from pathlib import Path
import hashlib
import json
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
    (stored/(old+'.json')).write_text(json.dumps({'format':'png','converted':True}))
    key=cache.content_key(raw,policy)
    cache.reuse_path_cache(stored,key,source,raw,policy,snapshot)
    assert (stored/(key+'.png')).read_bytes()==b'compressed-pixels'
    assert json.loads((stored/(key+'.json')).read_text())['converted']
    other=cache.content_key(raw,policy+'-changed')
    cache.reuse_path_cache(stored,other,source,raw,policy+'-changed',snapshot)
    assert not (stored/(other+'.json')).exists(),'压缩参数变化不能误用旧缓存'
    different=cache.content_key(raw+b'changed',policy)
    cache.reuse_path_cache(stored,different,source,raw+b'changed',policy,snapshot)
    assert not (stored/(different+'.json')).exists(),'素材变化不能误用旧缓存'
print('旧路径缓存迁移、内容及编码参数隔离检查通过')
