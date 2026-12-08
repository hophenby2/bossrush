#!/usr/bin/env python3
"""以真实来弹迫使原有持续控制方式改变计数；宽度、时间余量、局部U为次要修饰。"""
import argparse
import csv
import json
import math
import hashlib
import gzip
from pathlib import Path
import numpy as np

HERE=Path(__file__).resolve().parent
PARAMETERS={'horizon_frames':120,'reaction_frames':12,'holding_decision_frames':3,
            'position_margin':1.,'margin_offsets':'center + eight square offsets',
            'landing_comfort_preference':[8.,4.,2.],
            'landing_refinement_radii':[.5,1.,2.,4.],'landing_max_extra_distance':4.,
            'low_speed':2.,'high_speed':4.5,'local_search_step':.5,
            'refuge_width_step':.25,'precision_span':12.,'reading_span':28.,
            'timing_error_frames':3.,'delay_test_limit_frames':120,
            'reading_radius':32.,'follow_max_speed':2.,'player_a':0.,'player_b':0.}
PARAMETERS.update({'ring_initial_min_points':32,'ring_tracking_min_points':8,'ring_fit_max_rms':.5,
                   'ring_max_gap_to_median':1.6,'ring_max_angular_gap_degrees':20,
                   'ring_envelope_role':'identity within continuous laser lanes only; ordinary point fields retain actual holes',
                   'th10_laser_forecast':'visible constant growth/motion and at most one deterministic reflection'})


def event_weight(event):
    gap=max(0.,min(float(event['actual_gap']),float(event.get('traversal_gap',event['actual_gap']))))
    u=max(0.,float(event['U']))
    move=float(event['arrive'])-float(event['depart'])
    warning=max(0.,float(event['warning']))
    available=max(0.,warning-PARAMETERS['reaction_frames']-move)
    delay=max(0.,float(event.get('verified_delay_tolerance',event['delay_tolerance'])))+max(0.,float(event.get('early_tolerance',0)))
    reading=1+min(u/PARAMETERS['reading_span'],3)
    precision=(PARAMETERS['precision_span']/(gap+PARAMETERS['precision_span']))**2
    time=max((PARAMETERS['reaction_frames']/(available+PARAMETERS['reaction_frames']))**2,
             (PARAMETERS['timing_error_frames']/(delay+PARAMETERS['timing_error_frames']))**2)
    # 弹列标签只说明运动规律，不能推出原安全通道仍可用，不据此改变分数。
    return reading*(1+precision+time)


