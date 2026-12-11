#!/usr/bin/env python3
"""按峰值连续1秒、2秒的必要操作负担计分；整卡平均只留作历史诊断。"""
import argparse
import csv
import json
import math
import hashlib
import gzip
import struct
from pathlib import Path
import numpy as np

HERE=Path(__file__).resolve().parent

def classify_reaction_notices(notices):
    """保留完整原始日志，区分远期搜索未完成和实际反应/紧急规划不足。"""
    urgent, forecast_only = [], []
    for notice in notices:
        reason, life, reaction, frame, visible = (int(notice[k]) for k in
            ['reason', 'life', 'reaction', 'frame', 'visible'])
        assert reason in [1, 2, 3], '未知预警记录原因，不能默认为无害'
        # reason 2只表示找不到完整120帧方案。已完成预警、仍有完整12帧
        # 余量时，不能据此声称来不及反应；真实碰撞、容错和执行仍独立验收。
        # 短余量、反应未完成及输入被新威胁打断的标记仍保留为失败。
        if reason == 2 and reaction == 0 and visible >= 0 and frame-visible >= PARAMETERS['reaction_frames'] and life >= PARAMETERS['reaction_frames']:
            forecast_only.append(notice)
        else:
            urgent.append(notice)
    return urgent, forecast_only

PARAMETERS={'horizon_frames':120,'reaction_frames':12,'holding_decision_frames':3,
            'reaction_notice_reporting':{'raw':'raw_solver_notices; original late.tsv retained',
                'forecast_only':'reason=2, served visible warning, reaction=0, contact at least 12 frames away',
                'failures':'all other notices; collisions, margin, input feedback checked independently'},
            'position_margin':1.,'margin_offsets':'center + eight square offsets',
            'safety_horizon_bands':[15,60,120],
            'landing_width_window_frames':15,
            'prediction_model':'constant_velocity_a0_horizon_bands','acceleration_known':False,'acceleration_assumed':0.,'future_trajectory_input':False,
            'direction_error_degrees':1.,
            'forecast_confidence':'15/60/120-frame time bands; fixed +/-1 degree direction estimation error expands laterally with prediction distance into a trapezoid; a=0; replan every three frames',
            'movement_profiles':{'29':{'slow':2.,'fast':4.,'top':208.},
                                 '30':{'slow':2.,'fast':4.,'top':208.},
                                 '32':{'slow':1.6,'fast':4.,'top':208.},
                                 '33':{'slow':2.,'fast':4.5,'top':192.}},
            'input_directions':'8 directions + hold; integer frames, native quantization; source-reported speed scale',
            'local_search_step':.5,
            'refuge_width_step':.25,'precision_span':2.,'reading_span':28.,
            'timing_error_frames':3.,'delay_test_limit_frames':120,
            'reading_radius':32.,'follow_max_speed':2.,'player_a':0.,'player_b':0.}
PARAMETERS.update({'ring_initial_min_points':32,'ring_tracking_min_points':8,'ring_fit_max_rms':.5,
                   'ring_max_gap_to_median':1.6,'ring_max_angular_gap_degrees':20,
                   'ring_envelope_role':'identity within continuous laser lanes only; ordinary point fields retain actual holes',
                   'th10_laser_forecast':'visible constant growth/motion and at most one deterministic reflection'})
PARAMETERS.update({'continuation_horizon_frames':120,'route_planner':'safe_interval_regions_v1',
                   'region_tile_max_size':8,'region_tile_obstacle_size':2,'region_raster_cell_margin':.5,
                   'region_output_loss_rate':6,
                   'region_space_weight':3,'region_area_power':2,
                   'region_area_penalty':'max(400/max(A,1)-1,0)^2 + 10*max(200/max(A,1)-1,0)^4',
                   'region_area_measure':'direct_2d_room_no_neck_borrowing_v1',
                   'region_grid_step':1.,'region_area_scale':400.,
                   'region_area_cost':'max(400/max(A,1)-1,0)^2 + 10*max(200/max(A,1)-1,0)^4; same path-aligned direct 2D usable-area measure; no area through a neck for moving and holding; one-sided space remains usable; current board limits applied after path alignment',
                   'region_predicted_timing_cost':'3 * (3 / (early + late + 4))^2; each shift direction is checked up to 12 frames; no charge for a stationary plan or an already-held initial direction',
                   'planning_preference':'compare region paths within the same certified horizon, at most 120 frames, including movement and waiting; integrate 15-frame path-aligned directly usable free area excluding space through a neck; no future actual trajectory or acceleration',
                   'persistent_destination_preference':'one weighted sum of path-aligned directly usable area, distance, actual direction keys, output coverage and projected traversal flow; no duplicated terminal-area charge',
                   'landing_gap_window':'first 15 frames after arrival, cut by the next actually executed relocation; later closure is a separate future action',
                   'goal_execution':'refresh region certificates every three frames; reuse an unchanged regional route, search again when its weighted cost increases or waiting is cheaper; retain reaction constraints',
                   'static_departure':'connect safe-interval regions and certified corridors after observed reaction delay, then generate inputs; movement and waiting share the same certified horizon; no future births or scripted accelerations are read',
                   'goal_validation':'refresh safe-interval corridor certificates after new observations; no repeated geometry checks on region-certified future routes',
                   'reaction_while_moving':'continue the existing chosen route during the 12-frame reaction latency',
                   'defensive_stop':'count only if continuing the old chosen route actually meets a known attack',
                   'continuation_preference':'same weighted regional cost; no separate key-sequence search or lexicographic priorities',
                   'route_work':'sum(ds/slow * (2*margin/(instantaneous_transverse_width+2*margin))^2)',
                   'score_formula':'max_start 100/2 * sum(event_weight for first executed departures in [start,start+120)); also report the independent 60-frame peak; no full-card averaging',
                   'score_window_frames':120,'reported_peak_windows_frames':[60,120],
                   'score_event_time':'encounter_first_depart; one confirmed encounter counted once; half-open integer-frame windows',
                   'verified_operation_windows':'retrospective actual-input simulation in recorded geometry; use actual cause visibility, retain the previous input before a delayed action, and replay the following 12 frames of actual inputs; never input actual future geometry to the controller',
                   'area_refresh_window_frames':120,'area_grid':.5,
                   'area_geometry':'connected free-component mask; holes and concave boundaries retained',
                   'entry_flow_memory_frames':120,'causal_area_contact_window_frames':12,
                   'intrusion_without_player_threat':'updates available geometry only; no move or event'})


