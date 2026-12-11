#!/usr/bin/env python3
"""复用原来的实际走位交互图，只替换为原版闭环执行数据。"""
import argparse
import base64
import csv
import gzip
import hashlib
import json
from pathlib import Path
import sys

import numpy as np
from align_refuge import ROOT
sys.path.insert(0,str(ROOT/'tools/th10_replay'))
sys.path.insert(0,str(ROOT/'tools/threat_v2'))
from build_safety_view import assets,tracks
from build_refuge_view import compact_tracks
from safety_horizons import load_scene
from region_view import load_regions
from score_refuge import confirmed_encounters, encounter_departure, peak_operations
from actual_windows import audit


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('run',type=Path)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--frame',type=int,help='初始显示帧，不影响运行记录')
    a=p.parse_args();folder=a.run
    result=json.loads((folder/'live-result.json').read_text());spec=result['case']
    policy=json.loads((folder/'solver.refuge.json').read_text())
    assert result['kind']=='original_th10_live_solver_inputs'
    assert result['native_input_mismatches']==0 and result['maximum_input_feedback_error']<1e-4
    first=spec['first'];last=first+result['frames']-1;stage=spec['stage']
    frames,_=load_scene(folder/'native',game=10,ranges=[(stage,first,last)])
    with (folder/'input-feedback.tsv').open() as f:
        route=[[round(float(r[k]),4) for k in ['x','y']] for r in csv.DictReader(f,delimiter='\t')]
    sprites=set()
    for key,(header,rows) in frames.items():
        rows=rows[rows[:,12]<=2];frames[key]=(header,rows)
        sprites.update(int(v) for v in rows[rows[:,12]==0,10])
    tr,fit_error,_=tracks(frames,stage,first,last)
    # 转换为原有压缩器的字段顺序；只做显示，不将拟合轨迹送回求解器。
    converted=[];lasers=[]
    for identity,role,color,active,segments in tr:
        segments=[[*s[:3 if len(s)==24 else 2],*[v/50 for v in s[3 if len(s)==24 else 2:]]] for s in segments]
        for s in segments:
            h=3 if len(s)==24 else 2
            for i in range(h,len(s),7):s[i+5]/=10;s[i+6]/=10
        if role==1:lasers.append([active,segments]);continue
        converted.append([identity,0,2,color,active,role,0,segments])
    bodies,_,compact_error=compact_tracks(converted)
    with (folder/'solver.events.tsv').open() as f:
        executed=list(csv.DictReader(f,delimiter='\t'))
    scene_path=folder/'native/native-scene.f64.gz'
    if not scene_path.exists():scene_path=scene_path.with_suffix('')
    audited=audit(scene_path,np.loadtxt(folder/'solver.route.tsv',skiprows=1,ndmin=2),
                  np.loadtxt(folder/'solver.commands.tsv',skiprows=1,ndmin=2),executed,
                  folder/'refuge_kernel.cpp',folder/'actual_windows.json',33,first=first,native=True)
    for index,event in enumerate(executed):
        verified=max(0,len(route)-1-int(event['arrive'])-12)
        measured=audited['events'].get(str(index))
        event['verified_delay_tolerance']=measured['late'] if measured else min(float(event['delay_tolerance']),verified)
        event['verified_early_tolerance']=measured['early'] if measured else float(event.get('early_tolerance',0))
    encounters=confirmed_encounters(executed)
    events=[{'t':encounter_departure(e)} for e in encounters]
    peak=peak_operations(encounters,len(route),120) or {'start_frame':0}
    names={'musou':(3300015,'「无双风神」'),'shintoku':(3300001,'「风神之神德」'),'nitori':(3300003,'荷取关底一非'),
           'typhoon210':(3300013,'风神「二百十日」')}
    key,title=names[spec['key']]
    initial=result.get('initial_position')
    if initial:title+=' · 版边起步'
    textures={code:[v[0],v[1],v[3],v[2]] for code,v in assets(sorted(sprites)).items()}
    card=dict(key=key,name=title,route=route,events=events,peak=peak,bodies=bodies,sprites=textures,
              lasers=lasers,first=first,default_frame=peak['start_frame'] if a.frame is None else max(0,min(a.frame,len(route)-1)),
              kernel_sha256=result['kernel_sha256'],initial_position=initial,source_label='原版闭环 · 原版计数器',display_error=fit_error+compact_error+.02)
    card['safety_regions']=load_regions(folder/'safety-regions.bin.gz')
    card['direction_error_degrees']=policy.get('direction_error_degrees',0)
    card['region_space_weight']=policy.get('region_space_weight',3)
    card['region_area_power']=policy.get('region_area_power',2)
    card['region_area_penalty']=policy.get('region_area_penalty','max(400/max(A,1)-1,0)^2')
    card['output_observation']={'kind':'actual_projectiles','role':4}
    card['region_area_measure']=policy.get('region_area_measure','local_connected_flood_v1')
    with scene_path.open('rb') as f:card['recording_sha256']=hashlib.file_digest(f,'sha256').hexdigest()
    payload=base64.b64encode(gzip.compress(json.dumps({'cards':{str(key):card}},separators=(',',':'),ensure_ascii=False).encode(),mtime=0)).decode()
    source=Path(__file__).with_name('actual_route_view.template.html').read_text()
    revision=f'{result["kernel_sha256"][:8]}-{first}'
    if initial:revision+='-initial'
    source=source.replace('__PACKED_DATA__',payload).replace('__KEY__',str(key)).replace('__TITLE__',title).replace('__ROOT__',f'native-actual-route-{spec["key"]}-{revision}')
    a.out.parent.mkdir(parents=True,exist_ok=True);a.out.write_text(source)
    print(spec['key'],'frames',len(route),'tracks',len(tr),'display_error',card['display_error'],'bytes',len(source.encode()))


if __name__=='__main__':main()
