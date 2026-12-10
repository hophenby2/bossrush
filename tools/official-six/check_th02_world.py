#!/usr/bin/env python3
"""运行TH02真实时钟与全部池的CPU集成流程，明确保留原生/图形服务边界。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--road-no-damage',action='store_true');p.add_argument('--continuous',action='store_true');a=p.parse_args()
    command=['luajit','tools/official-six/check_th02_world.lua']+(['--road-no-damage']if a.road_no_damage else ['--continuous']if a.continuous else[])
    raw=subprocess.check_output(command,cwd=ROOT);lines=raw.decode().splitlines();assert len(lines)==19
    rows=[list(map(int,line.split()))for line in lines[:18]];assert {(q[0],q[1])for q in rows}=={(kind,stage)for kind in range(3)for stage in range(6)}
    tag,frames,waits,requests=lines[-1].split();assert tag=='TOTAL'and int(frames)==sum(q[3]for q in rows)
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_world.lua',*sorted((ROOT/'mod/GAME/original/pc98').glob('th02_*.lua')),ROOT/'mod/GAME/original/2/raw_assets.lua']
    report=dict(passed=True,flows=18,frames=int(frames),wait_ticks=int(waits),requests=int(requests),rows=rows,trace_sha256=hashlib.sha256(raw).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope=('连续路线保留跨关脚本尾部、全部BSS池与资源，按resident帧号逐关重置IRand；'if a.continuous else'')+('三型自机×六关原滚动的无伤道中至真实Boss出场；伤害服务返回0。'if a.road_no_damage else'三型自机×六关完整原时钟/自机弹/敌机/全部Boss/道具/火花/能量柱/共享RNG联动，固定射击与保命。')+'实际包内MAP/MPN/BFNT/DT1，明确两项已知所有权修复。没有原CPP/EXE整帧基准；显示/声音/对话/结算/记录为显式空服务，不能当作完整MAIN或原生游戏/像素验收。')
    dest=ROOT/'tools/official-six'/('verification-th02-world-road-no-damage.json'if a.road_no_damage else'verification-th02-world-continuous.json'if a.continuous else'verification-th02-world.json');dest.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02集成池通过',int(frames),'帧，18条流程；原生/显示/对话/结算仍待接入')
if __name__=='__main__':main()
