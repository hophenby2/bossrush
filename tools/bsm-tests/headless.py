"""Exercise practice, sequence or the first War Chronicle round with private saves."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from matrix import cases, ROOT

MACHINES = ['reimu_a','reimu_b','marisa_a','marisa_b','sanae_a','sanae_b']


def batch(index):
    work=out/f'{args.mode}-{index}'
    work.mkdir()
    rows=entries[index::args.jobs]
    ids=[int(r[0]) for r in rows]
    machine='original:'+MACHINES[index%len(MACHINES)]
    config=work/'request.json'
    request=dict(game=game,steps_per_draw=args.steps,seed=1,capture=args.capture)
    mode,filename='bsm','bsm-result.json'
    if args.mode=='practice':
        request.update(cases=ids,machines=[args.machine or machine],fire=args.fire)
    elif args.mode=='sequence':
        mode,filename='bsm-sequence','bsm-sequence.json'
        request.update(key=('sp_' if args.sp else 'hsob_' if args.hsob else 'bsm_')+args.rank,machine=args.machine or MACHINES[0])
    else:
        mode,filename='official-six-war','official-six-war.json'
        request.update(seed=20261211)
    config.write_text(json.dumps(request))
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(work),BOSSRUSH_MAC_HEADLESS='1',
             BOSSRUSH_MAC_TEST=mode,BOSSRUSH_MAC_CASE_CONFIG=str(config),BOSSRUSH_MAC_DIAGNOSTIC_SIZE='960x720')
    result=work/'bossrush/User'/filename
    # 同一签名程序首次并发初始化可能阻塞在 Metal 共享着色器缓存。
    if index:time.sleep(index*1.5)
    with (work/'run.log').open('w') as log:
        proc=subprocess.Popen([exe,'-ApplePersistenceIgnoreState','YES'],cwd=work,env=env,stdout=log,stderr=subprocess.STDOUT)
        last,changed=None,time.monotonic()
        while proc.poll() is None:
            if result.exists():
                try:
                    data=json.loads(result.read_text())
                    mark=(len(data.get('records',data.get('chapters',[]))),data.get('current',{}).get('frames'))
                    if mark!=last:
                        last,changed=mark,time.monotonic()
                except ValueError:
                    pass
            if time.monotonic()-changed>180:
                proc.terminate()
                proc.wait(15)
                break
            time.sleep(1)
    report=json.loads(result.read_text()) if result.is_file() else {}
    records=report.get('records') or report.get('chapters') or []
    if not isinstance(records,list):records=[]
    window=report.get('window',{})
    ok=bool(proc.returncode==0 and report.get('passed') and not window.get('visible',True)
            and not window.get('focused',True) and window.get('activation_policy')==2)
    if args.mode=='practice':
        ok=ok and sorted(r['id'] for r in records)==ids and all(
            r['shots']>0 and r['source_renders']>0 and r['remaining']==0 and r['initialized']==r['ended']==1
            for r in records)
    elif args.mode=='sequence':
        ok=ok and [r['name'] for r in records]==(['CF'] if args.rank=='carrefour' else ['EX'] if args.rank.startswith('extra') else list('123456')) and all(
            r['shots']>0 and r['phases']>0 and r['renders']>0 for r in records)
    else:
        ok=ok and len(records)==38 and all(
            r['game']==game and r['draws']>0 and r['ticks']>0 and r['passed'] for r in records)
    print(index,ok,len(records),report.get('current'),report.get('errors',report.get('error')),flush=True)
    return ok,records


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sp',action='store_true',help='验证潮圣书 1.01a')
    parser.add_argument('--hsob',action='store_true',help='验证真珠岛 1.12')
    parser.add_argument('--mode',choices=('practice','sequence','war'),default='practice')
    parser.add_argument('--rank',choices=('easy','normal','hard','lunatic','extra','extra_easy','carrefour'),default='lunatic')
    parser.add_argument('--jobs',type=int,default=6)
    parser.add_argument('--steps',type=int,default=150)
    parser.add_argument('--machine')
    parser.add_argument('--cases',type=int,nargs='+')
    parser.add_argument('--capture',action='store_true')
    parser.add_argument('--fire',action='store_true')
    parser.add_argument('--out',type=Path)
    args=parser.parse_args()
    if args.hsob and args.sp:parser.error('请选择一个作品')
    if args.rank=='carrefour' and not args.sp or args.rank=='extra_easy' and not args.hsob:parser.error('作品不支持指定难度')
    game=103 if args.sp else 102 if args.hsob else 101
    if args.hsob or args.sp:
        MACHINES=['reimu_0','marisa_1','sakuya_2','kaguya_3','reimu_4','marisa_5','sakuya_6','kaguya_8','reimu_9']
        if args.rank.startswith('extra'):MACHINES=['reimu_7','marisa_8','sakuya_9','kaguya_7']
        if args.sp:MACHINES=['reimu','marisa','shou','hecatia']
        def cases():
            with (ROOT/'Resources'/('SP' if args.sp else 'HSOB')/'catalog.lua').open(encoding='utf8') as f:
                for line in f:
                    if line.startswith('{id='):yield (int(line.split(',')[0][4:]),)
    elif args.rank.startswith('extra'):
        parser.error('魔宝城 1.00 没有 Extra')
    out=(args.out or Path(tempfile.mkdtemp(prefix='bsm-headless-'))).resolve()
    out.mkdir(parents=True,exist_ok=True)
    print(out,flush=True)
    app=out/'BSM.app'
    subprocess.run(['cp','-cR',ROOT/'macos/dist/Boss Rush HD.app',app],check=True)
    exe=app/'Contents/MacOS/BossRushHD'
    entries=[row for row in cases() if not args.cases or int(row[0]) in args.cases]
    assert entries and (not args.cases or len(entries)==len(set(args.cases)))
    if args.jobs<1 or args.steps<1:parser.error('jobs and steps must be positive')
    args.jobs=min(len(entries),args.jobs) if args.mode=='practice' else 1
    with ThreadPoolExecutor(args.jobs) as pool:
        checks=list(pool.map(batch,range(args.jobs)))
    records=[r for _,rows in checks for r in rows]
    ok=all(passed for passed,_ in checks)
    expected=dict(practice=len(entries),sequence=1 if args.rank=='carrefour' or args.rank.startswith('extra') else 6,war=38)[args.mode]
    summary=dict(expected=expected,checked=len(records),passed=ok,ticks=sum(r['ticks'] for r in records),
                 shots=sum(r['shots'] for r in records) if args.mode!='war' else None,core=hashlib.sha256((app/'Contents/Frameworks/libbossrush_ssg.dylib').read_bytes()).hexdigest())
    (out/'summary.json').write_text(json.dumps(summary,indent=2))
    print(summary)
    raise SystemExit(int(not ok))
