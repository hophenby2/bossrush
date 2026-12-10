#!/usr/bin/env python3
"""用TH05实际四机体射击/命中模型生成项目伤害单位。"""
import hashlib,json,statistics,subprocess
from pathlib import Path
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def main():
    script=ROOT/'tools/official-six/calibrate_th05_project_hp.lua';output=subprocess.check_output(['luajit',str(script)],cwd=ROOT,text=True);rows=[];hz=1e9/17723227
    for line in output.splitlines():
        character,total,raw=line.split();trace=list(map(int,raw.split(',')));assert len(trace)==1200 and sum(trace)==int(total)>0;rows.append(dict(character=int(character),damage=int(total),dps=int(total)*hz/1200,trace=trace))
    assert [r['character']for r in rows]==list(range(4));scale=115.5*statistics.median(1/r['dps']for r in rows)
    model='四机体低速满128火力全命中，实际64活动射击槽、68存储槽与逐命中递减/对Boss伤害修正；17,723,227ns刷新。不是移动Boss实测TTK。'
    result=dict(target_dps=115.5,scale=scale,model=model,refresh_period_ns=17723227,warmup_frames=1200,sample_frames=1200,samples=rows)
    paths=[script,Path(__file__),*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in('player','shots','weapons','math'))];result['sha256']={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in paths}
    (ROOT/'tools/official-six/th05-project-hp-calibration.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');(ROOT/'mod/GAME/original/th05_low_speed_hp.lua').write_text('-- calibrate_th05_project_hp.py生成，原四机体真实射击/命中模型。\nreturn '+lua(dict(scale=scale,target_dps=115.5,model=model))+'\n');print('TH05项目伤害单位',format(scale,'.17g'),[(r['character'],r['dps'])for r in rows])
if __name__=='__main__':main()
