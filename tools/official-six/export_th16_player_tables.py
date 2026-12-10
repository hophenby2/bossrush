#!/usr/bin/env python3
"""从固定身份TH16原EXE导出自机和季节子机的布局、脚本及判定表。"""
import argparse,hashlib,json,struct
from pathlib import Path
from export_th11_tables import PE
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];raw=Path(identity['path']).read_bytes();assert hashlib.sha256(raw).hexdigest()==identity['sha256'];pe=PE(raw);tables={}
    def numbers(key,address,fmt):
        data=pe.read(address,struct.calcsize('<'+fmt));tables[key]=dict(address=address,size=len(data),sha256=hashlib.sha256(data).hexdigest());return list(struct.unpack('<'+fmt,data))
    def strings(key,address,count):
        ptrs=numbers(key,address,str(count)+'I');return[pe.read(p,64).split(b'\0')[0].decode('ascii').removesuffix('.sht')for p in ptrs]
    result=dict(game=16,source_commit=meta['commit'],exe_sha256=identity['sha256'],
      main_layouts=[numbers('main_layout_'+str(i),0x4a5e50+i*32,'8i')for i in range(4)],
      season_layouts=[numbers('season_layout_'+str(i),0x4a5db0+i*32,'8i')for i in range(5)],
      main_scripts=numbers('main_scripts',0x492c00,'4i'),main_glow_scripts=numbers('main_glow_scripts',0x492c10,'4i'),
      season_scripts=numbers('season_scripts',0x492be0,'8i'),
      directions=[numbers('direction_'+str(i),0x492c20+i*8,'2i')for i in range(9)],
      attract_radii=numbers('attract_radii',0x492c68,'4f'),graze_radii=numbers('graze_radii',0x492c78,'4f'),
      item_radii=numbers('item_radii',0x492c88,'4f'),hitbox_radii=numbers('hitbox_radii',0x492c98,'4f'),
      main_files=strings('main_files',0x492ca8,4),season_files=strings('season_files',0x492cb8,5))
    target=ROOT/'mod/GAME/original/16/player_tables.lua';target.write_text('-- 固定身份TH16原EXE的自机/季节子机静态表；来源地址与字节哈希见导出清单。\nreturn '+lua(result)+'\n')
    receipt=dict(**result,tables=tables,output_sha256=hashlib.sha256(target.read_bytes()).hexdigest());(ROOT/'tools/official-six/th16-player-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16四机体、五季节子机的布局/脚本/半径及文件映射已导出')
if __name__=='__main__':main()
