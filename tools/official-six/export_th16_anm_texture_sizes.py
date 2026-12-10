#!/usr/bin/env python3
"""从固定TH16 ANM条目补齐逻辑纹理尺寸，不重写/重压缩既有PNG。"""
import argparse,hashlib,json,re,struct,subprocess
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];results={}
    for path in sorted((ROOT/'mod/GAME/original/16').glob('*.lua')):
        text=path.read_text()
        if not text.startswith('-- 原作 ANM 自动导出'):continue
        raw=(a.inputs/'th16'/path.with_suffix('.anm').name).read_bytes();sha=hashlib.sha256(raw).hexdigest()
        assert sha==meta['inputs']['files'][path.with_suffix('.anm').name]['sha256']
        entry,index,sizes=0,0,{}
        while True:
            assert struct.unpack_from('<I',raw,entry)[0]==8
            sizes[index]=list(struct.unpack_from('<HH',raw,entry+10));next=struct.unpack_from('<I',raw,entry+36)[0]
            if not next:break
            entry+=next;index+=1
        existing=subprocess.check_output(['luajit','-e',"local d=dofile(arg[0]);for i,s in pairs(d.texture_sizes or{})do print(i,s[1],s[2])end",str(path)],text=True)
        old={int(k):[int(w),int(h)]for k,w,h in(line.split()for line in existing.splitlines())}
        if old:assert old==sizes,(path,old,sizes)
        else:
            assert 'return {'in text and '["texture_sizes"]'not in text
            path.write_text(text.replace('return {','return {["texture_sizes"]='+lua(sizes)+',',1),newline='\n')
        results[path.stem]=dict(anm_sha256=sha,entries=len(sizes),lua_sha256=hashlib.sha256(path.read_bytes()).hexdigest())
    receipt=dict(source_commit=meta['commit'],scope='逻辑尺寸来自原始ANM条目；PNG字节不改动；与正式ANM导出器game16尺寸字段规则一致。',archives=results)
    (ROOT/'tools/official-six/th16-anm-texture-sizes-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 动画逻辑纹理尺寸已补齐',len(results),'档案、',sum(x['entries']for x in results.values()),'条目')
if __name__=='__main__':main()
