#!/usr/bin/env python3
"""带真实自机反馈的安全区策略运行。全目录排除道中杂兵，不修改发弹与生命参数。"""
import argparse
import gzip
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_COMPLETED
from threading import Event
import hashlib
import json
import os
import shutil
from pathlib import Path
import subprocess
import time
from capture_complete import APP, LEVELS
from capture_audit import source_fingerprint, verify_app
from capture_complete import capture
from capture_complete import require_completed

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def selected():
    # 完整目录含原生练习登记的两条alternate非符，不能只按boss/mid漏掉它们。
    rows = json.loads((HERE / 'all_cards_20261207.json').read_text())['rows']
    return [r for r in rows if r.get('role') != 'road' and r['level'] != 31]


def build(folder, kernel_source=None):
    library = folder / 'librefuge.dylib'
    source = folder / 'refuge_kernel.cpp'
    kernel_source=kernel_source or HERE/'refuge_kernel.cpp'
    if source.exists():
        assert source.read_bytes()==kernel_source.read_bytes(), '已有运行保存了另一版内核，请使用新运行目录'
    else:
        shutil.copy2(kernel_source, source)
    subprocess.run(['clang++', '-O3', '-std=c++17', '-ffp-contract=off', '-DREFUGE_LIBRARY',
                    '-dynamiclib', str(source), '-lz', '-o', str(library)], check=True)
    return library


def require_validation(gate,fingerprint,scope,diagnostic=False):
    source,kernel=fingerprint.rsplit(':',1)
    assert gate['kernel_sha256']==kernel,'先验证本版内核再全目录运行'
    assert gate['source_fingerprint']==source,'原生采样源码变化，需重新验收'
    if diagnostic:
        assert gate.get('sampling_passed') and gate.get('technical_passed'),'本版采样和物理约束技术核验尚未通过'
        assert gate.get('geometry_oracle_points',0)>=650480,'缺少正式判定逐点对照'
    else:
        assert gate['passed'] and gate.get('sample_reference_passed'),'安全区难度参照验证尚未通过'
        assert set(scope)<=set(gate.get('audited_levels',[])),'指定作品未通过本版专项验收'
        assert len({r['seed'] for r in gate.get('hands_normal_route_validation',[])})>=3,'先完成三个种子的正常通道验收'


def final_batch_complete(folder,batch,fingerprint,seed,margin,start_area=None,target_policy=None):
    """同一运行恢复时，只跳过已经完整迁入汇总目录且仍通过审计的整批。"""
    target=folder/str(batch['level'])/'bossrush/User'
    present=[(target/f'{key}.capture.json').exists() for key in batch['keys']]
    if not any(present):return False
    assert all(present),f"{batch['id']}: 汇总目录只有部分条目，不能当作整批完成"
    for key in batch['keys']:
        meta=json.loads((target/f'{key}.capture.json').read_text());result=json.loads((target/f'{key}.refuge.json').read_text())
        require_completed(meta)
        assert meta['fingerprint']==fingerprint and meta['seed']==seed,'恢复时源码或种子不同'
        assert meta['sampled_frames']==result['frames'] and result['position_margin']==margin
        if start_area is not None:assert result.get('setup_goal',[0,-176])==start_area,'恢复时初始择位不同'
        if target_policy is not None:assert result.get('target_policy','nearest')==target_policy,'恢复时择位算法不同'
        assert meta.get('native_collision_frames',0)==result['collision_frames']
        lines=(target/f'{key}.hits.tsv').read_text().splitlines()
        assert meta.get('native_collision_ticks',[])==[int(line.split()[0]) for line in lines[1:] if line.strip()]
        with gzip.open(target/f'{key}.frames.f32.gz','rb') as stream:assert len(stream.read())==result['frames']*48
        for suffix in ['route.tsv','events.tsv','commands.tsv','continuations.tsv','region_masks.bin.gz','identity.tsv']:assert (target/f'{key}.{suffix}').exists()
        from score_refuge import read_region_masks
        read_region_masks(target/f'{key}.region_masks.bin.gz')
    return True


