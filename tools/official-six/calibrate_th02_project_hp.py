#!/usr/bin/env python3
"""由三型实际TH02武器生成项目伤害单位。"""
import hashlib,json,statistics,subprocess
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    script=ROOT/'tools/official-six/calibrate_th02_project_hp.lua';output=subprocess.check_output(['luajit',str(script)],cwd=ROOT,text=True);rows=[];hz=1e9/17723227
    for line in output.splitlines():
        kind,total,raw=line.split();trace=list(map(int,raw.split(',')));assert len(trace)==1200 and sum(trace)==int(total)>0
        rows.append(dict(shot_type=int(kind),damage=int(total),dps=int(total)*hz/1200,trace=trace))
    assert [r['shot_type']for r in rows]==[0,1,2];scale=115.5*statistics.median(1/r['dps']for r in rows)
    model='三型自机满80火力，实际38槽/双发周期/命中年龄及前35槽hittest；原作17,723,227ns刷新。固定全命中窗口，不是移动Boss实测TTK。'
    files=[script,Path(__file__),*[ROOT/'mod/GAME/original/pc98'/f'th02_{n}.lua'for n in('player','shots','items','math')]]
    result=dict(target_dps=115.5,scale=scale,model=model,refresh_period_ns=17723227,warmup_frames=1200,sample_frames=1200,samples=rows,sha256={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/th02-project-hp-calibration.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    (ROOT/'mod/GAME/original/th02_low_speed_hp.lua').write_text('-- calibrate_th02_project_hp.py生成；三型原武器实际命中模型。\nreturn '+lua(dict(scale=scale,target_dps=115.5,model=model))+'\n')
    print('TH02项目伤害单位',format(scale,'.17g'),[(r['shot_type'],r['dps'])for r in rows])
if __name__=='__main__':main()
