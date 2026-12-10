#!/usr/bin/env python3
"""TH16真实道中ECL/STD联调；显式固定伤害/接触边界，不代替原生验收。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
FIELDS=('chapter','frames','emitted_bullets','item_factory_calls','safe_seed','safe_calls','unsafe_seed','unsafe_calls','shake_requests','spawned_enemy_ids')
def fingerprint():
    files=sorted((ROOT/'mod/GAME/original/16').rglob('*.lua'))+[ROOT/'mod/GAME/original/modern_vm.lua',ROOT/'mod/GAME/original/11/random.lua',Path(__file__).with_suffix('.lua')]
    return{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in files}
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--chapters',type=int,nargs='+',default=list(range(1,8)),choices=range(1,8));args=ap.parse_args()
    before=fingerprint();results=[]
    for chapter in args.chapters:
        p=subprocess.run(['luajit','tools/official-six/check_th16_road_runtime.lua',str(chapter)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        rows=[line.split()for line in p.stdout.splitlines()if line.startswith('TH16_ROAD\t')]
        passed=p.returncode==0 and len(rows)==1 and len(rows[0])==len(FIELDS)+1
        record=dict(zip(FIELDS,map(int,rows[0][1:])))if passed else dict(chapter=chapter,error=p.stdout[-5000:])
        record['passed']=passed;results.append(record);print(json.dumps(record,ensure_ascii=False),flush=True)
    assert fingerprint()==before,'联调过程中源码发生变化，记录不能归属于同一快照'
    receipt=dict(passed=all(r['passed']for r in results),chapters=args.chapters,results=results,code_sha256=before,
        scope='真实离线ECL/STD、敌机/ANM/子弹/直线激光/聚光/符卡更新，七面直到原始518(0)开Boss对话；固定零伤害/碰撞与靶点，物品工厂/HUD/声音/镜头抖动和EX中Boss对话跳过为显式边界；其他激光类型或未知宿主服务立即报错，不含物品运动/拾取、自机、实际绘制、完整Boss流程及原生游戏验收。')
    (ROOT/'tools/official-six/verification-th16-road-logic.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    if not receipt['passed']:raise SystemExit(1)
if __name__=='__main__':main()
