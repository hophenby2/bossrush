#!/usr/bin/env python3
"""以已完成的 V2 全量读数研究原作结构与解法，不改变评分或攻击。"""
from collections import Counter
from pathlib import Path
import argparse
import csv
import json
import numpy as np

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
POLICIES=('fixed_centre','centre_micro','sparse_route')
CASES=(3300001,3300063,2900080,3000003,3000005,3300002,3300013,3300015,2900048)


def figures(report, run_dir):
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    from matplotlib.font_manager import fontManager,FontProperties
    font=Path('/System/Library/Fonts/Supplemental/Arial Unicode.ttf')
    fontManager.addfont(str(font));plt.rcParams['font.family']=FontProperties(fname=str(font)).get_name()
    plt.rcParams['axes.unicode_minus']=False
    lookup={r['key']:r for r in report['rows']};cards=[lookup[k] for k in CASES]
    labels=('固定中央','中央微避 ±24','板底全宽择位')
    colors=('#9299a2','#27679a','#d47b16')
    fig,ax=plt.subplots(figsize=(13,7),layout='constrained')
    y=np.arange(len(cards))
    for j,(policy,label,color) in enumerate(zip(POLICIES,labels,colors)):
        ax.scatter([r['policies'][policy]['score'] for r in cards],y+(j-1)*.18,
                   s=34,color=color,label=label,marker=('o','s','D')[j],zorder=3)
    ax.set_yticks(y,[r['name'] for r in cards],fontsize=10)
    ax.invert_yaxis();ax.set_xscale('log');ax.set_xlim(5,1500)
    ax.set_xticks([10,30,100,300,1000],[10,30,100,300,1000]);ax.grid(axis='x',alpha=.2)
    for v in y[::2]:ax.axhspan(v-.5,v+.5,color='#f3f4f5',zorder=0)
    ax.set_xlabel('旧 V2 威胁分 T（对数轴；不是质量分，也不是死亡率）')
    ax.set_title('原作案例：同一固定中央弹场中的三种策略',fontsize=16,pad=18)
    ax.legend(loc='upper right',fontsize=10)
    fig.savefig(HERE/'reference_scores_20261207.png',dpi=155);plt.close(fig)
    selected=CASES[:5]+(3300015,)
    fig,axes=plt.subplots(3,2,figsize=(14,14),layout='constrained')
    maximum=max(np.log1p(np.load(run_dir/'scores'/f'{i}.npz')['flow']).max() for i in selected)
    for ax,i in zip(axes.flat,selected):
        row=lookup[i];data=np.load(run_dir/'scores'/f'{row["key"]}.npz')
        dt=int(data['dt']);total=len(data['flow'])*dt/60
        image=ax.imshow(np.log1p(data['flow']),origin='upper',aspect='auto',
                        extent=[-184,184,total,0],vmin=0,vmax=maximum,cmap='Greys',interpolation='nearest')
        t=(np.arange(len(data['flow']))+1)*dt/60
        ax.axvline(0,color='#7590a2',ls='--',lw=.7)
        ax.plot(data['sparse_route_route'],t,color=colors[2],lw=1.3)
        ax.set_xticks([-184,-120,-60,0,60,120,184]);ax.set_xlabel('游戏横坐标 x（整张图固定 y = −176）')
        ax.set_ylabel('自卡 init 起的时间 / 秒')
        p=row['policies']['sparse_route']
        ax.set_title(f"{row['name']}\n择位 T={p['score']:.2f} · 缝宽 P10={p['gap_p10']:.1f} · 表面余量 P10={p['clearance_p10']:.2f}",fontsize=11)
        begin=row['active_from']/60
        if begin>0:ax.axhspan(0,begin,color='#e6edf2',alpha=.65)
    fig.suptitle('原作板底压力场：深色表示 F 较高，橙线表示 V2 的择位路线\n浅蓝横带为统计窗开始前；灰度是 log(1+F)，所有面板共用刻度',fontsize=15)
    fig.colorbar(image,ax=list(axes.flat),label='log(1 + F)',shrink=.7)
    fig.savefig(HERE/'reference_pressure_20261207.png',dpi=155);plt.close(fig)


def report_text(report):
    rows=[r for r in report['rows'] if r['level']!=100]
    works=[]
    for level in sorted({r['level'] for r in rows}):
        group=[r for r in rows if r['level']==level];counts=Counter(r['status'] for r in group)
        works.append(f"| {group[0]['work']} | {len(group)} | {counts['ok']} | {counts['partial_geometry']+counts['sampled_curve']} | {counts['unknown_collision']} | {counts['no_active_geometry']} |")
    exceptions=[]
    labels={'unknown_collision':'判定尺寸缺失，不评分','no_active_geometry':'本窗口无可评分弹体记录，不计零分',
            'partial_geometry':'未覆盖几何，保留部分读数','sampled_curve':'曲线光节点近似，读数不可直接与普通弹比较'}
    for r in rows:
        if r['status']!='ok':exceptions.append(f"| {r['key']} | {r['work']} | {r['name']} | {labels[r['status']]} |")
    return TEMPLATE.replace('@@WORKS@@','\n'.join(works)).replace('@@EXCEPTIONS@@','\n'.join(exceptions))


TEMPLATE=(HERE/'reference_report_body.template.md').read_text()


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',required=True,type=Path)
    args=parser.parse_args()
    report=json.loads((HERE/'all_cards_20261207.json').read_text())
    assert report['completed']==report['expected']==1219
    import accelerated
    from model import measure
    library=args.run_dir/'path_dp.dylib'
    if not library.exists():accelerated.build(library)
    accelerated.install(library)
    lookup={r['key']:r for r in report['rows']}
    for key in CASES:
        target=args.run_dir/'scores'/f'{key}.npz'
        if target.exists():continue
        result=measure(args.run_dir/str(key//100000)/'bossrush/User',key)
        assert result['policies']==lookup[key]['policies'],key
        np.savez_compressed(target,**result['field'],**{k:v for k,v in result.items() if k.endswith('_route')})
    figures(report,args.run_dir)
    with (HERE/'all_cards_20261207.csv').open(encoding='utf-8-sig',newline='') as source:
        reader=csv.DictReader(source)
        with (HERE/'reference_cards_20261207.csv').open('w',encoding='utf-8-sig',newline='') as target:
            writer=csv.DictWriter(target,fieldnames=reader.fieldnames);writer.writeheader()
            writer.writerows(r for r in reader if int(r['level'])!=100)
    (ROOT/'威胁度V2全目录实测报告.md').write_text(report_text(report))


if __name__=='__main__':main()
