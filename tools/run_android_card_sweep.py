#!/usr/bin/env python3
"""安卓模拟器全卡生命周期采样；独立数据目录、可恢复批次，不改正式攻击逻辑。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
import zipfile

ROOT=Path(__file__).resolve().parents[1]
PACKAGE='org.bossrush.hd'
PRIVATE='files/bossrush-card-sweep'

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial',required=True)
    parser.add_argument('--apk',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--speed',type=int,default=12)
    parser.add_argument('--batch',type=int,default=40)
    parser.add_argument('--start',type=int,default=1)
    parser.add_argument('--stop',type=int)
    parser.add_argument('--ids',type=int,nargs='+')
    parser.add_argument('--entry',choices=['auto','practice'],default='auto')
    parser.add_argument('--player',choices=['reimu','marisa'],default='reimu',help='使用项目原生灵梦或魔理沙')
    parser.add_argument('--display-layout',choices=['preserve','portrait','landscape'],default='preserve',help='只在私有诊断存档中切换横竖屏')
    parser.add_argument('--no-shoot',action='store_true')
    parser.add_argument('--no-sampling',action='store_true')
    parser.add_argument('--sampling-mode',choices=['off','function','line'],default='off',help='默认关闭；采样会改变JIT代码，仅用于定位，不与常规耗时混比')
    parser.add_argument('--disable-fast-nil',action='store_true',help='同一新引擎对照旧缺省字段路径，不改攻击/数值')
    parser.add_argument('--bomb-interval',type=int,default=900)
    parser.add_argument('--normal-window-frames',type=int,default=36,help='加速筛查每900次逻辑推进保留的普通速度帧数')
    parser.add_argument('--normal-bomb-frames',type=int,default=18)
    parser.add_argument('--normal-entry-frames',type=int,default=24)
    parser.add_argument('--invulnerability',choices=['cheat','protect'],default='cheat',help='使用正式调试无敌，避免持续protect冻结弹幕结界的原作ECL')
    parser.add_argument('--checksum',action='store_true',help='对照场景记录战斗对象轨迹哈希，避开正常速度采样窗口')
    parser.add_argument('--timeline',action='store_true',help='正常速度复跑时保存逐显示帧时间线')
    parser.add_argument('--challenge',action='store_true',help='额外沿正式38张挑战路线自然通关并持续选择中间强化')
    parser.add_argument('--challenge-variant',choices=['staged','affixed'],default='staged',help='选择挑战或挑战模式2的正式入口')
    parser.add_argument('--challenge-limit',type=int,default=38,help='只观测正式挑战路线的前N张，不修改路线或卡片结束条件')
    parser.add_argument('--affix-scenarios',action='store_true',help='仅私有诊断：前四卡使用固定词条验证画面/输入，不用于证明随机分布')
    parser.add_argument('--affix-revisions',action='store_true',help='仅私有诊断：覆盖大玉、黑化排除、扣残和漏油组合')
    parser.add_argument('--challenge-calamities',action='store_true',help='搜索真实种子，让挑战模式2六面覆盖两种灾厄')
    parser.add_argument('--seed',type=int,default=20261130)
    parser.add_argument('--challenge-card',type=int,help='在正式抽卡规则下选择包含此卡的种子，不改路线/卡池')
    parser.add_argument('--optimization-sequence',choices=['off','on'],nargs='+',help='逐例切换同一诊断包的性能优化，供ABBA对照')
    parser.add_argument('--require-optimized-runtime',action='store_true',help='拒绝缺少新迭代器/星蝶查询入口的诊断包')
    parser.add_argument('--native-iteration',choices=['auto','on','off'],default='auto',help='固定原生遍历开关，用于单独对照星蝶索引')
    parser.add_argument('--fast-obj-list',choices=['auto','on','off'],default='auto',help='固定FFI迭代器开关')
    parser.add_argument('--batch-removal',choices=['auto','on','off'],default='auto',help='固定夏夜祭相邻失效项清理开关')
    parser.add_argument('--input-assembler',choices=['on','off'],nargs='+',default=['on'],help='逐例切换输入装配器绑定复用，其余优化保持原设置')
    parser.add_argument('--shared-uniforms',choices=['on','off'],nargs='+',default=['on'],help='逐例切换相同内容UBO快照共享')
    parser.add_argument('--stable-text-layout',choices=['on','off'],nargs='+',default=['on'],help='逐例切换文字池的最终对齐同步')
    parser.add_argument('--text-profile',action='store_true',help='单独记录文字接口的查找、设置和字形提交耗时')
    parser.add_argument('--include-lua',nargs='*',default=[],help='显式将新增正式Lua模块纳入诊断包')
    parser.add_argument('--prepare-only',action='store_true')
    parser.add_argument('--overlay-source',action='store_true',help='将当前THlib/mod Lua修复覆入私有诊断APK，并逐文件记录哈希')
    parser.add_argument('--reuse-diagnostic',action='store_true',help='复用本输出目录已生成的同一诊断APK')
    parser.add_argument('--startup-timeout',type=float,default=600,help='首次进入卡片前的等待秒数；开始采样后仍为180秒无进展超时')
    parser.add_argument('--skip-restore',action='store_true',help='仅调试连续试跑时使用')
    args=parser.parse_args()
    sampling_mode='off' if args.no_sampling else args.sampling_mode
    assert args.speed>=1 and args.batch>=1 and args.bomb_interval>0
    if args.challenge_calamities:assert args.challenge and args.challenge_variant=='affixed' and not args.challenge_card
    assert 1<=args.challenge_limit<=38
    if args.affix_revisions:assert args.affix_scenarios
    if args.affix_scenarios:assert args.challenge and args.challenge_variant=='affixed' and args.challenge_limit==4 and not args.challenge_calamities
    assert 0<=args.normal_window_frames<450 and 0<=args.normal_bomb_frames<450 and args.normal_entry_frames>=0
    if args.optimization_sequence and args.ids:assert len(args.optimization_sequence)==len(args.ids)
    if args.ids:assert len(args.input_assembler) in (1,len(args.ids))
    if args.ids:assert len(args.shared_uniforms) in (1,len(args.ids))
    if args.ids:assert len(args.stable_text_layout) in (1,len(args.ids))
    out=args.output.resolve();out.mkdir(parents=True,exist_ok=True)
    adb=[str(Path.home()/'Library/Android/sdk/platform-tools/adb'),'-s',args.serial]
    def call(*words,input=None,check=True):
        result=subprocess.run([*adb,*map(str,words)],input=input,capture_output=True)
        if check and result.returncode:
            raise RuntimeError('adb '+str(words[0])+': '+(result.stdout+result.stderr).decode(errors='replace').strip())
        return result
    def get(path,offset=None):
        command=['cat',path] if offset is None else ['tail','-c','+'+str(offset+1),path]
        result=call('exec-out','run-as',PACKAGE,*command,check=False)
        return result.stdout if result.returncode==0 and not result.stdout.startswith((b'cat: ',b'tail: ',b'run-as: ')) else b''
    def put(path,data):
        call('shell','run-as',PACKAGE,'tee',path,input=data)
    def launch():
        call('shell','am','force-stop',PACKAGE)
        time.sleep(1)
        call('shell','am','start','-n',PACKAGE+'/.BossRushActivity')
    sys.path.insert(0,str(ROOT/'android'))
    from apk_signing import load_identity,PASSWORD_ENV,verify_certificate
    identity,keystore,signing_env=load_identity(shutil.which('keytool'))
    sdk=Path.home()/'Library/Android/sdk'
    tools=max((sdk/'build-tools').iterdir(),key=lambda p:tuple(map(int,p.name.split('.'))))
    signer=[shutil.which('java'),'-jar',str(tools/'lib/apksigner.jar')]
    unsigned=out/'diagnostic-unsigned.apk';aligned=out/'diagnostic-aligned.apk';diagnostic=out/'diagnostic.apk'
    if not args.reuse_diagnostic:
        overlays={}
        with zipfile.ZipFile(args.apk) as src,zipfile.ZipFile(unsigned,'w') as dst:
            for item in src.infolist():
                if item.filename.startswith('META-INF/'): continue
                data=src.read(item)
                if item.filename=='assets/game/android/performance_case.lua':
                    data=b"local f=assert(io.open('User/card-sweep.lua','rb'));local s=f:read('*a');f:close();return assert(loadstring(s,'@tools/android_card_sweep.lua'))()\n"
                elif item.filename=='assets/game/android/platform.lua':
                    assert data.count(b"'bossrush/'")==1
                    data=data.replace(b"'bossrush/'",b"'bossrush-card-sweep/'")
                elif args.overlay_source and item.filename.startswith(('assets/game/THlib/','assets/game/mod/')) and item.filename.endswith('.lua'):
                    relative=item.filename.removeprefix('assets/game/')
                    source=ROOT/relative
                    if source.is_file() and source.read_text(encoding='utf-8-sig')!=data.decode('utf-8-sig').replace('\r\n','\n'):
                        data=source.read_text(encoding='utf-8-sig').encode()
                        overlays[relative]=hashlib.sha256(data).hexdigest()
                dst.writestr(item,data)
            for relative in args.include_lua:
                path=Path(relative)
                assert path.parts[0] in ('mod','THlib') and '..' not in path.parts and path.suffix=='.lua'
                name='assets/game/'+path.as_posix()
                assert name not in src.namelist(),'新增Lua已经在包内，应由overlay-source更新'
                data=(ROOT/path).read_text(encoding='utf-8-sig').encode()
                dst.writestr(name,data);overlays[path.as_posix()]=hashlib.sha256(data).hexdigest()
        (out/'diagnostic-overlays.json').write_text(json.dumps(overlays,ensure_ascii=False,indent=2)+'\n')
        subprocess.run([str(tools/'zipalign'),'-f','-p','4',str(unsigned),str(aligned)],check=True)
        subprocess.run([*signer,'sign','--ks',str(keystore),'--ks-key-alias',identity['alias'],
            '--ks-pass','env:'+PASSWORD_ENV,'--key-pass','env:'+PASSWORD_ENV,
            '--v4-signing-enabled','false','--out',str(diagnostic),str(aligned)],env=signing_env,check=True)
        verified=subprocess.check_output([*signer,'verify','--print-certs',str(diagnostic)],text=True)
        verify_certificate(verified,identity)
        unsigned.unlink();aligned.unlink()
    print('私有诊断APK已生成；所有采样数据与存档使用独立目录。',flush=True)
    if args.prepare_only:return
    probe=(ROOT/'tools/android_card_sweep.lua').read_bytes()
    probe_sha256=hashlib.sha256(probe).hexdigest()
    (out/('probe-'+probe_sha256[:12]+'.lua')).write_bytes(probe)
    report={'source_commit':subprocess.check_output(['git','-C',str(ROOT),'rev-parse','HEAD'],text=True).strip(),
        'serial':args.serial,'model':call('shell','getprop','ro.product.model').stdout.decode().strip(),
        'apk':str(args.apk.resolve()),'apk_sha256':hashlib.file_digest(args.apk.open('rb'),'sha256').hexdigest(),
        'probe_sha256':probe_sha256,
        'diagnostic_apk_sha256':hashlib.file_digest(diagnostic.open('rb'),'sha256').hexdigest(),
        'speed':args.speed,'entry':args.entry,'shoot':not args.no_shoot,'player':args.player,'display_layout':args.display_layout,'results':[],'complete':False}
    report['fast_nil']=not args.disable_fast_nil
    report['requested_range']={'start':args.start,'stop':args.stop,'ids':args.ids}
    report['optimization_sequence']=args.optimization_sequence
    report['native_iteration']=args.native_iteration
    report['fast_obj_list']=args.fast_obj_list;report['batch_removal']=args.batch_removal
    report['input_assembler']=args.input_assembler
    report['shared_uniforms']=args.shared_uniforms
    report['stable_text_layout']=args.stable_text_layout
    report['text_profile']=args.text_profile
    report['sampling_mode']=sampling_mode
    report['seed']=args.seed;report['challenge_card']=args.challenge_card
    report['challenge_variant']=args.challenge_variant
    report['challenge_limit']=args.challenge_limit
    report['affix_scenarios']=args.affix_scenarios;report['affix_revisions']=args.affix_revisions
    snapshot=args.apk.parent/'source-snapshot.json'
    report['base_snapshot']=json.loads(snapshot.read_text()) if snapshot.exists() else None
    report['game_patch_sha256']=json.loads((out/'diagnostic-overlays.json').read_text()) if (out/'diagnostic-overlays.json').exists() else {}
    reportfile=out/'results.json'
    if reportfile.exists():
        old=json.loads(reportfile.read_text());assert old['source_commit']==report['source_commit'];report['results']=old['results']
        report['probe_history']=old.get('probe_history',[old['probe_sha256']])
        report['sweep_speeds']=old.get('sweep_speeds',[old['speed']])
        report['apk_history']=old.get('apk_history',[{'apk':old['apk'],'sha256':old['apk_sha256'],'snapshot':old.get('base_snapshot')}])
    else: report['probe_history']=[];report['sweep_speeds']=[];report['apk_history']=[]
    if report['probe_sha256'] not in report['probe_history']: report['probe_history'].append(report['probe_sha256'])
    if args.speed not in report['sweep_speeds']: report['sweep_speeds'].append(args.speed)
    if report['apk_sha256'] not in [r['sha256'] for r in report['apk_history']]:
        report['apk_history'].append({'apk':report['apk'],'sha256':report['apk_sha256'],'snapshot':report['base_snapshot']})
    def save():
        tmp=reportfile.with_suffix('.tmp');tmp.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');tmp.replace(reportfile)
    next_index=max([args.start,*[r['position']+1 for r in report['results']]])
    known={r['position'] for r in report['results']};total=args.stop
    try:
        assert diagnostic.is_file(),'诊断APK不存在，不能复用'
        call('install','-r',diagnostic)
        call('shell','run-as',PACKAGE,'mkdir','-p',PRIVATE+'/User')
        put(PRIVATE+'/User/card-sweep.lua',probe)
        put(PRIVATE+'/User/android-diagnostics',b'benchmark card-sweep=1')
        while total is None or next_index<=total:
            first=next_index;stop=first+args.batch-1
            if total is not None: stop=min(stop,total)
            tag=f'{time.time_ns()}-{first}'
            config={'tag':tag,'start':first,'stop':stop,'speed':args.speed,'ids':args.ids,
                'entry':args.entry,'shoot':not args.no_shoot,'player':args.player,'display_layout':args.display_layout,'sampling':sampling_mode!='off','sampling_mode':sampling_mode,
                'game_patch_sha256':report['game_patch_sha256'],'fast_nil':not args.disable_fast_nil,
                'base_apk_sha256':report['apk_sha256'],'bomb_interval':args.bomb_interval,'checksum':args.checksum,
                'normal_frames':args.normal_window_frames,'normal_bomb_frames':args.normal_bomb_frames,'normal_entry_frames':args.normal_entry_frames,
                'timeline':args.timeline,'challenge':args.challenge,'invulnerability':args.invulnerability,
                'seed':args.seed,'challenge_card':args.challenge_card,
                'challenge_variant':args.challenge_variant,
                'challenge_limit':args.challenge_limit,
                'affix_scenarios':args.affix_scenarios,'affix_revisions':args.affix_revisions,
                'challenge_calamities':args.challenge_calamities,
                'optimization_sequence':args.optimization_sequence,'require_optimized_runtime':args.require_optimized_runtime,
                'native_iteration':args.native_iteration,'fast_obj_list':args.fast_obj_list,'batch_removal':args.batch_removal,
                'input_assembler':args.input_assembler,'shared_uniforms':args.shared_uniforms,'stable_text_layout':args.stable_text_layout,
                'text_profile':args.text_profile}
            config={k:v for k,v in config.items() if v is not None}
            put(PRIVATE+'/User/card-sweep-config.json',json.dumps(config).encode())
            call('shell','run-as',PACKAGE,'rm','-f',PRIVATE+'/User/card-sweep-events.jsonl',PRIVATE+'/User/card-sweep-progress.json')
            launch();last_change=time.monotonic();last_progress=None;batch_start=time.monotonic()
            batchfile=out/f'batch-{first:04d}.jsonl'
            batchfile.write_bytes(b'');event_offset=0;event_carry=b'';batch_failed=False;batch_complete=False;batch_fatal=None
            while True:
                time.sleep(5)
                # 长批次只传新增事件，避免每5秒从设备重读/解析几十MiB历史样本。
                raw=get(PRIVATE+'/User/card-sweep-events.jsonl',event_offset)
                if raw:
                    with batchfile.open('ab') as stream:stream.write(raw)
                    event_offset+=len(raw)
                events=[]
                lines=(event_carry+raw).split(b'\n');event_carry=lines.pop()
                for line in lines:
                    try: events.append(json.loads(line))
                    except json.JSONDecodeError: pass
                for event in events:
                    if event.get('tag')!=tag: continue
                    if event.get('event')=='result':
                        row=event['result']
                        batch_failed=batch_failed or row['status']!='completed'
                        if row['position'] not in known:
                            known.add(row['position']);report['results'].append(row);save()
                            m=row.get('metrics',{});logic=m.get('logic.normal',m.get('logic.accelerated',{}))
                            render=m.get('render.normal',m.get('render.accelerated',{}))
                            print(json.dumps({'position':row['position'],'card':row['card']['id'],'title':row['card']['title'],
                                'status':row['status'],'logic_frames':row['logic_frames'],
                                'logic_p95_ms':logic.get('p95_ms'),'render_p95_ms':render.get('p95_ms')},ensure_ascii=False),flush=True)
                    if event.get('event')=='complete':batch_complete=True
                    if event.get('event')=='fatal':batch_fatal=event
                if batch_fatal:
                    # 两张卡之间出错属于上一张的转场，不能把旧progress伪装成下一张的失败结果。
                    report.setdefault('post_case_errors',[]).append(dict(batch_fatal,last_completed=max(known,default=first-1)))
                    save();break
                # Lua回调抛错后不复用半途退出的原生更新上下文；下一张从新进程继续。
                if batch_failed: break
                manifest=get(PRIVATE+'/User/card-sweep-manifest.json')
                if manifest:
                    data=json.loads(manifest);(out/'manifest.json').write_bytes(manifest)
                    report['catalog_total']=len(data)
                    report['total']=1 if args.challenge else len(args.ids) if args.ids else len(data)
                    if total is None: total=report['total']
                    save()
                progress=get(PRIVATE+'/User/card-sweep-progress.json')
                if progress and progress!=last_progress:
                    last_change=time.monotonic();last_progress=progress;(out/'progress.json').write_bytes(progress)
                if batch_complete: break
                log=get('files/lstg_log.txt')
                alive=call('shell','pidof',PACKAGE,check=False).stdout.strip()
                stall_limit=180 if progress else args.startup_timeout
                if not alive or b'BOSSRUSH_ERROR:' in log or b'BOSSRUSH_BOOT_ERROR:' in log or time.monotonic()-last_change>stall_limit:
                    (out/f'batch-{first:04d}-runtime.log').write_bytes(log)
                    completed=max([first-1,*[r['position'] for r in report['results']]])
                    p=json.loads(progress) if progress else {}
                    failed=max(completed+1,p.get('index',first))
                    if not p.get('card'): raise RuntimeError('诊断尚未进入卡片即停止；见批次日志')
                    row={'position':failed,'card':p['card'],'logic_frames':p.get('age'),
                        'status':'process_error','trace':log.decode(errors='replace')[-12000:]}
                    if failed not in known: report['results'].append(row);known.add(failed);save()
                    print('进程异常，记录并继续下一张：'+str(failed),flush=True);break
                if time.monotonic()-batch_start>7200: raise TimeoutError('单批次超过两小时，保留断点')
            # 每批结束只读一次完整原始事件，补齐断线/读取边界时尚未收到的完成记录。
            full=get(PRIVATE+'/User/card-sweep-events.jsonl')
            if full:
                batchfile.write_bytes(full)
                for line in full.splitlines():
                    try:event=json.loads(line)
                    except json.JSONDecodeError:continue
                    if event.get('tag')!=tag or event.get('event')!='result':continue
                    row=event['result']
                    if row['position'] not in known:
                        known.add(row['position']);report['results'].append(row)
                report['results'].sort(key=lambda row:row['position'])
            (out/f'batch-{first:04d}-runtime.log').write_bytes(get('files/lstg_log.txt'))
            if args.timeline:
                raw=get(PRIVATE+'/User/card-sweep-timeline.jsonl')
                if raw: (out/f'timeline-{first:04d}.jsonl').write_bytes(raw)
            next_index=max([first,*[r['position']+1 for r in report['results']]])
            if next_index<=first: raise RuntimeError('批次没有推进，停止以免空转')
            save()
        report['complete']=True;save()
        print('全卡采样完成：'+str(len(report['results'])),flush=True)
    finally:
        call('shell','am','force-stop',PACKAGE,check=False)
        if not args.skip_restore:
            call('install','-r',args.apk)
            print('已恢复原发行APK；原玩家数据目录未改动。',flush=True)

if __name__=='__main__': main()