def event_weight(event):
    gap=max(0.,float(event['actual_gap']))
    u=max(0.,float(event['U']))
    delay=max(0.,float(event.get('verified_delay_tolerance',event['delay_tolerance'])))+max(0.,float(event.get('verified_early_tolerance',event.get('early_tolerance',0))))
    reading=1+min(u/PARAMETERS['reading_span'],3)
    precision=(PARAMETERS['precision_span']/(gap+PARAMETERS['precision_span']))**2
    time=(PARAMETERS['timing_error_frames']/(delay+1+PARAMETERS['timing_error_frames']))**2
    work=float(event.get('verified_route_work_weighted',reading*float(event.get('route_work',0))))
    # 宽缝内的简单择位可以接近零，不再为每次换位固定加1。
    # 路程逐帧按可用通道宽度累加；弹速、密度通过实际通道与时机窗口作用。
    return work+reading*(precision+time)

def combine_encounters(events):
    """同一弹体一次经过不能随3帧规划分段被重复计数；回返后的独立经过保留。"""
    groups=[]
    recent={}
    for event in sorted(events,key=lambda e:int(e['actual_closure'])):
        identity=(int(event.get('cause_id',-1)),int(event.get('cause_part',-1)))
        contact=int(event['actual_closure'])
        group=recent.get(identity) if identity[0]>=0 else None
        if group is None or contact-group['last_contact']>PARAMETERS['reaction_frames']:
            group={'last_contact':contact,'members':[]}
            groups.append(group);recent[identity]=group
        group['members'].append(event);group['last_contact']=contact
    result=[]
    for group in groups:
        members=group['members']
        representative=max(members,key=event_weight).copy()
        representative['verified_route_work_weighted']=sum(
            (1+min(max(0.,float(e['U']))/PARAMETERS['reading_span'],3))*float(e.get('route_work',0)) for e in members)
        representative['encounter_actual_distance']=sum(float(e.get('actual_distance',0)) for e in members)
        representative['encounter_route_work']=sum(float(e.get('route_work',0)) for e in members)
        representative['encounter_members']=len(members)
        representative['encounter_first_depart']=min(int(e['depart']) for e in members)
        representative['encounter_last_arrive']=max(int(e['arrive']) for e in members)
        representative['encounter_last_contact']=group['last_contact']
        result.append(representative)
    return result


def confirmed_encounters(events):
    """区域缩小不计次；必须有实际执行及旧走法遇到真实攻击的证据。"""
    return combine_encounters([e for e in events if int(e['actual_closure'])>=0
                               and int(e['executed']) and int(e['cause_id'])>=0])


def encounter_departure(event):
    return int(event.get('encounter_first_depart',event['depart']))


