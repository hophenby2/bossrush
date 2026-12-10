#!/usr/bin/env python3
"""归档TH02逐攻击的真实覆盖；明确排除旧第二次道中头目入口的误命中。"""
import argparse,hashlib,json,re,subprocess
from pathlib import Path
from native import ROOT
from summarize_th12_practice import bundled,read,run
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def inspect(path,machine,one=False):
    root=path.resolve();snapshot=read(root/'snapshot.json');item=run(root/'run');request=item['request'];report=item['result']['report']
    assert snapshot['source_fingerprint']==request['source_fingerprint']and snapshot['code_sha256']==item['fingerprints']['code']and snapshot['binary_sha256']==item['fingerprints']['binary']
    bundled(root/'Boss Rush HD.app',item['fingerprints'])
    assert request.get('machine')==machine and request['modes']==['defeat']
    entries={int(x)for x in subprocess.check_output(['luajit','-e','for _,c in ipairs(dofile("mod/GAME/original/2/practice.lua").cases)do print(c.id)end'],cwd=root/'source',text=True).splitlines()};assert len(entries)==86
    rows={r['id']:r for r in report['records']};assert set(rows)==({470086}if one else entries)
    assert all(r['game']==2 and r.get('source_draws',0)>0 and r.get('phase_completed')for r in rows.values())
    captured={int(re.search(r'official-six-2-(\d+)-defeat\.png$',s['path'])[1])for s in item['screenshots']}
    required=set(rows)if one else set(rows)-{470086}
    assert required<=captured<=set(rows),'每条有效流程必须保留实际阶段截图；仅旧470086已排除'
    if one:
        r=rows[470086];s=r['captured_source'];assert s['mid_row']==0x660 and s['tile_rows']>=0x660 and s['draws']>=3 and r['frames']>48
        assert s['project']==(machine=='project:reimu_player')and not s['player_hidden']and not s['player_dialog']
    return dict(snapshot_directory=str(root),source_fingerprint=snapshot['source_fingerprint'],binary_sha256=snapshot['binary_sha256'],code_sha256=snapshot['code_sha256'],request=request,report=report,screenshots=item['screenshots'],result_sha256=digest(root/'run/result.json'))
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--original',type=Path,required=True);p.add_argument('--project',type=Path,required=True);p.add_argument('--corrected-original',type=Path,required=True);p.add_argument('--corrected-project',type=Path,required=True);a=p.parse_args()
    original=inspect(a.original,None);project=inspect(a.project,'project:reimu_player');corrected_original=inspect(a.corrected_original,'pl0',True);corrected_project=inspect(a.corrected_project,'project:reimu_player',True)
    coverage=[]
    for kind,old,new in [('original',original,corrected_original),('project',project,corrected_project)]:
        rows={r['id']:r for r in old['report']['records']};replacement=new['report']['records'][0]
        for id in sorted(rows):
            r=replacement if id==470086 else rows[id];evidence=new if id==470086 else old
            coverage.append(dict(machine=kind,id=id,mode='defeat',source_fingerprint=evidence['source_fingerprint'],snapshot_directory=evidence['snapshot_directory'],frames=r['frames'],source_draws=r['source_draws']))
    assert len(coverage)==172 and len({(r['machine'],r['id'])for r in coverage})==172
    report=dict(passed=True,diagnostic=True,scope='TH02正式练习86项，原作pl0与项目灵梦各一条射击/原脚本边界结束流程，共172条有效覆盖。两批全量旧快照的470086会误命中第一次道中头目退场，明确排除；该项仅采用修正后快照的两次独立实跑，核实滚动行>=0x660、真实绘制及持续帧。其余85项保留原各自冻结快照，未拼接为同一版本通过。独立数据、实际无头Metal绘制、逐条截图与返回标题清场；显式作弊。未测统一最终版本、实际音频、死亡/Bomb、其它自机、超时或随机模式，不代表六作完成。',excluded=[dict(machine='original',id=470086,snapshot_directory=original['snapshot_directory']),dict(machine='project',id=470086,snapshot_directory=project['snapshot_directory'])],coverage=coverage,original=original,project=project,corrected_original=corrected_original,corrected_project=corrected_project)
    output=ROOT/'tools/official-six/verification-th02-practice.json';output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02已归档172条有效逐攻击覆盖；旧第二次遭遇两条明确排除，使用修正后的独立记录')
if __name__=='__main__':main()
