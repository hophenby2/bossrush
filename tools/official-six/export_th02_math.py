#!/usr/bin/env python3
"""导出TH02固定ReC98依赖中的master.lib公有领域整数三角表。"""
import argparse,hashlib,json,re,subprocess
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    commit=subprocess.check_output(['git','-C',str(a.rec98),'rev-parse','HEAD'],text=True).strip();assert commit=='b6ba5b0a529edbb31efdf8c0e939263804f8ee47'
    result={};sources={}
    for key,name,length in [('sine','sin8[data].asm',320),('atan','atan8[data].asm',256)]:
        path=a.rec98/'libs/master.lib'/name;values=[]
        for line in path.read_text().splitlines():
            m=re.search(r'\b(?:db|dw)\s+([-\d,\s]+)',line)
            if m:values.extend(int(n)for n in m.group(1).split(','))
        assert len(values)==length;result[key]=values;sources[str(path.relative_to(a.rec98))]=hashlib.sha256(path.read_bytes()).hexdigest()
    output=ROOT/'mod/GAME/original/2/motion_tables.lua';output.write_text('-- master.lib公有领域三角表；export_th02_math.py生成，禁止手改。\nreturn '+lua(result)+'\n')
    report=dict(repository='https://github.com/nmlgc/ReC98',commit=commit,sources=sources,license='源文件标为public domain，作者A.Koizuka',output=str(output.relative_to(ROOT)),output_sha256=hashlib.sha256(output.read_bytes()).hexdigest(),exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/th02-motion-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02整数三角表已导出',len(result['sine']),len(result['atan']))
if __name__=='__main__':main()