def peak_operations(events,frames,window_frames):
    """逐帧滑动完整窗口。峰值按负担求最大，另列纯次数峰值，不混用两者。"""
    assert frames>0 and window_frames>0
    if frames<window_frames:return None
    profile=np.zeros(frames);counts=np.zeros(frames,dtype=np.int64)
    for event in events:
        tick=encounter_departure(event)
        assert 0<=tick<frames,'必要操作的实际起步帧不在采样范围内'
        weight=event_weight(event)
        assert math.isfinite(weight) and weight>=0,'必要操作负担无效'
        profile[tick]+=weight;counts[tick]+=1
    c=np.cumsum(np.r_[0.,profile]);n=np.cumsum(np.r_[0,counts])
    sums=c[window_frames:]-c[:-window_frames]
    totals=n[window_frames:]-n[:-window_frames]
    # 浮点累加误差不能将理论上同分的窗口改成更晚的窗口。
    maximum=float(sums.max(initial=0.))
    start=int(np.flatnonzero(np.isclose(sums,maximum,rtol=1e-12,atol=1e-12))[0])
    end=start+window_frames;indices=[i for i,e in enumerate(events) if start<=encounter_departure(e)<end]
    total=math.fsum(event_weight(events[i]) for i in indices)
    seconds=window_frames/60
    count_start=int(np.argmax(totals));count=int(totals[count_start])
    return {'window_frames':window_frames,'window_seconds':seconds,
            'start_frame':start,'end_frame_exclusive':end,
            'start_seconds':start/60,'end_seconds_exclusive':end/60,
            'score':100*total/seconds,'weight_sum':total,
            'necessary_operations':len(indices),'necessary_operations_per_second':len(indices)/seconds,
            'mean_event_weight':total/len(indices) if indices else None,
            'encounter_indices':indices,
            'maximum_count':count,'maximum_count_per_second':count/seconds,
            'maximum_count_start_frame':count_start,'maximum_count_end_frame_exclusive':count_start+window_frames}


def read_region_masks(path):
    with gzip.open(path,'rb') as stream:
        payload=stream.read()
    assert payload[:8]==b'RFGMASK1','区域掩码格式错误'
    offset=8;masks={}
    while offset<len(payload):
        assert offset+44<=len(payload),'区域掩码头被截断'
        tick,x0,y0,w,h,n=struct.unpack_from('<5dI',payload,offset);offset+=44
        assert w>=1 and h>=1 and offset+n*8<=len(payload),'区域掩码数据被截断'
        runs=np.frombuffer(payload,dtype='<u4',count=n*2,offset=offset).reshape(-1,2);offset+=n*8
        assert n==0 or np.all((runs[:,1]>0)&(runs[:,0]+runs[:,1]<=int(w*h)))
        assert int(tick) not in masks
        masks[int(tick)]=(x0,y0,int(w),int(h),runs)
    assert offset==len(payload)
    return masks


def expected_capture_spec(spec):
    # 旧专项计划附带历史统计；只将攻击身份字段与原生目录逐项核对。
    expected={k:spec[k] for k in ['key','level','index','name','work','chapter','role','id','spell'] if k in spec}
    if 'declared_duration' in spec:
        assert 'duration' not in spec or spec['duration']==spec['declared_duration'],'计划中的声明时长冲突'
        expected['declared_duration']=spec['declared_duration']
    elif 'duration' in spec:
        expected['declared_duration']=spec['duration']
    return expected


