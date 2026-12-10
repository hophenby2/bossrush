#!/usr/bin/env python3
"""修复已导出TH11/12/16的每条独立THTX纹理；不重写ANM脚本。"""
import argparse,hashlib,importlib.util,json,struct
from pathlib import Path
from anm_textures import textures
from export_th11_tables import PE
ROOT=Path(__file__).resolve().parents[2]
def format_table(meta,game):
    identity=meta['inputs']['exe'];raw=Path(identity['path']).read_bytes();assert hashlib.sha256(raw).hexdigest()==identity['sha256']
    prefix=struct.pack('<6I',0,21,25,23,20,26);offset=raw.find(prefix);assert offset>=0 and raw.find(prefix,offset+1)<0
    pe=PE(raw);address=next(pe.base+rva+offset-start for rva,length,start in pe.sections if start<=offset<start+length)
    count=6 if game==11 else 9;data=pe.read(address,count*4);values=list(struct.unpack('<'+'I'*count,data))
    assert values==([0,21,25,23,20,26]if game==11 else[0,21,25,23,20,26,29,28,27])
    return dict(exe_sha256=identity['sha256'],address=address,values=values,sha256=hashlib.sha256(data).hexdigest())
def export(a,game):
    meta=json.loads((a.inputs/'sources.json').read_text())['games'][str(game)]
    spec=importlib.util.spec_from_file_location('original_anm',ROOT/'tools/th3x-tests/export_original_anm.py');module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    results={};changed=0
    for path in sorted((ROOT/f'mod/GAME/original/{game}').glob('*.lua')):
        if not path.read_bytes().startswith('-- 原作 ANM 自动导出'.encode()):continue
        raw=(a.inputs/f'th{game}'/path.with_suffix('.anm').name).read_bytes();sha=hashlib.sha256(raw).hexdigest();assert sha==meta['inputs']['files'][path.with_suffix('.anm').name]['sha256'];rows=[]
        for row,rgba in textures(raw,8 if game==16 else 7):
            target=ROOT/f'Resources/Original/{game}/{path.stem}_{row["index"]}.png';old=target.read_bytes();row['previous_png_sha256']=hashlib.sha256(old).hexdigest()
            module.png(target,*row['size'],rgba);row['png_sha256']=hashlib.sha256(target.read_bytes()).hexdigest();row['changed']=target.read_bytes()!=old;changed+=row['changed'];rows.append(row)
        results[path.stem]=dict(anm_sha256=sha,textures=rows);print(path.stem,len(rows),flush=True)
    receipt=dict(source_commit=meta['commit'],format_table=format_table(meta,game),archives=results,changed=changed,
      scope='从固定身份原ANM逐条解码THTX；独立条目的尺寸/局部原点，未使用thanm同名合成画布。原图有效矩形像素与格式转换；未写入的边缘透明填充。保留高分辨率原图，不证明低分辨率D3DX三角滤波或GPU采样。',
      d3dx_reference='https://github.com/wine-mirror/wine/blob/master/dlls/d3dx9_36/d3dx_helpers.c')
    (ROOT/f'tools/official-six/th{game}-textures-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print(f'TH{game}独立纹理导出完成',len(results),'档案，',sum(len(v['textures'])for v in results.values()),'条，',changed,'文件更新')
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--games',default='16');a=ap.parse_args()
    for game in map(int,a.games.split(',')):
        assert game in(11,12,16);export(a,game)
if __name__=='__main__':main()
