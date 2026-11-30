#!/usr/bin/env python3
"""汇总全卡原生采样；保留巡检/正常速度口径，不将单独分位数相加冒充FPS。"""
import argparse
from collections import Counter,defaultdict
import csv
import json
from pathlib import Path

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('directory',type=Path)
    ap.add_argument('--partitions',type=Path,nargs='*',default=[])
    ap.add_argument('--coverage-retests',type=Path,nargs='*',default=[],help='已完整重跑的相同目录卡目可填补未扫描的原目录位置；保留原采样位置和文件来源')
    ap.add_argument('--output',type=Path)
    args=ap.parse_args();folder=args.output or args.directory;folder.mkdir(parents=True,exist_ok=True)
    inputs=[args.directory,*args.partitions]
    report=json.loads((inputs[0]/'results.json').read_text())
    manifest=json.loads((inputs[0]/'manifest.json').read_text())
    cases={};resolutions={};rechecks={};sources=[];speeds=set()
    for source in inputs:
        part=json.loads((source/'results.json').read_text())
        assert part['source_commit']==report['source_commit'],'不能混合不同提交的巡检'
        sources.append({k:v for k,v in part.items() if k!='results'})
        speeds.update(part.get('sweep_speeds',[part.get('speed')]))
        for case in part['results']:
            position=case['position']
            assert position not in cases,('重复位置',position)
            assert manifest[position-1]['id']==case['card']['id'],('卡目发生变化',position)
            cases[position]=case
        resolution_path=source/'resolutions.json'
        if resolution_path.exists(): resolutions.update(json.loads(resolution_path.read_text()))
        recheck_path=source/'rechecks.json'
        if recheck_path.exists(): rechecks.update(json.loads(recheck_path.read_text()))
    coverage_retests=[]
    for source in args.coverage_retests:
        retest=json.loads((source/'results.json').read_text())
        assert retest['source_commit']==report['source_commit']
        coverage_retests.append({k:v for k,v in retest.items() if k!='results'})
        for case in retest['results']:
            position=case['card']['ordinal']
            assert manifest[position-1]['id']==case['card']['id']
            if position in cases:continue
            cases[position]=dict(case,position=position,coverage_retest_position=case['position'],
                coverage_retest_file=str(source/'results.json'))
    report=dict(report,results=[cases[k] for k in sorted(cases)],total=len(manifest),
        complete=set(cases)==set(range(1,len(manifest)+1)),
        all_batches_completed=all(s.get('complete') for s in sources+coverage_retests),
        coverage_retest_sources=coverage_retests,
        sweep_speeds=sorted(x for x in speeds if x is not None),sampling_sources=sources)
    if folder not in inputs:
        (folder/'results.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
        (folder/'resolutions.json').write_text(json.dumps(resolutions,ensure_ascii=False,indent=2)+'\n')
        (folder/'rechecks.json').write_text(json.dumps(rechecks,ensure_ascii=False,indent=2)+'\n')
        (folder/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
    rows=[]
    for original in report['results']:
        resolved=resolutions.get(str(original['card']['id'])) if original['status']!='completed' else None
        recheck=rechecks.get(str(original['card']['id']))
        latest=recheck or resolved
        case=latest['result'] if latest else original
        assert case['card']['id']==original['card']['id']
        status=case['status']
        if status=='completed' and original['status']!='completed' and latest.get('kind') not in ('diagnostic','rerun'):
            status='completed_after_fix'
        metrics=case.get('metrics',{})
        logic=metrics.get('logic.combat.normal',{})
        fallback=False
        if logic.get('count',0)<24:
            logic=metrics.get('logic.combat.accelerated',metrics.get('logic.accelerated',{}));fallback=True
        draw=metrics.get('render.normal',metrics.get('render.accelerated',{}))
        interval=metrics.get('display_interval.normal',{})
        obj=metrics.get('ObjFrame.normal',metrics.get('ObjFrame.accelerated',{}))
        collision=metrics.get('CollisionCheck.normal',metrics.get('CollisionCheck.accelerated',{}))
        submit=case.get('native_submit',{})
        windows=case.get('windows',[])
        peak=max(windows,key=lambda w:w['objects'],default={})
        slow_sample=max(windows,key=lambda w:w.get('logic_ms',0),default={})
        gpu=submit.get('total_ms',0)/max(1,submit.get('frames',0))
        clues=[]
        if obj.get('p95_ms',0)>8: clues.append('对象更新')
        if collision.get('p95_ms',0)>4: clues.append('碰撞')
        if draw.get('p95_ms',0)>8: clues.append('Lua绘制/命令生成')
        if gpu>8 or submit.get('maximum_window_p95_ms',0)>20: clues.append('原生绘制提交/驱动')
        if any('clearbullet.lua' in s['stack'] for s in case.get('stacks',[])[:5]): clues.append('消弹扫描')
        if not clues: clues.append('待正常速度复跑')
        card=case['card']
        stacks=case.get('stacks',[])
        source_stacks=[s for s in stacks if ' main.lua:' not in s['stack'][:35]]
        row={'position':original['position'],'source':card['source'],'card':card['id'],'title':card['title'],
            'coverage_retest_file':original.get('coverage_retest_file'),'coverage_retest_position':original.get('coverage_retest_position'),
            'status':status,'original_status':original['status'],
            'resolution_kind':latest.get('kind') if latest else None,
            'retested':latest is not None,'retest_file':latest.get('retest_file') if latest else None,
            'mode':case.get('entry_mode'),'logic_frames':case.get('logic_frames'),
            'wall_s':case.get('elapsed_s'),'normal_logic_samples':metrics.get('logic.combat.normal',{}).get('count',0),
            'logic_used_accelerated':fallback,'logic_mean_ms':logic.get('mean_ms'),'logic_p95_ms':logic.get('p95_ms'),
            'logic_p99_ms':logic.get('p99_ms'),'object_p95_ms':obj.get('p95_ms'),
            'logic_thread_cpu_mean_ms':metrics.get('logic.thread_cpu.normal',{}).get('mean_ms'),
            'render_thread_cpu_mean_ms':metrics.get('render.thread_cpu.normal',{}).get('mean_ms'),
            'logic_no_bomb_p95_ms':metrics.get('logic.no_bomb.normal',{}).get('p95_ms'),
            'logic_bomb_p95_ms':metrics.get('logic.bomb.normal',{}).get('p95_ms'),
            'render_no_bomb_p95_ms':metrics.get('render.no_bomb.normal',{}).get('p95_ms'),
            'render_bomb_p95_ms':metrics.get('render.bomb.normal',{}).get('p95_ms'),
            'probe_version':case.get('probe_version',1),
            # 早期探针未逐例保存指纹时保留空值，不能误归到恢复断点后的最新APK/倍率。
            'speed':case.get('speed'),'probe_sha256':case.get('probe_sha256'),
            'apk_sha256':case.get('base_apk_sha256'),
            'invulnerability':case.get('invulnerability'),
            'normal_regular_window':case.get('normal_window_policy',{}).get('regular'),
            'normal_bomb_window':case.get('normal_window_policy',{}).get('bomb'),
            'collision_p95_ms':collision.get('p95_ms'),'render_mean_ms':draw.get('mean_ms'),
            'render_p95_ms':draw.get('p95_ms'),'display_p50_ms':interval.get('p50_ms'),
            'display_p95_ms':interval.get('p95_ms'),'submit_mean_ms':gpu,
            'submit_max_window_p95_ms':submit.get('maximum_window_p95_ms'),
            'peak_objects':peak.get('objects'),'peak_age':peak.get('age'),
            'slowest_sample_age':slow_sample.get('age'),'slowest_sample_logic_ms':slow_sample.get('logic_ms'),
            'slowest_sample_mode':slow_sample.get('mode'),'slowest_sample_objects':slow_sample.get('objects'),
            'peak_enemy_bullets':max((w.get('groups',{}).get('1',0)+w.get('groups',{}).get('12',0) for w in windows),default=0),
            'peak_player_bullets':max((w.get('groups',{}).get('3',0) for w in windows),default=0),
            'peak_orphan_lasers':max((w['orphan_lasers'] for w in windows if 'orphan_lasers' in w),default=None),
            'peak_stale_indestructible':max((w['stale_indestructible'] for w in windows if 'stale_indestructible' in w),default=None),
            'bomb_attempts':len(case.get('bombs',[])),'bombs_fired':sum(bool(b['fired']) for b in case.get('bombs',[])),
            'profile_samples_retained':sum(s['samples'] for s in stacks),
            'main_boundary_samples':sum(s['samples'] for s in stacks if ' main.lua:' in s['stack'][:35]),
            'source_stack_1':source_stacks[0]['stack'] if source_stacks else None,
            'source_stack_2':source_stacks[1]['stack'] if len(source_stacks)>1 else None,
            'source_stack_3':source_stacks[2]['stack'] if len(source_stacks)>2 else None,
            'clues':'、'.join(clues)}
        row['rerun_priority']=round(max(logic.get('p95_ms',0),draw.get('p95_ms',0),gpu)+
            max(0,interval.get('p95_ms',0)-25)*.3,2)
        rows.append(row)
    rows.sort(key=lambda x:x['position'])
    if not rows: return
    with (folder/'cards.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]));writer.writeheader();writer.writerows(rows)
    by_source=defaultdict(list)
    for row in rows: by_source[row['source']].append(row)
    rank=sorted(rows,key=lambda x:x['rerun_priority'],reverse=True)
    summary={'complete':report['complete'],'source_commit':report['source_commit'],
        'total':report.get('total'),'attempted':len(rows),'status':dict(Counter(x['status'] for x in rows)),
        'retested':sum(row['retested'] for row in rows),
        'sources':{k:{'count':len(v),'status':dict(Counter(x['status'] for x in v))} for k,v in by_source.items()},
        'priority':rank[:80],'failures':[x for x in rows if x['status'] not in ('completed','completed_after_fix')]}
    (folder/'summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n')
    text=[f"安卓全卡采样（{report['source_commit'][:8]}）",'',
        f"覆盖：{len(rows)} / {report.get('total','?')}；状态：{dict(Counter(x['status'] for x in rows))}。",'',
        '方法与边界：',
        '- 使用实际安卓ARM64引擎和素材。最初使用发行APK；后续私有诊断包含已记录的源码修复。各项保留包体、探针和Lua修复哈希，不能把混合版本的数据视为单一版本基准。',
        '- 每项走正式混沌模式入口；不在随机池中的项目走符卡练习。项目原生灵梦持续射击，交替低速，900逻辑帧尝试扔雷，沿用实际库存/恢复。探针使用保护或正式调试无敌，方式按版本保存；探针异常另行归档纠正。',
        '- 不锁Boss血量，不按固定帧数强杀；击破、原作控制器结束或原有超时后才记完成。十分钟逻辑时间未结束另记watchdog。',
        f"- 巡检采用过的加速倍率：{report.get('sweep_speeds',[report.get('speed')])}；V1每900步保留36帧单步窗口，V2将常规窗口错开450步并保留雷窗，后期部分巡检缩短为6步窗口。逐例窗口参数或对应探针源码均保留。巡检跳过中间绘制，不能直接推断正常FPS。",
        '- 表中逻辑P95优先用正常速度战斗窗口，样本不足时标记使用巡检数据；绘制提交是CPU/驱动耗时，并非GPU硬件时间戳。',
        '- P95属于不同样本，不能相加当作同一帧；显示间隔含模拟器调度、驱动与观测开销。需要正常速度复跑才能确认持续掉帧。',
        '- 安卓ARM64模拟器结果不代表骁龙8E真机。未完成和报错项目单独保留，不能算通过。','',
        '优先复跑列表（巡检筛选，不是最终结论）：','',
        '|卡号|作品|名称|逻辑P95 ms|绘制P95 ms|提交均值 ms|对象峰值|线索|',
        '|---:|---|---|---:|---:|---:|---:|---|']
    for r in rank[:40]:
        def fmt(k): return f"{r[k]:.2f}" if isinstance(r.get(k),(int,float)) else '—'
        text.append(f"|{r['card']}|{r['source']}|{r['title'].replace('|','／')}|{fmt('logic_p95_ms')}|{fmt('render_p95_ms')}|{fmt('submit_mean_ms')}|{r['peak_objects']}|{r['clues']}|")
    (folder/'analysis.zh-CN.md').write_text('\n'.join(text)+'\n')
    print(json.dumps({k:summary[k] for k in ['attempted','total','complete','status']},ensure_ascii=False))

if __name__=='__main__': main()