def read_card(base,spec,include_events=False):
    key=spec['key'];folder=base/str(spec['level'])/'bossrush/User'
    capture=json.loads((folder/f'{key}.capture.json').read_text())
    result=json.loads((folder/f'{key}.refuge.json').read_text())
    assert result.get('workload_schema')==1,f'{key}: 缺少逐帧换位负担记录，不能按新公式解释旧采样'
    with (folder/f'{key}.identity.tsv').open() as stream:
        identity_notices=list(csv.DictReader(stream,delimiter='\t'))
    harmless_identity_notices=sum(int(e['physical_contact'])>int(e['physical_reaction']) for e in identity_notices)
    with (folder/f'{key}.late.tsv').open() as stream:
        late_notices=list(csv.DictReader(stream,delimiter='\t'))
    assert len(late_notices)==result['late_notices'],f'{key}: 紧急反应计数与逐次记录不一致'
    assert all(int(e['object_id'])>=-1 for e in late_notices),f'{key}: 把虚拟区域边界当成了真实攻击'
    late_ticks={int(e['frame']) for e in late_notices}
    assert all(int(e['physical_contact'])>int(e['physical_reaction']) or int(e['frame']) in late_ticks
               for e in identity_notices),f'{key}: 区域身份更新掩盖了真实攻击的反应不足'
    urgent_notices, forecast_notices = classify_reaction_notices(late_notices)
    assert capture['complete'] and capture['geometry_complete'] and capture['lifecycle_complete'],key
    assert capture['spec']==expected_capture_spec(spec),f'{key}: 采样条目与运行清单不一致'
    assert capture['feedback'] and not capture['observation_only'],key
    assert capture.get('live_geometry_encoding')=='float64',f'{key}: 手写几何未保留Lua双精度'
    assert capture['sampled_frames']==result['frames'],f'{key}: 帧状态和策略帧数不同'
    with gzip.open(folder/f'{key}.frames.f32.gz','rb') as stream:
        states=np.frombuffer(stream.read(),dtype='<f4').reshape(-1,12)
    assert len(states)==result['frames'] and np.isfinite(states).all(),key
    assert np.all(np.diff(states[:,11])==1),f'{key}: 宿主帧有缺口'
    assert int(np.sum(states[:,1],dtype=np.float64))==capture['records'],f'{key}: 几何记录数不闭合'
    assert states[-1,2]==np.float32(capture['active']),f'{key}: 活跃判定记录数不闭合'
    assert sum(capture['shapes'].values())==capture['records'],f'{key}: 判定形状计数不闭合'
    with (folder/f'{key}.events.tsv').open() as stream:events=list(csv.DictReader(stream,delimiter='\t'))
    assert all('executed' in e and 'kind' in e for e in events),f'{key}: 缺少完整动作分类'
    route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
    commands=np.loadtxt(folder/f'{key}.commands.tsv',skiprows=1,ndmin=2)
    window_audit=None
    scene=folder/f'{key}.scene.f64.gz'
    if scene.exists() and result['collision_frames']==result['margin_violation_frames']==0:
        from actual_windows import audit
        window_audit=audit(scene,route,commands,events,base/'refuge_kernel.cpp',folder/f'{key}.actual_windows.json',spec['level'])
    for index,event in enumerate(events):
        event['area_diagnostics_collected']=int(event['area_before_cells'])>0
        verified=max(0,result['frames']-1-int(event['arrive'])-12)
        measured=window_audit['events'].get(str(index)) if window_audit else None
        event['verified_delay_tolerance']=measured['late'] if measured else min(float(event['delay_tolerance']),verified)
        event['verified_early_tolerance']=measured['early'] if measured else float(event.get('early_tolerance',0))
        event['delay_right_censored']=measured['right_censored'] if measured else float(event['delay_tolerance'])>=min(120,verified)
    contacted=[e for e in events if int(e['actual_closure'])>=0]
    selections=[e for e in contacted if int(e.get('stream_selection',0))]
    confirmed=[e for e in events if int(e['actual_closure'])>=0 and int(e['executed']) and int(e['cause_id'])>=0]
    identity_transitions=[e for e in events if int(e['actual_closure'])>=0 and int(e['executed']) and int(e['cause_id'])<0]
    for e in confirmed:
        before=int(e['area_before_cells']);lost=int(e['max_area_lost_cells'])
        assert 0<=lost<=before,f'{key}: 安全区面积记录不闭合'
        e['area_loss_fraction']=lost/before if before else None
    input_adjustments=len(confirmed)
    confirmed=confirmed_encounters(events)
    seconds=result['frames']/60
    # 区域面积只描述可走范围，不能充当难度乘数。主量是必要输入调整的频率。
    weights=[event_weight(e) for e in confirmed]
    effective_events=len(confirmed)
    raw=100*sum(weights)/seconds
    native=capture.get('native_collision_frames',0)
    assert native==result['collision_frames'],f'{key}: 原生和几何接触不一致'
    lines=(folder/f'{key}.hits.tsv').read_text().splitlines()
    assert capture.get('native_collision_ticks',[])==[int(line.split()[0]) for line in lines[1:] if line.strip()],f'{key}: 接触时刻不一致'
    assert result['position_margin']==PARAMETERS['position_margin'],f'{key}: 混用不同站位容错'
    death_frames=int(np.count_nonzero(states[:,9]));state_hit_frames=int(np.count_nonzero(states[:,10]))
    valid=result['collision_frames']==native==len(urgent_notices)==result['margin_violation_frames']==death_frames==state_hit_frames==result.get('illegal_motion_frames',0)==0
    assert len(commands)==len(route)==result['frames'],f'{key}: 指令或位置记录缺帧'
    assert np.array_equal(commands[:,0],route[:,0]),f'{key}: 指令时序不连续'
    assert np.allclose(commands[:,3:5],route[:,1:3],rtol=0,atol=1e-4),f'{key}: 指令起点不匹配实测位置'
    feedback_error=np.linalg.norm(commands[:-1,5:7]-route[1:,1:3],axis=1)
    assert np.max(feedback_error,initial=0)<1e-4,f'{key}: 实际走位没有执行规划指令'
    moving=np.linalg.norm(commands[:,5:7]-commands[:,3:5],axis=1)>.01
    classified=np.isin(commands[:,1],[1,2,3,4,5,6,7])
    event_move=np.isin(commands[:,1],[1,3,4,6,7])
    assert np.all(commands[event_move&moving,2]>=0),f'{key}: 移动事件丢失'
    with (folder/f'{key}.continuations.tsv').open() as stream:
        proofs=list(csv.DictReader(stream,delimiter='\t'))
    masks={}
    if any(int(p.get('component_mask',0)) for p in proofs):
        masks=read_region_masks(folder/f'{key}.region_masks.bin.gz')
    certified=np.zeros(len(commands),dtype=bool)
    proof_starts={int(p['tick']) for p in proofs}
    for proof in proofs:
        begin=int(proof['tick']);end=begin
        while end<len(commands) and end<begin+12 and commands[end,1] in [6,7] and (end==begin or end not in proof_starts):
            end+=1
        assert int(proof['validated_frames'])==int(proof['horizon']) and int(proof['horizon'])>=end-begin
        point=commands[begin:end,5:7]
        angle=float(proof.get('angle_radians',0));co,si=math.cos(angle),math.sin(angle)
        point=np.column_stack((co*point[:,0]+si*point[:,1],-si*point[:,0]+co*point[:,1]))
        assert np.all((point[:,0]>=float(proof['left'])-.01)&(point[:,0]<=float(proof['right'])+.01))
        assert np.all((point[:,1]>=float(proof['bottom'])-.01)&(point[:,1]<=float(proof['top'])+.01))
        if int(proof.get('component_mask',0)):
            x0,y0,w,h,runs=masks[begin]
            indices=np.floor((point[:,1]-y0)/.5+.5).astype(int)*w+np.floor((point[:,0]-x0)/.5+.5).astype(int)
            run=np.searchsorted(runs[:,0],indices,side='right')-1
            assert np.all(run>=0),f'{key}: 移动离开了原自由分量'
            assert np.all(indices<runs[run,0]+runs[run,1]),f'{key}: 移动越过分量孔洞'
        certified[begin:end]=True
    assert np.all(certified[np.isin(commands[:,1],[6,7])]),f'{key}: 最小移动规划缺证书'
    unclassified=int(np.count_nonzero(moving&~classified))
    score_eligible=valid and unclassified==0 and capture['active']>0
    peaks={str(window):peak_operations(confirmed,result['frames'],window)
           for window in PARAMETERS['reported_peak_windows_frames']}
    primary=peaks[str(PARAMETERS['score_window_frames'])]
    status=('no_active_geometry' if capture['active']==0 else
            'insufficient_score_window' if score_eligible and primary is None else
            'valid' if score_eligible else 'movement_classification_pending') if valid else 'policy_failed'
    row={**spec,'status':status,'seconds':seconds,
         'geometry_route_valid':valid,'score_eligible':score_eligible,
         'unclassified_horizontal_moving_frames':unclassified,
         'moving_frames':int(np.count_nonzero(moving)),
         'command_feedback_error_max':float(np.max(feedback_error,initial=0)),
         'host_frames':result['frames'],'geometry_records':capture['records'],
         'active_geometry_records':capture['active'],'capture_shapes':capture['shapes'],'lifecycle_end':capture['ended'],
         'source_ticks':capture['sourceTicks'],'seed':capture['seed']+spec['index']*7919,
         'moves':len(events),'executed_moves':sum(int(e['executed']) for e in events),
         'confirmed_switches':len(confirmed),
         'confirmed_input_adjustments':input_adjustments,
         'region_identity_transitions':len(identity_transitions),
         'unestablished_area_actions':sum(int(e.get('area_horizon',0))==1 for e in confirmed),
         'stream_selections':len(selections),'old_point_contacts':len(contacted),
         'old_point_diagnostic_load':100*sum(event_weight(e) for e in contacted)/seconds,
         'score_kind':'peak_2s_causal_relocation_execution_load',
         'score_window_frames':PARAMETERS['score_window_frames'],'operation_peaks':peaks,
         'effective_switch_hz':effective_events/seconds,
         'old_component_viability_losses':sum(int(e['region_closure_tick'])>=0 for e in confirmed)
             if any(e['area_diagnostics_collected'] for e in confirmed) else None,
         'area_loss_fraction_mean':float(np.mean([e['area_loss_fraction'] for e in confirmed if e['area_loss_fraction'] is not None]))
             if any(e['area_loss_fraction'] is not None for e in confirmed) else None,
         'area_diagnostic_events':sum(e['area_loss_fraction'] is not None for e in confirmed),
         'region_window_complete_actions':sum(int(e['region_window_complete']) for e in events),
         'timing_right_censored_events':sum(e['delay_right_censored'] for e in contacted),
         'point_closures':sum(int(e['point_closure'])>=0 for e in confirmed),
         'margin_violation_frames':result['margin_violation_frames'],'position_margin':result['position_margin'],
         'direction_error_degrees':result.get('direction_error_degrees',0),
         'route_planner':result.get('route_planner'),
         'region_raster_cell_margin':result.get('region_raster_cell_margin'),
         'minimum_certified_horizon':result.get('minimum_certified_horizon'),
         'region_searches':result.get('region_searches'),
         'region_space_weight':result.get('region_space_weight',3),
         'region_area_power':result.get('region_area_power',2),
         'region_area_penalty':result.get('region_area_penalty','max(400/max(A,1)-1,0)^2'),
         'output_observation':capture.get('output_observation'),
         'region_area_measure':result.get('region_area_measure','local_connected_flood_v1'),
         'unconfirmed_moves':len(events)-len(contacted),'switch_hz':len(confirmed)/seconds,
         'following_frames':result['following_frames'],'distance':result['distance'],
         'setup_goal':result.get('setup_goal'),'setup_frames':result.get('setup_frames'),
         'setup_complete':result.get('setup_complete'),'setup_abandoned':result.get('setup_abandoned'),
         'confirmed_distance':sum(e['encounter_actual_distance'] for e in confirmed),
         'route_work_sum':sum(e['encounter_route_work'] for e in confirmed),
         'geometry_hit_frames':result['collision_frames'],'native_hit_frames':native,
         'late_notices':len(urgent_notices),'raw_solver_notices':result['late_notices'],
         'forecast_search_failure_notices':len(forecast_notices),
         'forecast_search_failure_ticks':[int(e['frame']) for e in forecast_notices],
         'reaction_notice_audit':{'urgent':urgent_notices,'forecast_only':forecast_notices},
         'score':primary['score'] if score_eligible and primary is not None else None,
         'identity_boundary_notices':len(identity_notices),'identity_notices_without_physical_urgency':harmless_identity_notices,
         'player_death_frames':death_frames,'player_hit_state_frames':state_hit_frames,
         'observed_action_load':primary['score'] if score_eligible and primary is not None else None,
         'whole_card_mean_diagnostic_only':raw,
         'event_weight_mean':sum(weights)/effective_events if effective_events else None,
         'event_weight_mean_unweighted':float(np.mean([event_weight(e) for e in confirmed])) if confirmed else None,
         'refuge_width_median':float(np.median([float(e['actual_gap']) for e in confirmed])) if confirmed else None,
         'traversal_width_median':float(np.median([float(e['traversal_gap']) for e in confirmed])) if confirmed else None,
         'effective_width_median':float(np.median([min(float(e['actual_gap']),float(e['traversal_gap'])) for e in confirmed])) if confirmed else None,
         'warning_median':float(np.median([float(e['warning']) for e in confirmed])) if confirmed else None,
         'reading_median':float(np.median([float(e['U']) for e in confirmed])) if confirmed else None,
         'engine_displacements':int(np.sum(np.linalg.norm(np.diff(route[:,1:],axis=0),axis=1)>4.5001)),
         'capture_fingerprint':capture['fingerprint']}
    row['operation_windows_verified_from_actual_scene']=window_audit is not None
    if window_audit:row['operation_window_audit_sha256']=hashlib.sha256((folder/f'{key}.actual_windows.json').read_bytes()).hexdigest()
    if include_events:
        row['events']=events
        row['encounters']=confirmed
    return row


