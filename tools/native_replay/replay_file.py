#!/usr/bin/env python3
"""只读解析原版 TH06/07/08/10 录像，核对校验和后才公开输入数据。"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import struct

spec=importlib.util.spec_from_file_location('th10_codec',Path(__file__).resolve().parents[1]/'th10_replay/replay_file.py')
th10=importlib.util.module_from_spec(spec);spec.loader.exec_module(th10)


def read(path):
    path=Path(path);raw=path.read_bytes();b=bytearray(raw)
    common={'path':str(path.resolve()),'sha256':hashlib.sha256(raw).hexdigest()}
    if b[:4]==b't10r':
        a=th10.read(path)
        return {**common,'game':10,'difficulty':a['difficulty'],'shot':a['character']*3+a['shot'],
            'name':a['name'],'stages':[{'index':s['index'],'encoding':'per_frame','inputs':[r[0]for r in s['inputs']],
            'seed':s['seed'],'header':s['header']} for s in a['stages']]}
    game={b'T6RP':6,b'T7RP':7,b'T8RP':8}.get(bytes(b[:4]))
    if game is None:raise ValueError('未知录像格式')
    if game==6:
        end=len(b);key=b[14]
        for i in range(15,end):b[i]=(b[i]-key)&255;key=(key+7)&255
        if (0x3f000318+sum(b[14:end]))&0xffffffff!=struct.unpack_from('<I',b,8)[0]:raise ValueError('TH06 校验和不一致')
        offsets=struct.unpack_from('<7I',b,0x34);fps=[];header=16;payload=bytes(b)
        name=payload[25:33].split(b'\0')[0].decode('cp932').rstrip();shot=b[6];difficulty=b[7]
    else:
        begin,keyoff,ckoff,hsize,n=(16,13,8,84,7)if game==7 else(24,21,16,104,9)
        end=len(b)if game==7 else struct.unpack_from('<I',b,12)[0];key=b[keyoff]
        for i in range(begin,end):b[i]=(b[i]-key)&255;key=(key+7)&255
        if (0x3f000318+sum(b[keyoff:end]))&0xffffffff!=struct.unpack_from('<I',b,ckoff)[0]:raise ValueError(f'TH{game:02d} 校验和不一致')
        comp,expected=struct.unpack_from('<II',b,20 if game==7 else 24)
        payload=bytes(b[:hsize])+th10.decompress(b[hsize:hsize+comp],expected)
        offsets=struct.unpack_from(f'<{n}I',payload,28 if game==7 else 32)
        fps=struct.unpack_from(f'<{n}I',payload,56 if game==7 else 68)
        header=44 if game==7 else 36
        shot=payload[hsize+2];difficulty=payload[hsize+3]
        name=payload[hsize+10:hsize+22 if game==7 else hsize+18].split(b'\0')[0].decode('cp932').rstrip()
    boundaries=sorted({p for p in (*offsets,*fps)if p}|{len(payload)})
    stages=[]
    for i,p in enumerate(offsets):
        if not p:continue
        end=next(q for q in boundaries if q>p)
        if end-p<header:raise ValueError('关卡数据截断')
        stream=payload[p+header:end]
        if game==6:
            if len(stream)%8:raise ValueError('TH06 输入记录未按 8 字节对齐')
            records=[(f,k)for f,k in struct.iter_unpack('<iH2x',stream)]
            if records[-1]!=(9999999,0):raise ValueError('TH06 缺少结束标记')
            # 原版结尾可能重复 StopRecordingReplay；真实输入到首个哨兵为止。
            terminal=records.index((9999999,0));tail=records[terminal+1:]
            if tail!=records[terminal-1:terminal+1]*(len(tail)//2):raise ValueError('TH06 哨兵后存在未知数据')
            records=records[:terminal+1]
            for a,c in zip(records,records[1:]):
                if c[0]<a[0]:raise ValueError('TH06 输入时间逆序')
            stages.append({'index':i+1,'encoding':'rle','records':records,'frames':records[-2][0],
                'seed':struct.unpack_from('<H',payload,p+4)[0],'header':payload[p:p+header]})
        else:
            stride=4 if game==7 else(6 if b[6]else 2)
            if len(stream)%stride:raise ValueError(f'TH{game:02d} 输入未按 {stride} 字节对齐')
            inputs=[struct.unpack_from('<H',stream,j)[0]for j in range(0,len(stream),stride)]
            stages.append({'index':i+1 if game==7 else i,'encoding':'per_frame','inputs':inputs,
                'input_records_including_tail':len(inputs),'seed':struct.unpack_from('<H',payload,p+(32 if game==7 else 26))[0],
                'header':payload[p:p+header]})
    return {**common,'game':game,'name':name,'shot':shot,'difficulty':difficulty,'stages':stages}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('replay',type=Path);args=parser.parse_args()
    a=read(args.replay)
    print(json.dumps({**a,'stages':[{k:v for k,v in s.items()if k not in ['inputs','header','records']}for s in a['stages']]},ensure_ascii=False,indent=2))
