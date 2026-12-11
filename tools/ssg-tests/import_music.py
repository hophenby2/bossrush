#!/usr/bin/env python3
"""校验原MIDI的BLAKE3循环点，用系统DLS离线合成为可移植的OGG。"""
import argparse
import bisect
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import blake3

ROOT=Path(__file__).resolve().parents[2]

def timing(data):
    length,fmt,tracks,ppqn=struct.unpack_from('>IHHH',data,4)
    assert ppqn<32768 and ppqn>0
    changes=[(0,500000)];end=0;at=8+length
    for _ in range(tracks):
        assert data[at:at+4]==b'MTrk';n=struct.unpack_from('>I',data,at+4)[0]
        track=data[at+8:at+8+n];at+=8+n;p=ticks=running=0
        def vlq():
            nonlocal p
            value=0
            while True:
                byte=track[p];p+=1;value=(value<<7)|(byte&127)
                if byte<128:return value
        while p<len(track):
            ticks+=vlq();status=track[p]
            if status<128:status=running
            else:p+=1
            if status==255:
                kind=track[p];p+=1;n=vlq();payload=track[p:p+n];p+=n
                if kind==81:changes.append((ticks,int.from_bytes(payload,'big')))
            elif status in(240,247):n=vlq();p+=n
            else:
                assert 128<=status<240;running=status;p+=1 if status&240 in(192,208)else 2
        end=max(end,ticks)
    changes.sort(key=lambda p:p[0])
    def seconds(tick):
        elapsed=0;previous=0;tempo=500000
        for t,micro in changes:
            if t>tick:break
            elapsed+=(t-previous)*tempo/ppqn/1e6;previous=t;tempo=micro
        return elapsed+(tick-previous)*tempo/ppqn/1e6
    return seconds,end,ppqn

def main():
    p=argparse.ArgumentParser();p.add_argument('--renderer',type=Path,required=True);a=p.parse_args()
    loader=(ROOT/'native/ssg/upstream/GIAN07/LOADER.CPP').read_text()
    loops={h:(int(s),int(e))for h,s,e in re.findall(r'"([0-9a-f]{64})"_B3,\s*\{\s*(-?\d+),\s*(-?\d+)\s*\}',loader)}
    rows={};out=ROOT/'Resources/SSG/music'
    with tempfile.TemporaryDirectory(prefix='ssg-music-')as temp:
        for i in range(20):
            midi=out/f'{i:02d}.mid';raw=midi.read_bytes();digest=blake3.blake3(raw).hexdigest();assert digest in loops,(i,digest)
            convert,end,ppqn=timing(raw);start,finish=loops[digest];assert 0<=start<finish<=end,(i,start,finish,end)
            lo,hi=convert(start),convert(finish)
            pcm=Path(temp)/'music.f32';log=subprocess.check_output([str(a.renderer.resolve()),str(midi),str(pcm),str(hi)],text=True).strip()
            target=out/f'{i:02d}.ogg'
            subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar','44100','-ac','2','-i',str(pcm),'-c:a','vorbis','-strict','-2','-b:a','160k',str(target)],check=True)
            rows[i]={'path':target.relative_to(ROOT).as_posix(),'loop_start':lo,'loop_end':hi,'pulse_start':start,'pulse_end':finish,'ppqn':ppqn,'source_blake3':digest,'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'renderer':log}
            print(i,round(lo,3),round(hi,3),log,flush=True)
    (ROOT/'tools/ssg-tests/music_manifest.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2)+'\n')
    text='-- 原MUSIC.DAT；循环点来自固定上游LOADER.CPP，单位为秒。\nreturn {\n'
    for i,r in rows.items():text+=f" [{i}]={{path={json.dumps(r['path'])},start={r['loop_start']:.12g},finish={r['loop_end']:.12g}}},\n"
    (ROOT/'mod/GAME/original/ssg/music.lua').write_text(text+'}\n')

if __name__=='__main__':main()
