#!/usr/bin/env python3
"""从固定原dialog.cpp与依赖face.hpp导出面部序列；不复制文本内容。"""
import argparse,hashlib,re,subprocess
from pathlib import Path
def function(raw,name):
    match=re.search(r'void\s+(?:(?:near|far|pascal)\s+)*'+re.escape(name)+r'\s*\([^)]*\)\s*\{',raw)
    assert match,name
    depth=1;end=match.end()
    while depth:
        depth+=(raw[end]=='{')-(raw[end]=='}');end+=1
    return raw[match.start():end]
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/dialog/dialog.cpp';face=a.rec98/'th02/sprites/face.hpp';text=source.read_text();ids={n:int(y)*48+int(x)*3 for n,x,y in re.findall(r'(FACE_\w+) = topleft_id_at\((\d+), (\d+)\)',face.read_text())};ids['FACE_COL_0']=255
    def numbers(raw):return[ids[n]for n in re.findall(r'FACE_\w+',raw)]
    generic=text[text.index('][22] = {')+len('][22] = {'):text.index('void pascal near dialog_script_generic_part_animate')];groups=re.findall(r'\{([^{}]*)\}',generic);assert len(groups)==12
    sequences={}
    for fn in('stage4_pre_intro','stage4_pre_marisa','stage4_post','stage5_pre_unsealed','stage5_form1defeat'):
        body=function(text,'dialog_script_'+fn+'_animate')
        for name,contents in re.findall(r'(\w+)\s*(?:\[\d+\])?\s*=\s*\{([^{}]+)\}',body):
            values=numbers(contents)
            if values:sequences[fn+'_'+name.lower()]=values
    assert len(sequences)==9,sequences
    def lua(v):return'{'+','.join(map(str,v))+'}'
    out=['-- 原dialog.cpp/face.hpp硬编码序列；由export_th02_dialog.py生成。',f'-- Source {head}; dialog SHA256 {hashlib.sha256(source.read_bytes()).hexdigest()}',f'-- face SHA256 {hashlib.sha256(face.read_bytes()).hexdigest()}','return{generic={'+','.join(lua(numbers(q))for q in groups)+'},scripts={']
    out.extend('["'+k+'"]='+lua(v)+','for k,v in sorted(sequences.items()));out.append('}}')
    (ROOT/'mod/GAME/original/2/dialog_sequences.lua').write_text('\n'.join(out)+'\n');print('TH02面部序列导出',len(groups),len(sequences))
if __name__=='__main__':main()
