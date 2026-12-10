#!/usr/bin/env python3
"""按TH11 StageResource/StageScript布局导出七面STD，保留独立来源清单。"""
import argparse,hashlib,importlib.util,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('media',ROOT/'tools/export_sequence_media.py')
media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args()
 rows=[];dest=ROOT/'mod/GAME/original/11/std';dest.mkdir(exist_ok=True)
 for n in range(1,8):
  source=a.inputs/'th11'/f'stage{n:02}.std';data=media.export_std(source,11)
  out=dest/(source.stem+'.lua');out.write_text('-- TH11原始STD；由tools/official-six/export_th11_stage.py导出。\nreturn '+media.anm.lua(data)+'\n')
  rows.append(dict(name=source.name,sha256=data['sha256'],output_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),objects=len(data['objects']),instances=len(data['instances']),commands=len(data['commands']),opcodes=sorted({c[1]for c in data['commands']})))
 (ROOT/'tools/official-six/th11-stage-manifest.json').write_text(json.dumps(dict(game=11,layout_source='N0zoM1z0/th11/src/StageResource.hpp, StageScript.cpp, StageScriptSeek.cpp',files=rows),ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(rows,ensure_ascii=False))
if __name__=='__main__':main()