def read_card(base,spec,include_events=False):
    key=spec['key'];folder=base/str(spec['level'])/'bossrush/User'
    capture=json.loads((folder/f'{key}.capture.json').read_text())
    result=json.loads((folder/f'{key}.refuge.json').read_text())
    assert capture['complete'] and capture['geometry_complete'] and capture['lifecycle_complete'],key
    assert capture['feedback'] and not capture['observation_only'],key
    assert capture.get('live_geometry_encoding')=='float64',f'{key}: 手写几何未保留Lua双精度'
    assert capture['sampled_frames']==result['frames'],f'{key}: 帧状态和策略帧数不同'
    with gzip.open(folder/f'{key}.frames.f32.gz','rb') as stream:
        states=np.frombuffer(stream.read(),dtype='<f4').reshape(-1,12)
    assert len(states)==result['frames'] and np.isfinite(states).all(),key
    assert np.all(np.diff(states[:,11])==1),f'{key}: 宿主帧有缺口'
    assert int(np.sum(states[:,1],dtype=np.float64))==capture['records'],f'{key}: 几何记录数不闭合'
    with (folder/f'{key}.events.tsv').open() as stream:events=list(csv.DictReader(stream,delimiter='\t'))
    assert all('executed' in e and 'kind' in e for e in events),f'{key}: 缺少完整动作分类'
    for event in events:
        verified=max(0,result['frames']-1-int(event['arrive'])-12)
        event['verified_delay_tolerance']=min(float(event['delay_tolerance']),verified)
        event['delay_right_censored']=float(event['delay_tolerance'])>=min(120,verified)
    contacted=[e for e in events if int(e['actual_closure'])>=0]
    selections=[e for e in contacted if int(e.get('stream_selection',0))]
    confirmed=[e for e in events if int(e['region_closure_tick'])>=0 and int(e['executed'])]
    seconds=result['frames']/60
    weights=[event_weight(e) for e in confirmed]
    raw=100*sum(weights)/seconds
    native=capture.get('native_collision_frames',0)
    assert native==result['collision_frames'],f'{key}: 原生和几何接触不一致'
    lines=(folder/f'{key}.hits.tsv').read_text().splitlines()
    assert capture.get('native_collision_ticks',[])==[int(line.split()[0]) for line in lines[1:] if line.strip()],f'{key}: 接触时刻不一致'
    assert result['position_margin']==PARAMETERS['position_margin'],f'{key}: 混用不同站位容错'
    death_frames=int(np.count_nonzero(states[:,9]));state_hit_frames=int(np.count_nonzero(states[:,10]))
    valid=result['collision_frames']==native==result['late_notices']==result['margin_violation_frames']==death_frames==state_hit_frames==0
    route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
    commands=np.loadtxt(folder/f'{key}.commands.tsv',skiprows=1,ndmin=2)
    assert len(commands)==len(route)==result['frames'],f'{key}: 指令或位置记录缺帧'
    assert np.array_equal(commands[:,0],route[:,0]),f'{key}: 指令时序不连续'
    assert np.allclose(commands[:,3:5],route[:,1:3],rtol=0,atol=1e-4),f'{key}: 指令起点不匹配实测位置'
    feedback_error=np.linalg.norm(commands[:-1,5:7]-route[1:,1:3],axis=1)
    assert np.max(feedback_error,initial=0)<1e-4,f'{key}: 实际走位没有执行规划指令'
    moving=np.linalg.norm(commands[:,5:7]-commands[:,3:5],axis=1)>.01
    classified=np.isin(commands[:,1],[1,2,3,4,5,6])
    event_move=np.isin(commands[:,1],[1,3,4])
    assert np.all(commands[event_move&moving,2]>=0),f'{key}: 移动事件丢失'
    with (folder/f'{key}.continuations.tsv').open() as stream:
        proofs=list(csv.DictReader(stream,delimiter='\t'))
    certified=np.zeros(len(commands),dtype=bool)
    for proof in proofs:
        begin=int(proof['tick']);end=min(len(commands),begin+3)
        assert int(proof['validated_frames'])==int(proof['horizon'])==120
        point=commands[begin:end,5:7]
        assert np.all((point[:,0]>=float(proof['left'])-.01)&(point[:,0]<=float(proof['right'])+.01))
        assert np.all((point[:,1]>=float(proof['bottom'])-.01)&(point[:,1]<=float(proof['top'])+.01))
        certified[begin:end]=True
    assert np.all(certified[commands[:,1]==6]),f'{key}: 区域内延续移动缺证书'
    unclassified=int(np.count_nonzero(moving&~classified))
    score_eligible=valid and unclassified==0
    profile=np.zeros(result['frames'])
    for e,w in zip(confirmed,weights):profile[min(len(profile)-1,int(e['depart']))]+=w
    window=min(600,len(profile))
    cumulative=np.cumsum(np.r_[0.,profile])
    sums=(cumulative[window:]-cumulative[:-window])*100*60/window
    row={**spec,'status':('valid' if score_eligible else 'movement_classification_pending') if valid else 'policy_failed','seconds':seconds,
         'geometry_route_valid':valid,'score_eligible':score_eligible,
         'unclassified_horizontal_moving_frames':unclassified,
         'moving_frames':int(np.count_nonzero(moving)),
         'command_feedback_error_max':float(np.max(feedback_error,initial=0)),
         'host_frames':result['frames'],'geometry_records':capture['records'],
         'source_ticks':capture['sourceTicks'],'seed':capture['seed']+spec['index']*7919,
         'moves':len(events),'confirmed_switches':len(confirmed),
         'stream_selections':len(selections),'old_point_contacts':len(contacted),
         'old_point_diagnostic_load':100*sum(event_weight(e) for e in contacted)/seconds,
         'score_kind':'confirmed_stationary_component_closures',
         'region_window_complete_actions':sum(int(e['region_window_complete']) for e in events),
         'timing_right_censored_events':sum(e['delay_right_censored'] for e in contacted),
         'point_closures':sum(int(e['point_closure'])>=0 for e in confirmed),
         'margin_violation_frames':result['margin_violation_frames'],'position_margin':result['position_margin'],
         'unconfirmed_moves':len(events)-len(contacted),'switch_hz':len(confirmed)/seconds,
         'following_frames':result['following_frames'],'distance':result['distance'],
         'geometry_hit_frames':result['collision_frames'],'native_hit_frames':native,
         'late_notices':result['late_notices'],'score':raw if score_eligible else None,
         'player_death_frames':death_frames,'player_hit_state_frames':state_hit_frames,
         'observed_action_load':raw,'sustained_10s_p90':float(np.percentile(sums,90)) if valid else None,
         'event_weight_mean':float(np.mean([event_weight(e) for e in confirmed])) if confirmed else None,
         'refuge_width_median':float(np.median([float(e['actual_gap']) for e in confirmed])) if confirmed else None,
         'traversal_width_median':float(np.median([float(e['traversal_gap']) for e in confirmed])) if confirmed else None,
         'effective_width_median':float(np.median([min(float(e['actual_gap']),float(e['traversal_gap'])) for e in confirmed])) if confirmed else None,
         'warning_median':float(np.median([float(e['warning']) for e in confirmed])) if confirmed else None,
         'reading_median':float(np.median([float(e['U']) for e in confirmed])) if confirmed else None,
         'engine_displacements':int(np.sum(np.linalg.norm(np.diff(route[:,1:],axis=0),axis=1)>4.5001)),
         'capture_fingerprint':capture['fingerprint']}
    if include_events:row['events']=events
    return row


