#!/usr/bin/env python3
"""从四种真实TH04武器的满火力连续命中生成项目伤害单位。"""
import hashlib,json,statistics,subprocess
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    script=ROOT/'tools/official-six/calibrate_th04_project_hp.lua'
    output=subprocess.check_output(['luajit',str(script)],cwd=ROOT,text=True)
    rows=[];hz=1e9/17723227
    for line in output.splitlines():
        character,shot,total,raw=line.split();trace=list(map(int,raw.split(',')));assert len(trace)==1200 and sum(trace)==int(total)>0
        rows.append(dict(character=int(character),shot_type=int(shot),damage=int(total),dps=int(total)*hz/1200,trace=trace))
    assert [(r['character'],r['shot_type'])for r in rows]==[(c,s)for c in range(2)for s in range(2)]
    scale=115.5*statistics.median(1/r['dps']for r in rows)
    model='四机体，低速满128火力持续全命中，实际68槽/三连射/激光/命中递减；原作17,723,227ns刷新。不是移动Boss实测TTK。'
    result=dict(target_dps=115.5,scale=scale,model=model,refresh_period_ns=17723227,warmup_frames=1200,sample_frames=1200,samples=rows)
    paths=[script,Path(__file__),*sorted((ROOT/'mod/GAME/original/pc98').glob('th04_*.lua'))]
    result['sha256']={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in paths}
    (ROOT/'tools/official-six/th04-project-hp-calibration.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    (ROOT/'mod/GAME/original/th04_low_speed_hp.lua').write_text('-- calibrate_th04_project_hp.py生成，原作四机体真实射击/命中模型。\nreturn '+lua(dict(scale=scale,target_dps=115.5,model=model))+'\n')
    print('TH04项目伤害单位',format(scale,'.17g'),[(r['character'],r['shot_type'],r['dps'])for r in rows])
if __name__=='__main__':main()
