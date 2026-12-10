#!/usr/bin/env python3
"""从固定身份TH12 1.00b提取31种弹型和8项消弹脚本，按相邻上游符号限定边界。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from export_th11_tables import PE,symbol_address
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--source',type=Path,required=True);a=p.parse_args()
    provenance=json.loads((a.inputs/'sources.json').read_text())['games']['12'];exe=provenance['inputs']['exe'];raw=Path(exe['path']).read_bytes()
    assert hashlib.sha256(raw).hexdigest()==exe['sha256'],'TH12 EXE身份变化'
    assert subprocess.check_output(['git','-C',str(a.source),'rev-parse','HEAD'],text=True).strip()==provenance['commit'],'TH12源码提交变化'
    pe=PE(raw);config=(a.source/'config/match-units.toml').read_text()
    start=symbol_address(config,'g_LaserAnimationDescriptors');end=symbol_address(config,'g_SessionActorCleanupScripts');colors=symbol_address(config,'g_SessionRecordSmallSpriteColors')
    assert (end-start)%0xd0==0 and (end-start)//0xd0==31 and colors-end==32
    table=pe.read(start,end-start);types={}
    for i in range(31):
        row=struct.unpack_from('<49ifii',table,i*0xd0)
        types[i]={'script':row[0],'sprites':list(row[1:49]),'extent':row[49],'metadata_script':row[50],'cleanup_mode':row[51]}
    result={'game':12,'exe_sha256':exe['sha256'],'source_commit':provenance['commit'],'types':types,'cleanup_scripts':list(struct.unpack('<8i',pe.read(end,32)))}
    (ROOT/'mod/GAME/original/12/bullet_types.lua').write_text('-- 日文TH12 1.00b按原始0xd0结构和相邻符号边界导出。\nreturn '+lua(result)+'\n')
    receipt={k:v for k,v in result.items()if k not in('types','cleanup_scripts')};receipt.update(start=start,end=end,cleanup_end=colors,records=31,table_sha256=hashlib.sha256(table).hexdigest(),cleanup_sha256=hashlib.sha256(pe.read(end,32)).hexdigest(),source_files={name:hashlib.sha256((a.source/name).read_bytes()).hexdigest()for name in('config/match-units.toml','src/SessionActorEmissionFields.hpp','src/SessionActorEmission.cpp')})
    (ROOT/'tools/official-six/th12-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12弹型31种、消弹脚本8项，边界与来源已核对')
if __name__=='__main__':main()
