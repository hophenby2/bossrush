#!/usr/bin/env python3
"""离线保存PC-98素材原始字节；运行包不读取本机原作路径。"""
import argparse,hashlib,json,sys,tempfile
from pathlib import Path
from import_sources import run
from export_pc98 import ARCHIVES,ROOT
sys.path.insert(0,str(ROOT/'tools/th3x-tests'))
from lua_data import lua
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--game',type=int,choices=tuple(ARCHIVES),required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--thtk',type=Path,required=True);a=p.parse_args()
    previous=json.loads((ROOT/'tools/official-six/pc98_manifest.json').read_text())['games'][str(a.game)];assets={};members={}
    for number,archive in enumerate(ARCHIVES[a.game],1):
        source=a.inputs/f'th{a.game:02}'/archive
        with tempfile.TemporaryDirectory(prefix='pc98-raw-')as raw:
            dest=Path(raw);run([a.thtk/'thdat','-C',dest,'-x',a.game,source])
            for f in sorted(x for x in dest.rglob('*')if x.is_file()):
                key=f'a{number}/{f.name}';data=f.read_bytes();digest=hashlib.sha256(data).hexdigest();assert previous['members'][key]['sha256']==digest,(key,'素材与已验证输入不一致')
                assets[key]=data.hex();members[key]={'size':len(data),'sha256':digest}
    assert set(members)==set(previous['members']),'原始素材成员缺失'
    output=ROOT/f'mod/GAME/original/{a.game}/raw_assets.lua';output.write_text('-- PC-98原始素材字节离线导出；由export_pc98_raw.py生成。\nreturn '+lua(dict(format=1,assets=assets))+'\n')
    report=dict(game=a.game,source=previous,members=members,output=str(output.relative_to(ROOT)),output_sha256=hashlib.sha256(output.read_bytes()).hexdigest(),exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    (ROOT/f'tools/official-six/pc98-raw-{a.game}-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(f'TH{a.game:02}原始资源导出：{len(members)}项，{sum(v["size"]for v in members.values())}字节')
if __name__=='__main__':main()
