#!/usr/bin/env python3
"""用TH16真实二十种SHT组合全命中模型生成项目伤害单位。"""
import argparse,hashlib,json,statistics,subprocess,tempfile
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--inputs',type=Path,required=True);args=parser.parse_args()
    script=ROOT/'tools/official-six/calibrate_th16_project_hp.lua'
    with tempfile.TemporaryDirectory(prefix='th16-project-hp-')as raw:
        path=Path(raw)/'samples.lua';subprocess.run(['luajit',str(script),str(path)],cwd=ROOT,check=True)
        output=subprocess.check_output(['luajit','-e','local r=dofile(arg[0]);for _,s in ipairs(r.samples)do print(s.character,s.season,s.damage,s.dps,table.concat(s.trace,","))end',str(path)],cwd=ROOT,text=True)
    samples=[]
    for line in output.splitlines():
        character,season,damage,dps,trace=line.split();samples.append(dict(character=int(character),season=int(season),damage=int(damage),dps=float(dps),trace=[int(n)for n in trace.split(',')]))
    assert [(s['character'],s['season'])for s in samples]==[(c,s)for c in range(4)for s in range(5)]
    for row in samples:assert len(row['trace'])==1200 and sum(row['trace'])==row['damage']and 0<row['dps']<=4800
    scale=115.5*statistics.median(1/row['dps']for row in samples)
    model='四角色×五季节，低速满主/季节火力，持续全命中；实际Player/SHT/ANM、80点封顶与命中生命周期；不是移动Boss实测TTK。'
    result=dict(target_dps=115.5,scale=scale,model=model,samples=samples,warmup_frames=1200,sample_frames=1200)
    paths=[*sorted((ROOT/'mod/GAME/original/16').rglob('*.lua')),ROOT/'mod/GAME/original/modern_vm.lua',script]
    result['code_sha256']={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in paths}
    files=json.loads((args.inputs/'sources.json').read_text())['games']['16']['inputs']['files']
    result['sht_sha256']={name:row['sha256']for name,row in files.items()if name.endswith('.sht')};assert len(result['sht_sha256'])==9
    (ROOT/'tools/official-six/th16-project-hp-calibration.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    (ROOT/'mod/GAME/original/th16_low_speed_hp.lua').write_text('-- calibrate_th16_project_hp.py生成；二十组合活跃全命中模型。\nreturn '+lua(dict(scale=scale,target_dps=115.5,model=model))+'\n')
    print('TH16二十组合项目伤害单位',format(scale,'.17g'))
if __name__=='__main__':main()
