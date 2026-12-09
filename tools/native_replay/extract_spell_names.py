#!/usr/bin/env python3
"""用反汇编定位，逐条核验原 ECL 二进制后提取 TH06/07 名称。回放不会更新 CATK 名称。"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct


def extract(game, declarations, binaries):
    result={}
    opcode=93 if game==6 else 90
    for decl in sorted(Path(declarations).glob('*.decl')):
        source=Path(binaries)/(decl.stem+'.ecl')
        data=source.read_bytes();digest=hashlib.sha256(data).hexdigest()
        pattern=rf'/\*\s*([0-9a-f]+)\s+\([^\n]*?\*/\s*ins_{opcode}\((-?\d+),\s*(\d+),'
        for match in re.finditer(pattern,decl.read_text('cp932')):
            offset=int(match[1],16);_,op,size=struct.unpack_from('<ihh',data,offset)
            face,sid=struct.unpack_from('<hh',data,offset+12)
            if (op,face,sid)!=(opcode,int(match[2]),int(match[3])):raise ValueError(f'{source}:{offset:x} 指令不一致')
            encoded=data[offset+16:offset+size]
            plain=bytes(b^0xaa for b in encoded)if game==7 else encoded
            name=plain.split(b'\0')[0].decode('cp932')
            old=result.get(str(sid))
            if old and old['name']!=name:raise ValueError(f'符卡 {sid} 有不同名称')
            result[str(sid)]={'name':name,'file':source.name,'instruction':offset,'binary_sha256':digest,'opcode':opcode}
    return {'game':game,'names':result}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--game',required=True,type=int,choices=[6,7]);p.add_argument('--declarations',required=True,type=Path);p.add_argument('--binaries',required=True,type=Path);p.add_argument('--out',required=True,type=Path)
    a=p.parse_args();result=extract(a.game,a.declarations,a.binaries);a.out.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(a.game,len(result['names']))