def report(data,path):
    valid=[r for r in data['rows'] if r['status']=='valid']
    failed=[r for r in data['rows'] if r['status']!='valid']
    text=['# 安全区换位：全目录原生运行结果','',
          '本表以实际必须换位的频率为主量。旧版 F/O/K 密度压力分不再用于本表。',
          '**当前策略尚未通过全部主参照，不能据此发布统一的人类难度排名。** 全目录执行用于查明新模型的有效范围和失败条目；没有用降低碰撞、反应或容错要求使结果通过。',
          '这里的分数是本策略在本机体、种子和完整超时窗口下的动作负担，不是全角色的人类难度排名。',
          '规划要求中心及周围八个±1坐标偏移均安全，并优先落在较宽区域内部；实际碰撞框不变。',
          '策略一旦命中、失去站位容错或使用少于12帧的紧急反应，本表不给它一个“低难度分”；状态列保留失败事实。','',
          f"目录 {len(data['rows'])} 条，完整运行 {len(data['rows'])} 条；零命中且满足反应约束 {len(valid)} 条，策略未解 {len(failed)} 条。",
          '包含符卡、关底非符、道中Boss非符及alternate分支；排除道中杂兵和文花帖。','',
          '分数定义和原生参照见[安全区方法说明](安全区换位方法与参照分析.md)。',
          '“确认/动作”先列旧站位邻域被已见攻击侵入，或已观测闭合弹环经过该处、改变环内外身份的换位数，再列实际发起的动作数；预测错报不计分。逐卡数据另存中心点真实被侵入的次数和环壳确认标记。拟合环壳不当作真实碰撞。',
          '“跟随”是同一持续通道的跟随规划所覆盖的帧数，不计作被迫切换；末段队列可能超出自然结卡时刻，不能直接当成精确的已执行移动时长。',
          '“缝宽”取停留区较小横/竖截面宽度与整段移动可用路线束宽度的较小值，单位为游戏坐标；仅在发生换位时修饰分数。','']
    imported=sum(len(run['cards']) for run in data.get('adopted_runs',[]))
    if imported:text.extend([f'其中{imported}项来自本版已自然结束的完整原生专项，余下{len(data["rows"])-imported}项追加运行。两部分使用相同采样/内核指纹、机体、种子基数和站位容错；专项中的策略失败同样全部纳入。源计划与逐文件SHA-256保存在全量JSON，不使用旧版固定自机几何，也不拼接未完成的半段轨迹。',''])
    text.extend(['## 极限安定点的处理','',
        '手长足长大人先前的板底路线只移动3坐标，最近离激光边缘0.05794坐标；整条路线向左或右偏移0.25，都会出现313个接触帧。该路线已废弃，不能用来证明通常躲法只需三次动作。',
        '当前规划检查中心与周围八个±1坐标偏移，并在可达候选中优先选较宽的停留区域。1坐标是统一的操作容错条件，实际自机和攻击判定均未改动；不是按卡名指定走位。',
        '0.5、1、2三档专项及修复前的失败记录见[安定点敏感性数据](tools/threat_v2/refuge_stable_point_audit_20261208.json)。最终修复区分闭合弹环内外的通道身份，并预测可见激光已经确定的一次反射；手长足长大人的三个完整独立种子均为16次换区，原生/几何碰撞、容错失效和紧急反应均为0，见[两波实战录像与走法验收](手长足长大人录像与走法修复.md)。',
        '宽而稳定的普通安全区继续保留。规避的是依赖极限坐标的路线，不能把所有能长时间停留的区域都删除。',''])
    checks=[3000021,3300003,3300024,3000005,3300015,2900105,2900117,3800053,3800047,
            3700027,2900068,2900043,2900094,2900114,2900072]
    text.extend(['## 重点复核','',
                 '下面先给出此前指出异常的条目。没有命中不等于找到了最简走法；次数是这条实际路线的记录，不宣称是所有路线的理论最小值。',
                 '如状态为策略未解，分数留空；不能用未解路线解释该卡比另一张容易或更难。','',
                 '| 条目 | 确认/动作 | 次/秒 | 单次权重均值 | 跟随帧 | 有效缝宽 | 分数 | 状态 |',
                 '| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |'])
    for key in checks:
        r=next((r for r in data['rows'] if r['key']==key),None)
        if r is None:continue
        width='—' if r['effective_width_median'] is None else f"{r['effective_width_median']:.2f}"
        score='—' if r['score'] is None else f"{r['score']:.2f}"
        weight='—' if r['event_weight_mean'] is None else f"{r['event_weight_mean']:.2f}"
        text.append(f"| {r['name']} | {r['confirmed_switches']}/{r['moves']} | {r['switch_hz']:.3f} | {weight} | {r['following_frames']} | {width} | {score} | {'有效' if r['status']=='valid' else '策略未解'} |")
    selected={r['key']:r for r in data['rows']}
    if all(k in selected for k in [3000005,3300003]):
        red,nitori=selected[3000005],selected[3300003]
        if red['score'] is not None and nitori['score'] is not None and red['score']<nitori['score']:
            text.extend(['',
                f"本实验仍把红色幻想乡排在荷取一非之下：前者频率 {red['switch_hz']:.3f}、单次权重 {red['event_weight_mean']:.2f}，后者频率 {nitori['switch_hz']:.3f}、单次权重 {nitori['event_weight_mean']:.2f}。这是公式 `100×频率×平均单次权重` 的直接结果，不能宣布人类体感排序已经校准。",
                '这套点判定宿主、单种子和局部走位策略尚未覆盖手操精度、记忆路线与所有持续区域的识别。表中的“有效”只证明本条路线通过了明确的碰撞和反应约束；不证明它是最简路线，也不证明分数能代替真人通关难度。'])
    text.extend(['','![四张主参照的实际自机坐标与确认换位时刻](tools/threat_v2/figures/refuge_reference_timeline.png)','',
                 '图中曲线是自机的游戏坐标，不是子弹轨迹。红色竖线表示确认过的离开时刻；浅灰竖线为未确认动作。',
                 '全体结果也保留未确认动作数，便于发现局部预测造成的多余走位。',''])
    works={}
    for r in data['rows']:works.setdefault(r['work'],[]).append(r)
    for work,rows in works.items():
        text.extend([f'## {work}','',
                     '| 键 | 条目 | 秒 | 确认/动作 | 次/秒 | 跟随帧 | 缝宽中位数 | 分数 | 原生/几何命中帧 | 状态 |',
                     '| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |'])
        for r in rows:
            width='—' if r['effective_width_median'] is None else f"{r['effective_width_median']:.2f}"
            score='—' if r['score'] is None else f"{r['score']:.2f}"
            status='有效' if r['status']=='valid' else f"策略未解；紧急反应 {r['late_notices']} 次，容错失效 {r['margin_violation_frames']} 帧，死亡/受击状态 {r['player_death_frames']}/{r['player_hit_state_frames']} 帧"
            name=r['name'].replace('|','\\|')
            text.append(f"| {r['key']} | {name} | {r['seconds']:.2f} | {r['confirmed_switches']}/{r['moves']} | {r['switch_hz']:.3f} | {r['following_frames']} | {width} | {score} | {r['native_hit_frames']}/{r['geometry_hit_frames']} | {status} |")
        text.append('')
    path.write_text('\n'.join(text)+'\n')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',type=Path,required=True)
    parser.add_argument('--out',type=Path,default=HERE/'refuge_all_20261208.json')
    args=parser.parse_args()
    plan=json.loads((args.run_dir/'plan.json').read_text())
    rows=[read_card(args.run_dir,r,r['key'] in {3000021,3300003,3300024,3000005}) for r in plan['cards']]
    assert all(r['capture_fingerprint']==plan['fingerprint'] for r in rows),'同一报告混入不同源码采样'
    by_key={key:b['id'] for b in plan.get('batches',[]) for key in b['keys']}
    for row in rows:row['execution_batch']=by_key.get(row['key'])
    for imported in plan.get('adopted_runs',[]):
        keys={c['key'] for c in imported['cards']}
        for row in rows:
            if row['key'] in keys:row['execution_batch']='complete-native-validation';row['source_run']=imported['source_run']
    assert plan['position_margin']==PARAMETERS['position_margin']
    data={'method':'refuge-online-3','parameters':PARAMETERS,'score_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'expected':len(plan['cards']),
          'completed':len(rows),'run_dir':str(args.run_dir.resolve()),'fingerprint':plan['fingerprint'],
          'batch_size':plan.get('batch_size',0),'runner_sha256':plan.get('runner_sha256'),
          'execution_attempts':plan.get('execution_attempts',[]),'resumed_current_run':plan.get('resumed_current_run',False),
          'adopted_runs':plan.get('adopted_runs',[]),
          'raw_capture_reused':plan.get('raw_capture_reused',False),
          'execution_batches':plan.get('batches',[]),
          'rows':rows}
    args.out.write_text(json.dumps(data,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    report(data,HERE.parents[1]/'安全区换位全目录报告.md')
    print('完整汇总',len(rows),'策略未解',sum(r['status']!='valid' for r in rows))


if __name__=='__main__':main()
