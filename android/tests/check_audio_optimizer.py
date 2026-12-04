#!/usr/bin/env python3
"""检验音效时长/声道/采样率、APK收益判断及缓存。"""
from pathlib import Path
import importlib.util
import sys
import tempfile
import wave
from unittest.mock import patch
import numpy as np
import soundfile as sf
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))

spec = importlib.util.spec_from_file_location('audio_optimizer', Path(__file__).resolve().parents[1]/'audio_optimizer.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    paths = []
    for rate, channels in [(44100, 2), (22050, 1), (11025, 2)]:
        path = root/f'{rate}-{channels}.wav'
        time = np.arange(rate*2)/rate
        signal = (.5*np.sin(2*np.pi*(440*time+60*time**2))).astype('float32')
        sf.write(path, np.repeat(signal[:, None], channels, axis=1), rate, subtype='PCM_16')
        paths.append(path)
    tiny = root/'tiny.wav'
    with wave.open(str(tiny), 'wb') as w:
        w.setparams((1, 1, 22050, 32, 'NONE', 'not compressed'))
        w.writeframes(bytes([128])*32)
    paths.append(tiny)
    original = {p:p.read_bytes() for p in paths}
    variants, records = m.optimize_audio(paths, root/'cache')
    assert tiny not in variants, '极短音效不能因Ogg文件头而变大'
    assert len(variants) == 3
    for p, target in variants.items():
        a, b = sf.info(p), sf.info(target)
        assert (a.frames,a.samplerate,a.channels) == (b.frames,b.samplerate,b.channels)
        assert records[p]['ogg_bytes'] < records[p]['wav_zip_bytes']*.95
    assert all(p.read_bytes() == raw for p,raw in original.items()), '不能改写源WAV'
    assert m.optimize_audio(paths,root/'cache') == (variants,records)
    copied=root/'another-snapshot';copied.mkdir()
    sound=copied/paths[0].name;sound.write_bytes(paths[0].read_bytes())
    with patch.object(sf,'read',side_effect=AssertionError('音效换源码目录不应重编码')):
        reused,report=m.optimize_audio([sound],root/'cache')
    assert reused[sound]==variants[paths[0]] and report[sound]==records[paths[0]]
    music = root/'music.ogg'
    low_rate = root/'low-rate.ogg'
    noise = np.random.default_rng(17).normal(0, .1, (44100*2+137, 2)).astype('float32')
    sf.write(music, noise, 44100, format='OGG', subtype='VORBIS', compression_level=0)
    sf.write(low_rate, noise, 44100, format='OGG', subtype='VORBIS', compression_level=.9)
    original = {p: p.read_bytes() for p in (music, low_rate)}
    variants, records = m.optimize_music([music, low_rate], root/'music-cache')
    assert music in variants and low_rate not in variants
    before, after = sf.info(music), sf.info(variants[music])
    assert (before.frames, before.samplerate, before.channels) == (after.frames, after.samplerate, after.channels)
    assert after.frames == len(noise), '循环点使用的非整秒帧数不能改变'
    assert records[music]['packed_bytes'] < records[music]['source_bytes']*.95
    assert all(p.read_bytes() == raw for p, raw in original.items()), '源音乐不能被改写'
    assert m.optimize_music([music, low_rate], root/'music-cache') == (variants, records)
    copied_music=copied/music.name;copied_music.write_bytes(music.read_bytes())
    with patch.object(sf,'info',side_effect=AssertionError('音乐换源码目录不应重编码')):
        reused,report=m.optimize_music([copied_music],root/'music-cache')
    assert reused[copied_music]==variants[music] and report[copied_music]==records[music]
    compact, compact_records=m.optimize_music([music],root/'music-cache',compression_level=.95,minimum_bitrate=80000)
    assert music in compact and compact[music]!=variants[music]
    info=sf.info(compact[music])
    assert (info.frames,info.samplerate,info.channels)==(len(noise),44100,2)
    assert compact_records[music]['packed_bytes']<records[music]['packed_bytes']
print('音效及音乐采样率/声道/帧数、包体收益、源文件及缓存检查通过')
