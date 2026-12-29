"""Run diagnostic APK on a dedicated Android emulator. Use only the validation profile."""
import argparse
import json
from pathlib import Path
import subprocess
import time
import uuid

PACKAGE='org.bossrush.hd'
USER='files/bossrush-six-validation/User'


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sp',action='store_true')
    parser.add_argument('--hsob',action='store_true',help='验证真珠岛 1.12')
    parser.add_argument('--serial',required=True)
    parser.add_argument('--adb',default='adb')
    parser.add_argument('--install',type=Path,help='APK built with --include-diagnostics')
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--mode',choices=['practice','sequence','war'],default='practice')
    parser.add_argument('--cases',type=int,nargs='+',default=None)
    parser.add_argument('--machines',nargs='+',default=None)
    parser.add_argument('--rank',choices=['easy','normal','hard','lunatic','extra','extra_easy','carrefour'],default='normal')
    parser.add_argument('--timeout',type=int,default=1800)
    args=parser.parse_args()

    extra=args.rank.startswith('extra')
    if args.sp and args.hsob:parser.error('请选择一个作品')
    if extra and not args.hsob and not args.sp:parser.error('魔宝城没有 Extra')
    if not args.cases:args.cases=[530001,530003,530005] if args.sp else [520001,520003,520006] if args.hsob else [510001,510002,510005]
    if not args.machines:args.machines=['original:reimu' if args.sp else 'original:reimu_7' if extra else 'original:reimu_0' if args.hsob else 'original:reimu_a','project:reimu_player']

    def adb(*words,data=None,check=True):
        return subprocess.run([args.adb,'-s',args.serial,*words],input=data,
                              stdout=subprocess.PIPE,stderr=None if check else subprocess.PIPE,check=check).stdout

    def private(*words,**kw):
        return adb('shell','-T','run-as',PACKAGE,*words,**kw)

    if adb('shell','getprop','ro.kernel.qemu').strip()!=b'1':
        raise RuntimeError('use a dedicated emulator')
    if args.install:
        result=adb('install','--streaming','-r',args.install.resolve())
        if b'Success' not in result:raise RuntimeError(result)
    adb('shell','am','force-stop',PACKAGE)
    request=dict(kind=args.mode,game=103 if args.sp else 102 if args.hsob else 101,seed=20261211,steps_per_draw=120,fast=True,
                 run_id=uuid.uuid4().hex,portrait=False,capture=False)
    if args.mode=='practice':
        request.update(cases=args.cases,machines=args.machines)
        filename='bsm-result.json'
    elif args.mode=='sequence':
        request.update(key=('sp_' if args.sp else 'hsob_' if args.hsob else 'bsm_')+args.rank,machine=args.machines[0].removeprefix('original:'))
        filename='bsm-sequence.json'
    else:
        filename='official-six-war.json'
    private('mkdir','-p',USER)
    private('tee','files/official-six-validation',data=b'1')
    private('tee',USER+'/android-diagnostics',data=b'official-six')
    private('tee',USER+'/official-six-request.json',data=json.dumps(request).encode())
    adb('shell','am','start','-n',PACKAGE+'/.BossRushActivity')
    last=None
    deadline=time.monotonic()+args.timeout
    while time.monotonic()<deadline:
        time.sleep(2)
        raw=private('cat',USER+'/'+filename,check=False)
        if not raw:continue
        try:report=json.loads(raw)
        except ValueError:continue
        if report.get('run_id')!=request['run_id']:continue
        rows=report.get('records') or report.get('chapters') or []
        if last!=len(rows):
            last=len(rows)
            print(args.mode,last,report.get('current'),flush=True)
        if not report.get('finished'):continue
        args.out.write_bytes(raw)
        assert report.get('passed'),report.get('errors',report.get('error'))
        assert report['window']['platform']=='Android'
        if args.mode=='practice':
            assert sorted(r['key'] for r in rows)==sorted(f'{i}/{m}' for i in args.cases for m in args.machines)
            assert all(r['shots']>0 and r['remaining']==0 for r in rows)
        elif args.mode=='war':assert len(rows)==38
        else:assert [row['name'] for row in rows]==(['CF'] if args.rank=='carrefour' else ['EX'] if extra else list('123456'))
        return
    raise TimeoutError(private('tail','-15','files/lstg_log.txt').decode(errors='replace'))


if __name__=='__main__':
    main()
