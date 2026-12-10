#!/usr/bin/env python3
"""从固定身份TH16原EXE导出关卡/四Boss资料及符卡难度表。"""
import argparse,hashlib,json,struct
from pathlib import Path
from export_th11_tables import PE
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];raw=Path(identity['path']).read_bytes()
    assert hashlib.sha256(raw).hexdigest()==identity['sha256'];pe=PE(raw)
    def string(at):return pe.read(at,128).split(b'\0')[0].decode('ascii')
    stages={};boss_keys=('background_slot','background_script','flag_200','effect_slot','effect_script','intro_slot','intro_script','face_slot','face_script','marker_script')
    for stage in range(8):
        at=0x4a22d0+stage*0xd4;fields=struct.unpack('<13I40i',pe.read(at,0xd4));assert fields[0]==stage
        stages[stage]=dict(std=string(fields[1]),ecl=string(fields[2]),music=[string(p)for p in fields[3:5]],
            messages=[string(p)for p in fields[5:9]],logo=string(fields[9]),music_ids=list(fields[10:12]),
            bosses={i:dict(zip(boss_keys,fields[13+i*10:23+i*10]))for i in range(4)})
    result=dict(game=16,source_commit=meta['commit'],exe_sha256=identity['sha256'],stages=stages,spell_difficulty=list(pe.read(0x491700,0x78)))
    (ROOT/'mod/GAME/original/16/system_tables.lua').write_text('-- 原始TH16 4A22D0八关卡表及491700符卡难度表；不含本机路径。\nreturn '+lua(result)+'\n')
    receipt=dict(**result,tables={'stages':{'address':0x4a22d0,'stride':0xd4,'records':8,'sha256':hashlib.sha256(pe.read(0x4a22d0,8*0xd4)).hexdigest()},
        'spell_difficulty':{'address':0x491700,'size':0x78,'sha256':hashlib.sha256(pe.read(0x491700,0x78)).hexdigest()}})
    (ROOT/'tools/official-six/th16-system-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 八关卡、32组Boss资料和120项符卡难度已从原EXE导出')
if __name__=='__main__':main()
