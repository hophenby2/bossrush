#!/usr/bin/env python3
"""复用实际走位交互图，导出七张完整移植闭环记录；贴图取正式原作ANM。"""
import argparse
import base64
import gzip
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'native_replay'))
from region_view import load_regions

import numpy as np
from PIL import Image

from build_refuge_view import scene,compact_tracks
from score_refuge import encounter_departure

ROOT=Path(__file__).resolve().parents[2]
TEMPLATE=ROOT/'tools/native_replay/actual_route_view.template.html'
SLUGS={2900043:'honest-man',2900048:'mokou-eight',3000005:'scarlet',3300001:'shintoku',
       3300003:'nitori',3300013:'typhoon210',3300015:'musou'}


def sprite(game,kind,color,laser=False):
    """与visual_match.lua的body_vm相同的主脚本/色号选择；不使用代理弹图。"""
    archive='etama4' if game==6 and kind==9 else 'etama3' if game==6 else 'etama' if game==8 else 'bullet'
    bases10=[0,64,80,96,112,128,144,160,176,192,208,224,275,283,291,299,307,347,373,315,323,331,339,240,48,374,243]
    bases8=[0,1,2,3,4,5,6,7,8,9,25,106,107,108,109,110,111,112,113,114,115]
    script=(10 if game==8 else 9)+kind if laser else (0 if kind==9 else kind) if game==6 else bases8[kind] if game==8 else bases10[kind]+color
    lua=f'''local a=dofile('mod/GAME/original/{game}/{archive}.lua');local armed={str(game!=10).lower()};for _,op in ipairs(a.scripts[{script}])do if op[2]==64 then armed=op[3]==2 end;if op[2]=={1 if game==6 else 3} and armed then local n=op[3]+{color if game!=10 and not(game==6 and kind==7) else 0};print(unpack(a.sprites[n]));break end end;local p=dofile('THlib/bullet/original_profiles.lua')[{game}][{kind}];print(p.w,p.h,p.follow and 1 or 0)'''
    lines=subprocess.check_output(['luajit','-e',lua],cwd=ROOT,text=True).splitlines()
    assert len(lines)==2,(game,kind,color,lines)
    tex,x,y,w,h=map(int,lines[0].split());dw,dh,follow=map(int,lines[1].split())
    path=ROOT/f'Resources/Original/{game}/{archive}_{tex}.png'
    image=Image.open(path).crop((x,y,x+w,y+h));out=io.BytesIO();image.save(out,format='PNG')
    return [dw,dh,'data:image/png;base64,'+base64.b64encode(out.getvalue()).decode(),follow]


def assets(key,tracks):
    # 这些映射只决定显示，不进入规划：取自对应枪的type/color操作数。
    by_color={2900043:{7:(8,2),3:(8,17)},2900048:{5:(8,11)},
      3300001:{c:(10,6) for c in [3,5,7,10,11,9]},3300003:{7:(10,8),4:(10,12)},
      3300013:{11:(10,3),7:(10,3)},3300015:{11:(10,11)}}
    needed={str(t[3]) for t in tracks if t[5]==0};result={}
    if key==3000005:
        for col in needed:
            for name,kind in [('small',1),('large',9)]:result[name+':'+col]=sprite(6,kind,int(col)-1)
    else:
        assert key in by_color,key
        assert needed<=set(map(str,by_color[key])),(key,'未覆盖的原弹色号',needed-set(map(str,by_color[key])))
        for col in needed:
            game,kind=by_color[key][int(col)];result[col]=sprite(game,kind,int(col)-1)
    for col in {t[3] for t in tracks if t[2]==3}:
        if key==2900043:result[f'laser:{col}']=sprite(8,0,col-1,laser=True)
        elif key==3300015:
            image=Image.open(ROOT/'THlib/laser/laser1.png').crop((64,(col-1)*16,192,col*16)).transpose(Image.Transpose.ROTATE_90)
            out=io.BytesIO();image.save(out,format='PNG');result[f'laser:{col}']=[16,128,'data:image/png;base64,'+base64.b64encode(out.getvalue()).decode(),False]
        else:raise AssertionError((key,'尚未接入的原激光贴图',col))
    return result


