#!/usr/bin/env python3
"""只读解析 TH10 1.00a / t10r v5 的原版录像；不依赖移植版调度器。"""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct


def decrypt(data,key,increment,chunk):
    data=bytearray(data);size=len(data);remainder=size%chunk
    tail=(remainder if remainder<chunk//4 else 0)+(size&1);size-=tail
    original=bytes(data);source=0;offset=0
    while size>0:
        count=min(size,chunk)
        for start,n in [(count-1,(count+1)//2),(count-2,count//2)]:
            for j in range(n):
                data[offset+start-2*j]=original[source]^key
                source+=1;key=(key+increment)&255
        size-=count;offset+=count
    return bytes(data)


def decompress(data,expected):
    out=bytearray();ring=bytearray(8192);head=1;bit=0
    def take(n):
        nonlocal bit
        v=0
        for _ in range(n):
            # 原版 DECODE_HANDLE_FETCH 在输入耗尽时读零；末尾结束标记可由这组零补齐。
            if bit>=len(data)*8:
                if len(out)!=expected or bit>=len(data)*8+32:raise ValueError(f'LZSS 提前耗尽：{len(out)}/{expected}')
                value=0
            else:value=(data[bit//8]>>(7-bit%8))&1
            v=(v<<1)|value;bit+=1
        return v
    def append(v):
        nonlocal head
        if len(out)>=expected:raise ValueError('解压结果超出文件声明长度')
        out.append(v);ring[head]=v;head=(head+1)&8191
    while True:
        if take(1):append(take(8))
        else:
            offset=take(13)
            if offset==0:break
            for i in range(take(4)+3):append(ring[(offset+i)&8191])
    if len(out)!=expected:raise ValueError(f'解压长度 {len(out)} != {expected}')
    return bytes(out)


def read(path):
    raw=Path(path).read_bytes()
    if len(raw)<36 or raw[:4]!=b't10r':raise ValueError('不是 TH10 replay')
    version=struct.unpack_from('<H',raw,4)[0];user,game=struct.unpack_from('<II',raw,12);compressed,expected=struct.unpack_from('<II',raw,28)
    if version!=5 or game!=0x100:raise ValueError(f'未支持的录像版本 {version}/{game}')
    if user!=36+compressed or user>len(raw) or not 100<=expected<=64*1024*1024:raise ValueError('录像头的长度不一致')
    payload=decompress(decrypt(decrypt(raw[36:user],0xaa,0xe1,0x400),0x3d,0x7a,0x80),expected)
    count,character,shot,difficulty,completion=struct.unpack_from('<5i',payload,0x4c)
    if not 1<=count<=7:raise ValueError(f'未支持的关卡数 {count}')
    stages=[];offset=0x64
    for _ in range(count):
        if offset+0x1c4>len(payload):raise ValueError('关卡头截断')
        header=payload[offset:offset+0x1c4];index,seed,n,size=struct.unpack_from('<HHii',header)
        if n<0 or size!=n*6+(n+29)//30:raise ValueError(f'第{index}关输入和FPS长度不一致：{n}/{size}')
        begin=offset+0x1c4;end=begin+size
        if end>len(payload):raise ValueError('关卡输入截断')
        inputs=list(struct.iter_unpack('<HHH',payload[begin:begin+n*6]));fps=list(payload[begin+n*6:end])
        stages.append(dict(index=index,seed=seed,frames=n,header=header,inputs=inputs,fps=fps,payload_offset=offset))
        offset=end
    if offset!=len(payload):raise ValueError('关卡数据未覆盖完整解压结果')
    info=dict(path=str(Path(path).resolve()),sha256=hashlib.sha256(raw).hexdigest(),version=version,game_version=game,
              name=payload[:9].split(b'\0')[0].decode('cp932'),character=character,shot=shot,difficulty=difficulty,completion=completion,
              timestamp=struct.unpack_from('<i',payload,12)[0],score_units=struct.unpack_from('<i',payload,16)[0],stages=stages)
    return info


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('replay',type=Path);p.add_argument('--out',type=Path)
    args=p.parse_args();info=read(args.replay);rows=[]
    for s in info['stages']:
        counter=Counter(x[0] for x in s['inputs']);rows.append(dict(index=s['index'],seed=s['seed'],frames=s['frames'],seconds=s['frames']/60,
                 input_counts=dict(counter),fps_min=min(s['fps']),fps_max=max(s['fps']),bomb_frames=sum(bool(x[0]&2)for x in s['inputs']),
                 auxiliary_counts=dict(Counter(x[1]for x in s['inputs'])),release_counts=dict(Counter(x[2]for x in s['inputs']))))
    summary={**{k:v for k,v in info.items()if k!='stages'},'stages':rows};text=json.dumps(summary,ensure_ascii=False,indent=2)
    if args.out:args.out.parent.mkdir(parents=True,exist_ok=True);args.out.write_text(text+'\n')
    print(text)


if __name__=='__main__':main()
