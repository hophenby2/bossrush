#!/usr/bin/env python3
"""汇总单模拟器正常速度逐显示帧数据；不相加不同分位数，也不把提交墙钟称为GPU耗时。"""
import argparse
from collections import defaultdict
import csv
import json
import math
from pathlib import Path


def describe(values):
    values=sorted(x for x in values if isinstance(x,(int,float)) and math.isfinite(x))
    if not values:return {'count':0}
    n=len(values)
    return {'count':n,'mean':sum(values)/n,'p50':values[math.ceil(n*.5)-1],
        'p95':values[math.ceil(n*.95)-1],'p99':values[math.ceil(n*.99)-1],'max':values[-1]}


def summarize(rows):
    result={'frames':len(rows)}
    for key in ['interval_ms','logic_ms','render_ms','logic_cpu_ms','render_cpu_ms','submit_ms','probe_and_input_overhead_ms',
        'post_render_cpu_ms','post_render_wall_ms','draws','vertices']:
        result[key]=describe(r.get(key) for r in rows)
    result['logic_and_render_cpu_ms']=describe(
        r['logic_cpu_ms']+r['render_cpu_ms'] for r in rows if 'logic_cpu_ms' in r and 'render_cpu_ms' in r)
    result['frames_over_25ms']=sum((r.get('interval_ms') or 0)>25 for r in rows)
    result['frames_over_50ms']=sum((r.get('interval_ms') or 0)>50 for r in rows)
    result['over_25ms_fraction']=result['frames_over_25ms']/max(1,len(rows))
    length=longest=0
    for row in rows:
        length=length+1 if (row.get('interval_ms') or 0)>25 else 0
        longest=max(longest,length)
    result['longest_consecutive_over_25ms']=longest
    phases=defaultdict(list)
    for row in rows:
        for group in ['logic_phases','render_phases']:
            for key,value in row.get(group,{}).items():phases[key].append(value)
    result['phases']={key:describe(values) for key,values in phases.items()}
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directories',type=Path,nargs='+')
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    cards=[];runs=[];worst=[]
    for folder in args.directories:
        report=json.loads((folder/'results.json').read_text())
        manifest=json.loads((folder/'manifest.json').read_text())
        catalog={row['id']:row for row in manifest}
        cases={row['position']:row for row in report['results']}
        grouped=defaultdict(list);route=[];total=0;prelude=[]
        for file in sorted(folder.glob('timeline-*.jsonl')):
            for line in file.open():
                if not line.strip():continue
                row=json.loads(line);total+=1
                if row.get('mode')!='normal':continue
                case=cases.get(row['position'])
                if not case:continue
                run_index=row.get('run_index') or 0
                if case['card']['id']==0 and not run_index:
                    prelude.append(row)
                    continue
                identity=row.get('run_card') or case['card']['id']
                if not identity:continue
                grouped[(row['position'],run_index,identity)].append(row)
                if not route or route[-1]['card']!=identity or route[-1]['index']!=run_index:
                    route.append({'card':identity,'index':run_index,'age':row['age'],'completed':row.get('completed'),'power':row.get('power')})
        runs.append({'directory':str(folder),'speed':report['speed'],'fast_nil':report.get('fast_nil'),
            'probe_sha256':report['probe_sha256'],'base_apk_sha256':report['apk_sha256'],
            'game_patch_sha256':report.get('game_patch_sha256'),'timeline_rows':total,
            'complete':report['complete'],'route':route,'prelude':summarize(prelude),
            'results':[{k:v for k,v in case.items() if k in ['card','status','logic_frames','upgrades','bombs','final_counts',
                'initial_resources','final_resources','resource_history','route_seed','route_filters','challenge_plan']}
                for case in report['results']]})
        for (position,run_index,identity),rows in grouped.items():
            case=cases[position];card=catalog.get(identity,case['card'])
            # 过场、预加载、死亡后等待单列；战斗不混入加载页的显示间隔。
            combat=[r for r in rows if r.get('combat') and not r.get('preparing') and (r.get('boss_hp') or 0)>0]
            bombs=[r for r in combat if isinstance(r.get('bomb_age'),(int,float)) and 0<=r['bomb_age']<360]
            no_bombs=[r for r in combat if not (isinstance(r.get('bomb_age'),(int,float)) and 0<=r['bomb_age']<360)]
            entry=[r for r in rows if not r.get('combat') or r.get('preparing')]
            record={'directory':str(folder),'position':position,'route_index':run_index or None,'card':identity,'source':card.get('source'),
                'title':card.get('title'),'status':case['status'],'speed':report['speed'],
                'combat':summarize(combat),'bomb_6s':summarize(bombs),'no_bomb':summarize(no_bombs),
                'entry':summarize(entry),'power_min':min((r['power'] for r in rows if r.get('power') is not None),default=None),
                'power_max':max((r['power'] for r in rows if r.get('power') is not None),default=None)}
            cards.append(record)
            for row in sorted(combat,key=lambda r:r.get('interval_ms') or 0,reverse=True)[:5]:
                worst.append(dict(row,title=card.get('title'),source=card.get('source'),directory=str(folder)))
    summary={'method':{'normal_only':True,'bomb_window_logic_calls':360,'worst_frames_limit_per_card':5,
        'combat_filter':'combat=true, preparing!=true, boss_hp>0',
        'cpu':'同一显示帧的逻辑线程CPU+绘制线程CPU；不含原生提交CPU',
        'submit':'引擎提交墙钟，包含驱动等待；没有GPU时间戳',
        'post_render':'RenderFunc结束至下次FrameFunc开始的同线程CPU/墙钟，含原生绘制提交及下一帧输入/音频工作；不是GPU时间戳',
        'interval':'两次RenderFunc末尾间隔，受显示时钟/上帧提交影响；不与阶段分位数相加'},
        'runs':runs,'cards':cards,'worst_frames':sorted(worst,key=lambda r:r.get('interval_ms') or 0,reverse=True)[:100]}
    (args.output/'timeline-summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n')
    flat=[]
    for card in cards:
        row={k:v for k,v in card.items() if not isinstance(v,dict)}
        for scope in ['combat','no_bomb','bomb_6s','entry']:
            data=card[scope];row[scope+'_frames']=data['frames']
            for key in ['interval_ms','logic_ms','render_ms','logic_cpu_ms','render_cpu_ms','submit_ms','logic_and_render_cpu_ms','probe_and_input_overhead_ms',
                'post_render_cpu_ms','post_render_wall_ms','draws','vertices']:
                for stat in ['mean','p50','p95','p99','max']:row[scope+'_'+key+'_'+stat]=data[key].get(stat)
            row[scope+'_over_25ms_fraction']=data['over_25ms_fraction']
        flat.append(row)
    if flat:
        with (args.output/'timeline-cards.csv').open('w',encoding='utf-8-sig',newline='') as file:
            writer=csv.DictWriter(file,fieldnames=list(flat[0]));writer.writeheader();writer.writerows(flat)
    print(json.dumps({'runs':len(runs),'cards':len(cards),'frames':sum(c['combat']['frames'] for c in cards)},ensure_ascii=False))


if __name__=='__main__':main()
