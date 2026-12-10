#!/usr/bin/env python3
"""从TH12固定身份EXE导出会话初值与UFO脚本/血量表。"""
import argparse,hashlib,json,struct
from pathlib import Path
from export_th11_tables import PE
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',required=True,type=Path);a=p.parse_args()
    provenance=json.loads((a.inputs/'sources.json').read_text())['games']['12'];identity=provenance['inputs']['exe']
    raw=Path(identity['path']).read_bytes();assert hashlib.sha256(raw).hexdigest()==identity['sha256'];pe=PE(raw)
    def words(at,n):return list(struct.unpack('<'+'i'*n,pe.read(at,n*4)))
    pointers=struct.unpack('<4I',pe.read(0x4b33e0,16))
    scripts=[pe.read(at,32).split(b'\0')[0].decode('ascii')for at in pointers]
    logo_pointers=[struct.unpack('<I',pe.read(0x4aebf0+chapter*64+48,4))[0]for chapter in range(1,8)]
    logos=[pe.read(at,32).split(b'\0')[0].decode('ascii').removesuffix('.anm')for at in logo_pointers]
    assert scripts==['UFO_Red','UFO_Blue','UFO_Green','UFO_Rainbow']
    result={'exe_sha256':identity['sha256'],'source_commit':provenance['commit'],
        'point_initial':words(0x4b30e8,5),'point_limit':words(0x4b30fc,5),
        'ufo_scripts':scripts,'ufo_life':words(0x4b33f0,5),
        'stage_logos':logos,
        'extend_threshold':words(0x4aeeb4,1)[0],'extra_extend_threshold':words(0x4af0f8,1)[0],
        'record_colors':{'small':list(struct.unpack('<16I',pe.read(0x4b0bd0,64))),
            'medium':list(struct.unpack('<8I',pe.read(0x4b0c10,32))),'large':list(struct.unpack('<4I',pe.read(0x4b0c30,16)))}}
    (ROOT/'mod/GAME/original/12/system_tables.lua').write_text('-- 原421CD0/44A8A0的五难度、五火力级表；单位为原始记录值。\nreturn '+lua(result)+'\n')
    receipt={**result,'tables':{'point_initial':'004B30E8+14','point_limit':'004B30FC+14','ufo_scripts':'004B33E0+10','ufo_life':'004B33F0+14',
        'record_colors.small':'004B0BD0+40','record_colors.medium':'004B0C10+20','record_colors.large':'004B0C30+10'}}
    receipt['tables'].update(extend_threshold='004AEEB4+4',extra_extend_threshold='004AF0F8+4')
    receipt['tables']['stage_logos']='004AEBF0+(chapter*40)+30；chapter=1..7'
    (ROOT/'tools/official-six/th12-system-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 会话初值与UFO脚本/血量表已导出')
if __name__=='__main__':main()