def report(data,path):
    rows=data['rows'];valid=[r for r in rows if r['score'] is not None];failed=[r for r in rows if r['score'] is None]
    def number(value,digits=2):return '—' if value is None else f'{value:.{digits}f}'
    def name(value):return value.replace('|','\\|')
    def status(row):
        return {'valid':'路线约束通过','policy_failed':'走法未通过',
                'movement_classification_pending':'移动归类未完成','no_active_geometry':'无有效判定记录',
                'insufficient_score_window':'不足完整2秒窗口'}.get(row['status'],row['status'])
    works={}
    for row in rows:works.setdefault(row['level'],[]).append(row)
    order=[level for level in [30,32,29,33] if level in works]+sorted(set(works)-{29,30,32,33})
    imported=sum(len(run['cards']) for run in data.get('adopted_runs',[]))
    text=['# 四作符卡与非符：完整运行报告' if set(works)=={29,30,32,33} else '# 符卡与非符：完整运行报告','',
          f"实际练习目录 {data['expected']} 条，已从 init 运行至自然结卡 {data['completed']} 条；缺失 {len(data['missing_keys'])} 条、重复 {len(data['duplicate_keys'])} 条。",
          f'路线约束通过 {len(valid)} 条，未取得可用分数 {len(failed)} 条。失败项仍完整运行并列入本报告，分数以“—”表示。',
          '范围含关底符卡、关底非符、道中 Boss 非符及实际目录中的 alternate 条目；排除杂兵道中和文花帖。','',
          '**这是当前算法的全目录诊断结果，难度参照尚未验收通过。分数表示本策略的操作负担，不作为已经校准的人类难度排名。**','',
          '## 覆盖与采样核对','',
          '| 作品 | 目录/完成 | 路线约束通过 | 未评分 | 宿主帧总数 | 几何记录总数 |',
          '| --- | ---: | ---: | ---: | ---: | ---: |']
    for level in order:
        group=works[level];good=sum(r['score_eligible'] for r in group)
        text.append(f"| {name(group[0]['work'])} | {len(group)}/{len(group)} | {good} | {len(group)-good} | {sum(r['host_frames'] for r in group):,} | {sum(r['geometry_records'] for r in group):,} |")
    text.extend(['',
        '每条核对自然结束、无未适配几何、连续宿主帧、记录总数、实际指令与下一帧坐标反馈、原生/几何接触的逐帧时刻，以及区域内移动的掩码证书。原生碰撞与几何记录不一致时停止采样，不补默认半径或缺失帧。',
        '运行均为无头模式，逐卡核对开始和结束时窗口不可见、未获焦点。判定以 float64 实时传入内核；保存完整逐帧状态、指令、自机轨迹、事件和关键帧快照。在线模式不落盘全时段的逐弹坐标，快照不能冒充完整弹体轨迹。',
        f'本轮新执行 {len(rows)-imported} 条；另有 {imported} 条来自刚完成的同版本完整样例。复用条目逐文件保留哈希，源码、内核、种子、起点和策略一致；不拼接半段路线。','',
        '## 计分与判定','',
        '安全区按真实攻击覆盖更新，可缩小、分裂或恢复。区域其他部分被占而原走法仍安全时，不产生一次避弹。拟合环形轮廓只辅助跟随，不把弹粒之间的真实空隙补成实心墙。面积损失不参与乘分。',
        '必要操作以继续原走法后来确实接触已见真实攻击为证据；原走法包括原地站立和已经选定的移动路线，必要停步也记录。同一弹体一次经过产生的重规划分段合并。环形身份变化与真实攻击分别核对。',
        '`T_L = max_t [100/L × Σ d_j]`，只对首次实际起步帧位于 `[t,t+60L)` 的必要操作求和。逐帧滑动完整窗口，分别计算L=1秒、2秒；以2秒峰值作主分数，同时保留1秒峰值。整卡平均不用于评分或排名；不足完整2秒不缩短分母外推。负担峰值窗口与纯次数峰值窗口分别记录，不能混用。',
        '单次负担保持为 `d_j=R[W+(2/(g+2))²+(3/(δ+4))²]`，`R=1+min(U/28,3)`。U 来自自机附近的速度角散布，g 是到达后15帧的落脚宽度，δ 是可提前及延迟的安全窗口总长。W 是实际路程按每帧横向通道精度累积的负担。只改汇总时间尺度，不重新拟合单次权重；同一弹体一次经过的重规划分段先合并，再按第一次实际起步计一次。',
        '规划区分15/60/120帧寿命；反应12帧、每3帧重验。候选对象是二维连通安全区，面积、修正空间、换位路径、路程、运动帧数、操作次数、起步时机容错、停留、输出与局部进入通量合成同一代价，不采用逐级优先比较。等待包含在区域方案内，进入所选区域后可以结束移动。自机八方向速度、斜向量化及边界采用各作品的实际移动参数；源减速效果逐帧传入。测试宿主为点判定，周围八个±1坐标偏移另作操作容错检查。',
        '确认存在原生命中、容错失效、反应不足、死亡/受击状态或未归类移动时，不给本条路线有效分数。普通宽安全区保留；连续跟随单列，不能把每一帧位置变化算作一次新避弹。',
        '完整方法见[候选安全区综合代价](WEIGHTED_REGIONS.zh-CN.md)。面积/可达性旧事件诊断默认未采集，相应统计为 null，不解释为面积没有变化。','',
        '## 本批条目按2秒峰值排序','',
        '| 条目 | 1秒峰值分 | 2秒峰值分（主分） | 2秒峰值窗口（秒） | 窗口必要操作 | 窗口次/秒 | 路线检查 |',
        '| --- | ---: | ---: | --- | ---: | ---: | --- |'])
    selected={r['key']:r for r in rows}
    for r in sorted(rows,key=lambda r:(r['score'] is not None,r['score'] or 0),reverse=True):
        p1,p2=r['operation_peaks']['60'],r['operation_peaks']['120']
        span=f"{p2['start_seconds']:.3f}–{p2['end_seconds_exclusive']:.3f}" if p2 else '—'
        text.append(f"| {name(r['name'])} | {number(p1['score'] if p1 and r['score_eligible'] else None)} | {number(r['score'])} | {span} | {p2['necessary_operations'] if p2 else '—'} | {number(p2['necessary_operations_per_second'] if p2 else None,3)} | {status(r)} |")
    if all(k in selected for k in [3000005,3300003]):
        red,nitori=selected[3000005],selected[3300003]
        if red['score'] is not None and nitori['score'] is not None and red['score']<nitori['score']:
            text.extend(['',f"本轮红色幻想乡为 {red['score']:.2f}，荷取一非为 {nitori['score']:.2f}，仍与给定的体感参照不符。该偏差保留在结果中，没有通过调系数改写排序。路线约束通过不表示难度模型通过。"])
    text.extend(['',
        '峰值数据保留逐次事件索引及实际起步帧。使用 `plot_refuge_peaks.py --data 本报告JSON --out 输出图路径` 绘制同一版本的滑动评分与峰值区间自机x/y，不能将历史整卡平均轨迹图当成本次峰值图。','',
        '## 未取得有效分数的条目',''])
    if not failed:text.append('本轮全部路线均满足已声明的物理、反应和归类约束。')
    else:
        text.extend(['| 键 | 条目 | 原生/几何接触帧 | 容错失效帧 | 反应不足次数 | 状态 |',
                     '| --- | --- | ---: | ---: | ---: | --- |'])
        for r in failed:
            text.append(f"| {r['key']} | {name(r['name'])} | {r['native_hit_frames']}/{r['geometry_hit_frames']} | {r['margin_violation_frames']} | {r['late_notices']} | {status(r)} |")
    for level in order:
        group=works[level]
        text.extend(['',f"## {group[0]['work']}",'',
            '| 键 | 条目 | 完整秒数 | 必要操作/执行事件（全程诊断） | 全程次/秒（不评分） | 跟随帧 | 有效缝宽 | 2秒峰值分 | 命中/容错/反应 | 状态 |',
            '| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |'])
        for r in group:
            text.append(f"| {r['key']} | {name(r['name'])} | {r['seconds']:.2f} | {r['confirmed_switches']}/{r['executed_moves']} | {r['switch_hz']:.3f} | {r['following_frames']} | {number(r['effective_width_median'])} | {number(r['score'])} | {r['native_hit_frames']}/{r['margin_violation_frames']}/{r['late_notices']} | {status(r)} |")
    text.extend(['','## 数据与复现','',
        f"逐卡数据：[{Path(data['data_path']).name}]({data['data_path']})。其中包括全部 383 条清单、缺失/重复检查、策略失败、原始计数、版本指纹与执行批次。" if len(rows)==383 else
        f"逐卡数据：[{Path(data['data_path']).name}]({data['data_path']})。",'',
        f"种子基数 `{data['seed_base']}`，每卡实际种子为基数加 `index×7919`；本轮每卡一个种子。",'',
        f"采样/内核指纹：`{data['fingerprint']}`。",'',
        '可复现命令和技术验收入口见[工具说明](tools/threat_v2/README.zh-CN.md)。全量执行与难度参照验收分别记录；后者未通过不能标成已通过。',''])
    path.write_text('\n'.join(text))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',type=Path,required=True)
    parser.add_argument('--out',type=Path,default=HERE/'refuge_four_20261208.json')
    parser.add_argument('--report',type=Path,default=HERE.parents[1]/'安全区换位全目录报告.md')
    args=parser.parse_args()
    plan=json.loads((args.run_dir/'plan.json').read_text())
    expected_keys=[r['key'] for r in plan['cards']]
    assert len(set(expected_keys))==len(expected_keys),'运行清单中条目重复'
    references={3300003,3000005,3300013,3000021,3300024,3300015,2900043,3300001,2900048,2900080,3200062}
    rows=[read_card(args.run_dir,r,r['key'] in references) for r in plan['cards']]
    assert all(r['capture_fingerprint']==plan['fingerprint'] for r in rows),'同一报告混入不同源码采样'
    missing=sorted(set(expected_keys)-{r['key'] for r in rows});assert not missing,missing
    for spec in plan['cards']:
        capture=json.loads((args.run_dir/str(spec['level'])/'bossrush/User'/f"{spec['key']}.capture.json").read_text())
        result=json.loads((args.run_dir/str(spec['level'])/'bossrush/User'/f"{spec['key']}.refuge.json").read_text())
        assert result.get('setup_goal',[0,-176])==plan.get('start_areas',{}).get(str(spec['key']),plan.get('start_area',[0,-176])),'初始整位参数与实际运行不一致'
        for field in ['window_state','final_window_state']:
            state=capture[field];assert state['visible'] is False and state['focused'] is False and state['activation_policy']==2
    by_key={key:b['id'] for b in plan.get('batches',[]) for key in b['keys']}
    for row in rows:row['execution_batch']=by_key.get(row['key'])
    for imported in plan.get('adopted_runs',[]):
        keys={c['key'] for c in imported['cards']}
        for row in rows:
            if row['key'] in keys:row['execution_batch']='complete-native-validation';row['source_run']=imported['source_run']
    assert plan['position_margin']==PARAMETERS['position_margin']
    data={'method':'peak_2s_causal_relocation_execution_load','parameters':PARAMETERS,'score_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'expected':len(plan['cards']),
          'expected_keys':expected_keys,'completed_keys':[r['key'] for r in rows],'missing_keys':missing,'duplicate_keys':[],
          'seed_base':plan['seed_base'],'diagnostic':plan.get('diagnostic',False),'validation':plan.get('validation'),
          'start_area':plan.get('start_area'),'start_areas':plan.get('start_areas',{}),
          'coverage_verified':True,'native_geometry_agreement_verified':True,'headless_verified':True,
          'all_routes_valid':all(r['score_eligible'] for r in rows),'difficulty_acceptance_passed':False,
          'data_path':str(args.out.resolve()),
          'completed':len(rows),'run_dir':str(args.run_dir.resolve()),'fingerprint':plan['fingerprint'],
          'batch_size':plan.get('batch_size',0),'runner_sha256':plan.get('runner_sha256'),
          'execution_attempts':plan.get('execution_attempts',[]),'resumed_current_run':plan.get('resumed_current_run',False),
          'adopted_runs':plan.get('adopted_runs',[]),
          'raw_capture_reused':plan.get('raw_capture_reused',False),
          'execution_batches':plan.get('batches',[]),
          'rows':rows}
    args.out.write_text(json.dumps(data,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    report(data,args.report)
    print('完整汇总',len(rows),'策略未解',sum(r['status']!='valid' for r in rows))


if __name__=='__main__':main()
