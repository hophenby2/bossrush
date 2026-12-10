#!/usr/bin/env python3
"""同一冻结应用中补跑因宿主中断留下的练习条目，严格保留逐批来源；不是六作验收。"""
import argparse,hashlib,json,subprocess,sys
from pathlib import Path
from native import fingerprints,render_errors,validate
def read(path):return json.loads(path.read_text())
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def check_partial(report,request,stdout):
    assert request['diagnostic']and len(request['works'])==1 and not request.get('case_id')
    assert request['modes']==['timeout','defeat']and not request.get('exercise_hit')and not request.get('exercise_bomb')
    assert report['run_id']==request['run_id']and report['source_fingerprint']==request['source_fingerprint']
    assert not report.get('errors')and not report.get('missing')and not render_errors(stdout)
    assert report['window']['visible']is False and report['window']['focused']is False and report['window']['activation_policy']==2
    expected={r['key']:r for r in report['expected']};assert len(expected)==len(report['expected'])==report['planned']
    records={}
    for row in report['records']:
        key=row['key'];assert key not in records and key in expected
        assert all(row[k]==expected[key][k]for k in('game','id','kind','mode'))
        assert row['passed']and row['frames']>0 and row['renders']>0 and row['initialized']==row['ended']and row['initialized']>0 and row['remaining']==0
        assert row.get('phase_completed')is not False;records[key]=row
    return expected,records
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);p.add_argument('--app',type=Path,required=True);p.add_argument('--previous',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
    source,app,previous,out=(x.resolve()for x in(a.source,a.app,a.previous,a.out));assert not out.exists()
    request=read(previous/'request.json');prior=read(previous/'result.json');report=prior['report'];expected,records=check_partial(report,request,previous/'stdout.log')
    signature,_=fingerprints(app,source);assert signature==request['source_fingerprint'];base=read(previous/'fingerprints.json');assert digest(app/'Contents/MacOS/BossRushHD')==base['binary']
    game=request['works'][0]['game'];assert game in(11,12,16);pending=[]
    for row in report['expected']:
        if row['key']not in records and row['id']not in pending:pending.append(row['id'])
    out.mkdir(parents=True);lineage=[dict(path=str(previous),result_sha256=digest(previous/'result.json'),request_sha256=digest(previous/'request.json'),records=len(records),interruption=prior.get('error'))]
    for case in pending:
        target=out/str(case);command=[sys.executable,str(source/'tools/official-six/native.py'),'--app',str(app),'--probe-game',str(game),'--capture','--out',str(target),'--case',str(case),'--case-timeout','600','--seed',str(request['seed']),'--steps-per-draw',str(request['steps_per_draw']),'--max-case-frames',str(request['max_case_frames'])]
        if request.get('machine'):command +=['--machine',request['machine']]
        if not request['fast']:command +=['--realtime']
        subprocess.run(command,cwd=source,check=True)
        current=read(target/'result.json');cfg=read(target/'request.json');validate(current['report'],cfg)
        assert cfg['source_fingerprint']==signature and read(target/'fingerprints.json')==base and cfg['works']==request['works']
        assert not current['error']and current['exit_code']==0 and not render_errors(target/'stdout.log')
        for row in current['report']['records']:
            assert row['key']in expected and row['id']==case
            assert all(row[k]==expected[row['key']][k]for k in('game','id','kind','mode'))
            # 若上次停在同条目的两种模式之间，两个模式均重跑；保留最新实际记录和两批来源。
            records[row['key']]=row
        lineage.append(dict(path=str(target),result_sha256=digest(target/'result.json'),request_sha256=digest(target/'request.json'),records=len(current['report']['records'])))
        (out/'progress.json').write_text(json.dumps(dict(completed=len(records),planned=len(expected),lineage=lineage),ensure_ascii=False,indent=2)+'\n');print('合并真实覆盖',len(records),'/',len(expected),flush=True)
    assert set(records)==set(expected)
    receipt=dict(schema=1,passed=True,diagnostic=True,game=game,source_fingerprint=signature,binary_sha256=base['binary'],planned=len(expected),records=[records[r['key']]for r in report['expected']],lineage=lineage,scope='同一冻结源码和应用的逐批实际无头练习覆盖。宿主中断前的已完成记录与补跑记录严格按原预期键合并；不是单进程连续完成或六作整体验收。')
    (out/'coverage.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('全部练习实际覆盖通过',len(records),'个流程',flush=True)
if __name__=='__main__':main()
