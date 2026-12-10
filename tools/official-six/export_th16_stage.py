#!/usr/bin/env python3
"""按TH16 StdHeader/StdObject/StdInstr布局导出七面原始STD。"""
import argparse,hashlib,importlib.util,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('media',ROOT/'tools/export_sequence_media.py')
media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];rows=[];dest=ROOT/'mod/GAME/original/16/std';dest.mkdir(exist_ok=True)
    for n in range(1,8):
        source=a.inputs/'th16'/f'st{n:02}.std';assert hashlib.sha256(source.read_bytes()).hexdigest()==meta['inputs']['files'][source.name]['sha256']
        data=media.export_std(source,16);out=dest/(source.stem+'.lua')
        out.write_text('-- TH16原始STD；由tools/official-six/export_th16_stage.py导出。\nreturn '+media.anm.lua(data)+'\n')
        row=dict(name=source.name,sha256=data['sha256'],output_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),objects=len(data['objects']),instances=len(data['instances']),commands=len(data['commands']),opcodes=sorted({c[1]for c in data['commands']}));rows.append(row)
        print(row)
    (ROOT/'tools/official-six/th16-stage-manifest.json').write_text(json.dumps(dict(game=16,source_commit=meta['commit'],layout_source='N0zoM1z0/th16/src/Stage.h, Stage.cpp',files=rows),ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
