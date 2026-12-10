#!/usr/bin/env python3
"""按TH12 StageSceneStorage/StageSceneScript布局导出七面原始STD。"""
import argparse,hashlib,importlib.util,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('media',ROOT/'tools/export_sequence_media.py')
media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    rows=[];dest=ROOT/'mod/GAME/original/12/std';dest.mkdir(exist_ok=True)
    for n in range(1,8):
        source=a.inputs/'th12'/f'stage{n:02}.std';data=media.export_std(source,12)
        out=dest/(source.stem+'.lua');out.write_text('-- TH12原始STD；由tools/official-six/export_th12_stage.py导出。\nreturn '+media.anm.lua(data)+'\n')
        rows.append(dict(name=source.name,sha256=data['sha256'],output_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),objects=len(data['objects']),instances=len(data['instances']),commands=len(data['commands']),opcodes=sorted({c[1]for c in data['commands']})))
    (ROOT/'tools/official-six/th12-stage-manifest.json').write_text(json.dumps(dict(game=12,layout_source='N0zoM1z0/th12/src/StageSceneStorage.hpp, StageSceneScript.cpp, StageScriptSeek.cpp',files=rows),ensure_ascii=False,indent=2)+'\n')
    print(json.dumps(rows,ensure_ascii=False))
if __name__=='__main__':main()
