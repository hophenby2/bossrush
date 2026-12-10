#!/usr/bin/env python3
"""冻结本作Lua，运行完整main至518(1)；显式系统边界，不代替原生关卡验收。"""
import argparse,concurrent.futures,hashlib,json,subprocess,time
from pathlib import Path
from check_th16_road_runtime import ROOT,FIELDS,fingerprint
from runtime_th12_batch import clone
SCOPE='冻结本作全部Lua与共用ECL，真实main的道中、中Boss及主Boss完整超时路线直到518(1)，逐项记录换段和符卡开始；固定零伤害/接触/靶点，MSG跳过，物品/HUD/声音/抖动/自机选项重建与季节条为显式外部边界；不含拾取、自机、实际绘制、击破路线或原生游戏验收。'
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--chapters',nargs='+',type=int,choices=range(1,8),default=list(range(1,8)));ap.add_argument('--workers',type=int,default=3);a=ap.parse_args();out=a.out.resolve();assert not out.exists();assert 1<=a.workers<=7
    before=fingerprint();frozen=out/'source';frozen.mkdir(parents=True)
    for name,digest in before.items():
        source=ROOT/name;target=frozen/name;target.parent.mkdir(parents=True,exist_ok=True);clone(source,target);assert hashlib.sha256(target.read_bytes()).hexdigest()==digest
    assert fingerprint()==before,'冻结期间源码改变';(out/'fingerprints.json').write_text(json.dumps(before,indent=2)+'\n')
    def run(chapter):
        start=time.monotonic();p=subprocess.run(['luajit','tools/official-six/check_th16_road_runtime.lua',str(chapter),'full'],cwd=frozen,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        (out/f'chapter-{chapter}.log').write_text(p.stdout);lines=p.stdout.splitlines();rows=[line.split('\t')for line in lines if line.startswith('TH16_STAGE\t')]
        passed=p.returncode==0 and len(rows)==1 and len(rows[0])==len(FIELDS)+1
        record=dict(zip(FIELDS,map(int,rows[0][1:])))if passed else dict(chapter=chapter,error=p.stdout[-5000:])
        record.update(passed=passed,wall_seconds=time.monotonic()-start,phases=[],spells=[])
        for line in lines:
            parts=line.split('\t')
            if parts[0]=='TH16_PHASE':assert len(parts)==5;record['phases'].append(dict(frame=int(parts[1]),enemy_id=int(parts[2]),program=parts[3],reason=parts[4]))
            elif parts[0]=='TH16_SPELL':assert len(parts)==6;record['spells'].append(dict(frame=int(parts[1]),id=int(parts[2]),time=int(parts[3]),boss=int(parts[4]),name=parts[5]))
        print(json.dumps(record,ensure_ascii=False),flush=True);return record
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.workers)as executor:results=list(executor.map(run,a.chapters))
    for name,digest in before.items():assert hashlib.sha256((frozen/name).read_bytes()).hexdigest()==digest,'冻结副本在运行期间改变'
    receipt=dict(passed=all(x['passed']for x in results),diagnostic=True,run=str(out),scope=SCOPE,chapters=a.chapters,results=results,code_sha256=before,frozen_source_verified=True)
    (out/'result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');(ROOT/'tools/official-six/verification-th16-stage-logic.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    if not receipt['passed']:raise SystemExit(1)
if __name__=='__main__':main()