def adopt_complete_run(source,destination,expected,fingerprint,seed,margin,start_area=None,target_policy=None,start_areas=None):
    """纳入本版已完成的完整专项；逐文件保留原指纹和字节，不采用旧版固定站位归档。"""
    source=source.resolve();source_plan=source/'plan.json';plan=json.loads(source_plan.read_text())
    assert plan['fingerprint']==fingerprint and plan['seed_base']==seed and plan['position_margin']==margin
    for spec in plan['cards']:
        key=str(spec['key'])
        actual=plan.get('start_areas',{}).get(key,plan.get('start_area',[0,-176]))
        required=(start_areas or {}).get(key,start_area or [0,-176])
        assert actual==required,'不能混入另一条择位路线'
    if target_policy is not None:assert plan.get('target_policy','nearest')==target_policy,'不能混用最近点和通道择位'
    proof={'source_run':str(source),'source_plan_sha256':hashlib.sha256(source_plan.read_bytes()).hexdigest(),
           'runner_sha256':plan['runner_sha256'],'cards':[]}
    for spec in plan['cards']:
        key=spec['key'];assert key in expected,'专项含当前清单之外的条目'
        src=source/str(spec['level'])/'bossrush/User';dst=destination/str(spec['level'])/'bossrush/User'
        meta=json.loads((src/f'{key}.capture.json').read_text());result=json.loads((src/f'{key}.refuge.json').read_text())
        assert result.get('setup_goal',[0,-176])==(start_areas or {}).get(str(key),start_area or [0,-176]),'专项实际初始择位不同'
        require_completed(meta)
        assert meta['spec']==expected[key] and meta['fingerprint']==fingerprint and meta['seed']==seed
        assert meta['feedback'] and not meta['observation_only'] and meta['live_geometry_encoding']=='float64'
        assert meta['ended']=='card_end' and meta['sampled_frames']==result['frames'] and result['position_margin']==margin
        assert meta.get('native_collision_frames',0)==result['collision_frames']
        lines=(src/f'{key}.hits.tsv').read_text().splitlines()
        assert meta.get('native_collision_ticks',[])==[int(line.split()[0]) for line in lines[1:] if line.strip()]
        with gzip.open(src/f'{key}.frames.f32.gz','rb') as stream:assert len(stream.read())==result['frames']*48
        for suffix in ['route.tsv','events.tsv','commands.tsv','continuations.tsv','region_masks.bin.gz','identity.tsv']:assert (src/f'{key}.{suffix}').exists()
        from score_refuge import read_region_masks
        read_region_masks(src/f'{key}.region_masks.bin.gz')
        dst.mkdir(parents=True,exist_ok=True);hashes={}
        for path in sorted(src.glob(f'{key}.*'),key=lambda p:p.name.endswith('.capture.json')):
            digest=hashlib.sha256(path.read_bytes()).hexdigest();target=dst/path.name
            if target.exists():assert hashlib.sha256(target.read_bytes()).hexdigest()==digest,'专项与目标已有文件不一致'
            else:
                temporary=target.with_name(target.name+'.adopt.tmp');shutil.copy2(path,temporary);temporary.replace(target)
            hashes[path.name]=digest
        proof['cards'].append({'key':key,'files':hashes})
    return proof


