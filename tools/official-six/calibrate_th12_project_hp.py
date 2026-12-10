#!/usr/bin/env python3
"""运行真实TH12 SHT后端，导出项目伤害单位及可复核的逐帧全命中模型。"""
import argparse,hashlib,json,statistics,subprocess,tempfile
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    script=ROOT/'tools/official-six/calibrate_th12_project_hp.lua'
    with tempfile.TemporaryDirectory(prefix='th12-project-hp-')as raw:
        out=Path(raw)/'samples.lua';subprocess.run(['luajit',str(script),str(out)],cwd=ROOT,check=True)
        output=subprocess.check_output(['luajit','-e','local r=dofile(arg[0]);for _,s in ipairs(r.samples)do print(s.selection,s.damage,s.normal,s.spell,table.concat(s.trace,","))end',str(out)],cwd=ROOT,text=True)
    samples=[]
    for line in output.splitlines():
        selection,damage,normal,spell,trace=line.split();samples.append(dict(selection=int(selection),damage=int(damage),
            normal=float(normal),spell=float(spell),trace=[int(n)for n in trace.split(',')]))
    assert [x['selection']for x in samples]==list(range(6))
    for sample in samples:
        assert len(sample['trace'])==1200 and sum(sample['trace'])==sample['damage']and 0<sample['normal']<=4800
    scale=115.5*statistics.median(1/x['normal']for x in samples)
    result=dict(target_dps=115.5,warmup_frames=1200,sample_frames=1200,samples=samples,scale=dict(normal=scale,spell=scale*7),
        model='低速满火力、持续全命中；实际Controller/SHT/ANM，80点封顶、爆裂与连续伤害生命周期；不是移动Boss的实测TTK。')
    paths=[*sorted((ROOT/'mod/GAME/original/12').rglob('*.lua')),ROOT/'THlib/anm/original.lua',ROOT/'mod/GAME/original/modern_vm.lua',ROOT/'mod/GAME/original/11/random.lua',script]
    result['code_sha256']={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in paths}
    files=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['files']
    result['sht_sha256']={name:meta['sha256']for name,meta in files.items()if name.endswith('.sht')}
    assert len(result['sht_sha256'])==6
    (ROOT/'tools/official-six/th12-project-hp-calibration.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    table=dict(scale=result['scale'],target_dps=115.5,model=result['model'])
    (ROOT/'mod/GAME/original/th12_low_speed_hp.lua').write_text('-- calibrate_th12_project_hp.py生成；六机体活跃TTK中位数，非实战TTK。\nreturn '+lua(table)+'\n')
    print('TH12 六机体项目伤害单位',format(scale,'.17g'))
if __name__=='__main__':main()
