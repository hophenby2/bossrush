#!/usr/bin/env python3
"""核验TH04冻结的63项正式练习、实际执行体绘制与返回标题清场。"""
import argparse,json,subprocess
from pathlib import Path
from native import ROOT
from summarize_th12_practice import bundled,read,run
def inspect(path,machine):
    root=path.resolve();item=run(root/'run');snapshot=read(root/'snapshot.json');request=item['request'];report=item['result']['report']
    assert snapshot['source_fingerprint']==request['source_fingerprint']
    assert snapshot['code_sha256']==item['fingerprints']['code']and snapshot['binary_sha256']==item['fingerprints']['binary']
    bundled(root/'Boss Rush HD.app',item['fingerprints'])
    output=subprocess.check_output(['luajit','-e','for _,c in ipairs(dofile("mod/GAME/original/4/practice.lua").cases)do print(c.id,c.kind)end'],cwd=root/'source',text=True)
    entries={int(line.split()[0]):line.split()[1]for line in output.splitlines()}
    assert len(entries)==63 and len(report['records'])==126
    assert request.get('machine')==machine and not request.get('case_id')and set(request['modes'])=={'timeout','defeat'}
    assert {(r['id'],r['mode'])for r in report['records']}=={(i,m)for i in entries for m in('timeout','defeat')}
    assert all(r.get('source_draws',0)>0 and r['kind']==entries[r['id']]for r in report['records'])
    assert len(item['screenshots'])==126,'每条流程必须保留实际阶段截图'
    return dict(snapshot_directory=str(root),snapshot=snapshot,run=item)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--original',type=Path);p.add_argument('--project',type=Path);a=p.parse_args();assert a.original or a.project
    result=dict(scope='TH04全部63项正式符卡练习，7项道中、56项非符/道中头目。每机体126条超时/射击击破流程；独立数据、实际无头窗口、Metal阶段绘制、逐条截图、正常返回标题与敌弹清场。显式练习作弊；未包含实际音频、其它机体/模式/平台或六作完整验收。')
    if a.original:result['original']=inspect(a.original,None)
    if a.project:result['project']=inspect(a.project,'project:reimu_player')
    output=ROOT/'tools/official-six'/('verification-th04-practice.json'if a.original else'verification-th04-project-practice.json')
    output.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print('TH04正式练习已核验归档',126*((a.original is not None)+(a.project is not None)),'流程')
if __name__=='__main__':main()