def discover(folder, fingerprint, levels=None):
    """从本次运行包的实际练习目录重新取清单，不依赖旧报告里的行号。"""
    def one(level):
        data = folder / 'catalogue' / str(level); data.mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_TEST='threat-capture',
                   BOSSRUSH_MAC_HEADLESS=os.getenv('BOSSRUSH_MAC_HEADLESS','1'),
                   BOSSRUSH_CAPTURE_LEVEL=str(level), BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint,
                   BOSSRUSH_CAPTURE_CATALOGUE_ONLY='1')
        env.pop('BOSSRUSH_CAPTURE_KEYS', None)
        with (data / 'catalogue.log').open('w') as log:
            subprocess.run([str(APP)], cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=90, check=True)
        manifest = json.loads((data / 'bossrush/User/capture-manifest.json').read_text())
        return [r for r in manifest['cards'] if r.get('role') != 'road' and r['level'] != 31]
    rows = []
    with ThreadPoolExecutor(max_workers=3) as pool:
        for result in pool.map(one, levels or LEVELS): rows.extend(result)
    assert len({r['key'] for r in rows}) == len(rows)
    return sorted(rows, key=lambda r:r['key'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--kernel-source',type=Path,help='可选的内核源码快照；保存并编译该文件，指纹仍按实际字节计算')
    parser.add_argument('--keys')
    parser.add_argument('--levels',help='仅运行指定作品的全部符卡和非符，如29,30,32,33')
    parser.add_argument('--probe-frames', type=int)
    parser.add_argument('--workers', type=int, default=2)
    parser.add_argument('--show-window',action='store_true',help='仅人工调试时显示窗口；默认原生无窗口运行')
    parser.add_argument('--position-margin',type=float,default=1.,help='规划时同时检验八个站位偏移，实际碰撞框不变')
    parser.add_argument('--seed-base',type=int,default=20260916)
    parser.add_argument('--start-area',default='0,-208',help='从实际起点步行前往的粗粒度初始区域x,y；不修改出生点')
    parser.add_argument('--start-area-for',action='append',default=[],metavar='KEY:X,Y',help='为明确登记的单卡设置不同初始整位区域；需--batch-size 1，求解算法不按卡名分支')
    parser.add_argument('--target-policy',choices=['nearest','reserve'],default='reserve',help='历史运行兼容字段；当前在线选择统一使用二维安全区综合代价')
    parser.add_argument('--batch-size',type=int,default=0,help='每个独立进程的条目上限；0表示每作品一个进程')
    parser.add_argument('--record-view',action='store_true',help='在同一次闭环运行保存实际弹场与分级安全区，需--batch-size 1')
    parser.add_argument('--adopt-native-run',action='append',type=Path,help='纳入同版、同种子、完整结束且判定一致的专项观测；保留源文件哈希')
    parser.add_argument('--diagnostic',action='store_true',help='技术核验后执行全目录诊断，保留策略失败；不将其宣称为难度排序验收通过')
    parser.add_argument('--validation',type=Path,default=HERE/'refuge_validation.json')
    args = parser.parse_args()
    assert not args.record_view or args.batch_size==1, '--record-view需要--batch-size 1'
    start_area=list(map(float,args.start_area.split(',')))
    assert len(start_area)==2 and -184<=start_area[0]<=184 and -208<=start_area[1]<=192
    start_areas={}
    for value in args.start_area_for:
        key,xy=value.split(':');key=str(int(key));xy=list(map(float,xy.split(',')))
        assert len(xy)==2 and -184<=xy[0]<=184 and -208<=xy[1]<=192 and key not in start_areas
        start_areas[key]=xy
    assert not start_areas or args.batch_size==1,'单卡初始区域需要--batch-size 1'
    os.environ['BOSSRUSH_REFUGE_AREA_X']=str(start_area[0]);os.environ['BOSSRUSH_REFUGE_AREA_Y']=str(start_area[1])
    os.environ['BOSSRUSH_REFUGE_TARGET_POLICY']=args.target_policy
    scope=sorted(set(map(int,args.levels.split(',')))) if args.levels else LEVELS
    assert set(scope)<=set(LEVELS),'未知作品'
    assert not (args.levels and args.keys),'作品全目录与单卡专项不能同时指定'
    os.environ['BOSSRUSH_MAC_HEADLESS']='0' if args.show_window else '1'
    assert 0<=args.position_margin<=4
    folder = args.run_dir.resolve(); folder.mkdir(parents=True, exist_ok=True)
    library = build(folder,args.kernel_source)
    os.environ['BOSSRUSH_REFUGE_LIBRARY'] = str(library)
    os.environ['BOSSRUSH_REFUGE_MARGIN'] = str(args.position_margin)
    verify_app()
    fingerprint = source_fingerprint() + ':' + hashlib.sha256((folder / 'refuge_kernel.cpp').read_bytes()).hexdigest()
    rows = selected()
    validation=None
    if args.keys:
        keys = set(map(int, args.keys.split(',')))
        rows = [r for r in rows if r['key'] in keys]
        assert {r['key'] for r in rows} == keys
    else:
        gate = json.loads(args.validation.read_text())
        require_validation(gate,fingerprint,scope,args.diagnostic)
        validation={'path':str(args.validation.resolve()),'sha256':hashlib.sha256(args.validation.read_bytes()).hexdigest(),
                    'mode':gate.get('validation_mode','difficulty_reference'),'technical_passed':gate.get('technical_passed',False),
                    'difficulty_acceptance_passed':bool(gate.get('sample_reference_passed')),
                    'reference_levels':gate.get('audited_levels',[])}
        rows = discover(folder, fingerprint,scope)
    previous_path=folder/'plan.json';previous=json.loads(previous_path.read_text()) if previous_path.exists() else None
    adopt_paths=args.adopt_native_run or [Path(p['source_run']) for p in (previous or {}).get('adopted_runs',[])]
    if args.keys and adopt_paths:
        # 专项合并同样先查实际目录，不能只相信历史清单中的名称/序号。
        actual=discover(folder,fingerprint,sorted({r['level'] for r in rows}))
        rows=[r for r in actual if r['key'] in keys]
        assert {r['key'] for r in rows}==keys,'当前运行包缺少指定样例'
    assert set(start_areas)<={str(r['key']) for r in rows},'初始区域条目不在运行清单中'
    adopted=[adopt_complete_run(p,folder,{r['key']:r for r in rows},fingerprint,args.seed_base,args.position_margin,start_area,args.target_policy,start_areas) for p in adopt_paths]
    imported_keys=[c['key'] for run in adopted for c in run['cards']]
    assert len(imported_keys)==len(set(imported_keys)),'同一条目来自多个专项'
    by_level = {}
    for row in rows:
        if row['key'] not in imported_keys:by_level.setdefault(row['level'], []).append(row['key'])
    batches=[]
    for level,keys in by_level.items():
        size=args.batch_size or len(keys)
        for begin in range(0,len(keys),size):
            batch_id=f'{level}_{begin:04d}'
            base=folder/'batches'/batch_id if args.batch_size else folder
            batches.append({'id':batch_id,'level':level,'keys':keys[begin:begin+size],'base':str(base)})
    plan = {'fingerprint': fingerprint, 'method': 'refuge-online-4', 'cards': rows,'position_margin':args.position_margin,'seed_base':args.seed_base,
            'runner_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
            'capture_runner_sha256':hashlib.sha256((HERE/'capture_complete.py').read_bytes()).hexdigest(),
            'batch_size':args.batch_size,'batches':batches,'record_view':args.record_view,
            'excluded': 'role=road及文花帖', 'raw_capture_reused': bool(adopted),'adopted_runs':adopted,
            'headless':not args.show_window,
            'start_area':start_area,
            'start_areas':start_areas,
            'target_policy':args.target_policy,
            'levels':sorted({r['level'] for r in rows}),
            'diagnostic':args.diagnostic,'validation':validation,
            'platform': 'macOS arm64 原生调度，真实站位反馈，关闭受击后消弹'}
    attempts=[]
    if previous is not None:
        for field in ['fingerprint','cards','position_margin','seed_base','batch_size','headless']:
            assert previous[field]==plan[field],f'恢复运行的{field}不同，请使用新目录'
        assert previous.get('adopted_runs',[])==adopted,'恢复运行的专项来源不同'
        assert previous.get('start_area',[0,-176])==start_area,'恢复运行的初始择位不同'
        assert previous.get('start_areas',{})==start_areas,'恢复运行的单卡初始择位不同'
        assert previous.get('target_policy','nearest')==args.target_policy,'恢复运行的择位策略不同'
        assert previous.get('diagnostic',False)==args.diagnostic,'恢复运行的诊断模式不同'
        assert previous.get('record_view',False)==args.record_view,'恢复运行的弹场记录模式不同'
        attempts=previous.get('execution_attempts',[{'runner_sha256':previous['runner_sha256'],
                     'scheduled_batch_ids':[b['id'] for b in previous['batches']]}])
    completed_batches=[b for b in batches if args.batch_size and final_batch_complete(folder,b,fingerprint,args.seed_base,args.position_margin,start_areas.get(str(b['keys'][0]),start_area),args.target_policy)]
    completed_ids={b['id'] for b in completed_batches};scheduled=[b for b in batches if b['id'] not in completed_ids]
    # 实际目录导出使用declared_duration；历史清单仍用duration，不补造缺失时限。
    durations={r['key']:r['duration'] if 'duration' in r else r['declared_duration'] for r in rows}
    scheduled.sort(key=lambda b:-sum(durations[k] for k in b['keys']))
    attempts.append({'runner_sha256':plan['runner_sha256'],'scheduled_batch_ids':[b['id'] for b in scheduled],
                     'capture_runner_sha256':plan['capture_runner_sha256'],
                     'verified_completed_batch_ids':sorted(completed_ids),'workers':args.workers})
    plan['execution_attempts']=attempts
    plan['resumed_current_run']=bool(completed_batches)
    (folder / 'plan.json').write_text(json.dumps(plan, ensure_ascii=False, indent=2))
    start = time.monotonic()
    stop=Event();checked=set()
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        jobs = {pool.submit(capture,b['level'],Path(b['base']),fingerprint,b['keys'],args.probe_frames,stop,args.seed_base,args.record_view,start_areas.get(str(b['keys'][0]),start_area)):b
                for b in scheduled}
        pending=set(jobs)
        try:
            while pending:
                done,pending=wait(pending,timeout=1,return_when=FIRST_COMPLETED)
                metadata_paths=(p for b in batches for p in (Path(b['base'])/str(b['level'])/'bossrush/User').glob('*.capture.json'))
                for metadata in metadata_paths:
                    if metadata in checked:continue
                    try:
                        meta=json.loads(metadata.read_text())
                        result=json.loads(metadata.with_name(metadata.name.replace('.capture.json','.refuge.json')).read_text())
                    except (ValueError,FileNotFoundError):continue
                    checked.add(metadata)
                    if meta.get('sampled_frames')!=result['frames']:
                        raise RuntimeError(f"{meta['spec']['key']}: 宿主帧记录与走位帧记录不一致")
                    if meta.get('native_collision_frames',0)!=result['collision_frames']:
                        raise RuntimeError(f"{meta['spec']['key']}: 原生有效接触与几何记录不一致，停止本批，先修判定")
                    hits=metadata.with_name(metadata.name.replace('.capture.json','.hits.tsv')).read_text().splitlines()
                    ticks=[int(line.split()[0]) for line in hits[1:] if line.strip()]
                    if meta.get('native_collision_ticks',[])!=ticks:
                        raise RuntimeError(f"{meta['spec']['key']}: 原生与几何接触的逐帧时刻不一致")
                for job in done:
                    completed=job.result()
                    batch=jobs[job]
                    if args.batch_size:
                        source=Path(batch['base'])/str(batch['level'])/'bossrush/User'
                        destination=folder/str(batch['level'])/'bossrush/User';destination.mkdir(parents=True,exist_ok=True)
                        assert {r['spec']['key'] for r in completed}==set(batch['keys'])
                        for result in completed:
                            key=result['spec']['key']
                            # 进程已退出、文件已关闭压缩；原样迁入汇总目录，保留各批次实际目录清单。
                            files=sorted(source.glob(f'{key}.*'),key=lambda p:p.name.endswith('.capture.json'))
                            for path in files:
                                assert not (destination/path.name).exists(),f'同一条目被重复提交：{path.name}'
                                shutil.move(path,destination/path.name)
                    print('完成批次',batch['id'],len(completed),'耗时',round(time.monotonic()-start),flush=True)
        except BaseException:
            stop.set()
            for job in jobs:job.cancel()
            raise
    missing = [r['key'] for r in rows if not (folder / str(r['level']) / 'bossrush/User' / f"{r['key']}.refuge.json").exists()]
    assert not missing, missing
    print('全部运行完成', len(rows), flush=True)


if __name__ == '__main__': main()
