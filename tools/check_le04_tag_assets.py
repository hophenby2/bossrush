#!/usr/bin/env python3
"""检查原始素材哈希与原exe执行采样轨迹；不需要游戏来源目录。"""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import wave

ROOT=Path(__file__).resolve().parents[1]
folder=ROOT/'Resources/UI/le04_tags'
source=json.loads((folder/'sources.json').read_text())
assert len(source['files'])==7
assert not list(folder.glob('event_*.png')) and not list(folder.glob('custom_*.png'))
for row in source['files']:
    assert hashlib.sha256((folder/row['file']).read_bytes()).hexdigest()==row['sha256'],row['file']
for i in range(4):
    with wave.open(str(folder/f'sub_event_{i:02d}.wav'))as w:
        assert w.getframerate()==44100 and w.getnchannels()==2 and w.getsampwidth()==2
ref=json.loads((ROOT/'tools/le04_tags/native_reference.json').read_text())
assert ref['source_exe_sha256']==source['exe_sha256']
code="local T=dofile('mod/rogue_tag_le04.lua');for row=0,3 do for age=1,400 do print(('%d %d %.8f'):format(row,age,T.sourceX(age,row)))end end"
rows=subprocess.check_output(['luajit','-e',code],cwd=ROOT,text=True).splitlines()
maximum=0
for line in rows:
    row,age,x=line.split();row,age,x=int(row),int(age),float(x)
    error=abs(ref['x'][row][age-1]-x)
    maximum=max(maximum,error)
    assert error<.002,(row,age,x,ref['x'][row][age-1])
assert ref['sounds']==[[51],[81],[111],[141]]
sys.path.insert(0,str(ROOT/'android'))
from image_policy import noncore_category
for p in folder.glob('*.png'):assert noncore_category(p.relative_to(ROOT).as_posix()) is None
print(f'Le04原素材与1600帧位置对照通过；最大误差{maximum:.6f}原作像素；底框按核心贴图无损处理')