def fragment(card,root):
    payload=base64.b64encode(gzip.compress(json.dumps({'cards':{str(card['key']):card}},separators=(',',':'),ensure_ascii=False,allow_nan=False).encode(),mtime=0)).decode()
    return TEMPLATE.read_text().replace('__PACKED_DATA__',payload).replace('__KEY__',str(card['key'])).replace('__TITLE__',card['name']).replace('__ROOT__',root)


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run-dir',type=Path,required=True)
    p.add_argument('--out-dir',type=Path,required=True)
    p.add_argument('--frame',type=int,help='初始显示帧，不改变运行与轨迹')
    a=p.parse_args();a.out_dir.mkdir(parents=True,exist_ok=True)
    summary=json.loads((a.run_dir/'view-summary.json').read_text());plan=json.loads((Path(summary['base_run'])/'plan.json').read_text())
    assert summary['base_fingerprint']==plan['fingerprint']
    result=[]
    for row in summary['rows']:
        key=row['key'];assert key in SLUGS and row['geometry_route_valid'],(key,'路线未通过')
        assert (row.get('recording_same_run') and row.get('recording_observations_equal_to_route')) or (row.get('recording_route_equal_to_base') and row.get('recording_commands_equal_to_base'))
        tracks,error,stats,count=scene(Path(row['scene_path']));tracks=[t for t in tracks if t[5]<=2]
        bodies,lasers,extra=compact_tracks(tracks)
        folder=Path(row['view_batch'])/str(row['level'])/'bossrush/User'
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        peaks=row['operation_peaks'];peak=peaks['120'];events=[{'t':encounter_departure(e)} for e in row['encounters']]
        card=dict(key=key,name=row['name'],route=np.round(route[:,1:3],5).tolist(),events=events,
          peak=peak,bodies=bodies,lasers=[],lasers_mac=lasers,sprites=assets(key,tracks),first=0,
          default_frame=peak['start_frame'] if a.frame is None else max(0,min(a.frame,len(route)-1)),source_label='移植宿主闭环 · 宿主帧',
          kernel_sha256=summary['base_kernel_sha256'],display_error=error+extra+1/32)
        card['safety_regions']=load_regions(a.run_dir/f'{key}.regions.bin.gz')
        card['direction_error_degrees']=row.get('direction_error_degrees',0)
        card['region_space_weight']=row.get('region_space_weight',3)
        card['region_area_power']=row.get('region_area_power',2)
        card['region_area_penalty']=row.get('region_area_penalty','max(400/max(A,1)-1,0)^2')
        card['output_observation']=row.get('output_observation')
        card['region_area_measure']=row.get('region_area_measure','local_connected_flood_v1')
        with Path(row['scene_path']).open('rb') as f:card['recording_sha256']=hashlib.file_digest(f,'sha256').hexdigest()
        start_area=plan.get('start_areas',{}).get(str(key),plan.get('start_area'))
        card['setup_goal']=start_area
        if start_area is not None and start_area!=plan.get('start_area'):
            card['source_label']+=' · 开局整位目标('+','.join(format(v,'g') for v in start_area)+')'
        slug=SLUGS[key];html=fragment(card,f'mac-route-{slug}-{summary["base_kernel_sha256"][:8]}')
        target=a.out_dir/f'{slug}-mac.html';target.write_text(html)
        data_path=a.out_dir/f'{slug}-mac.json.gz';data_path.write_bytes(gzip.compress(json.dumps(card,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode(),mtime=0))
        entry={k:row[k] for k in ['key','name','level','host_frames','seconds','native_hit_frames','geometry_hit_frames','late_notices','margin_violation_frames','command_feedback_error_max','lifecycle_end','score_eligible','score','confirmed_switches','operation_peaks']}
        entry.update({k:row[k] for k in ['raw_solver_notices','forecast_search_failure_notices','forecast_search_failure_ticks','reaction_notice_audit'] if k in row})
        entry.update(slug=slug,variant='mac',backend='移植宿主闭环',file=target.name,bytes=target.stat().st_size,
          sha256=hashlib.sha256(target.read_bytes()).hexdigest(),display_error=card['display_error'],
          source_fingerprint=summary['base_fingerprint'],seed_base=plan['seed_base'],
          setup_goal=start_area,initial_position=route[0,1:3].tolist(),
          recording_sha256=card['recording_sha256'],
          x_range=[float(route[:,1].min()),float(route[:,1].max())],y_range=[float(route[:,2].min()),float(route[:,2].max())])
        result.append(entry);print(slug,'frames',len(route),'tracks',len(tracks),'bytes',len(html.encode()),flush=True)
    (a.out_dir/'mac-manifest.json').write_text(json.dumps(dict(kernel_sha256=summary['base_kernel_sha256'],rows=result),ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':main()
