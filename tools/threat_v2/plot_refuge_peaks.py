#!/usr/bin/env python3
"""展示峰值操作负担及同一时间窗口内的实际自机x/y，不重跑或修改走法。"""
import argparse
import csv
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties,fontManager
import numpy as np

from score_refuge import encounter_departure,event_weight

HERE=Path(__file__).resolve().parent


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--data',type=Path,required=True)
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--keys',default='3300003,3300015,3000005,3300013,2900043,3300001,2900048')
    args=parser.parse_args()
    data=json.loads(args.data.read_text());base=Path(data['run_dir'])
    rows={r['key']:r for r in data['rows']}
    keys=[int(k) for k in args.keys.split(',')]
    font_path=HERE.parents[1]/'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font_path)
    plt.rcParams.update({'font.family':FontProperties(fname=font_path).get_name(),
                         'axes.unicode_minus':False,'font.size':9})
    fig,axes=plt.subplots(len(keys),3,figsize=(17,2.6*len(keys)),layout='constrained',squeeze=False,
                          gridspec_kw={'width_ratios':[2,1,1]})
    for key,(full,xax,yax) in zip(keys,axes):
        row=rows[key];events=row['encounters'];peak=row['operation_peaks']['120']
        assert peak is not None
        folder=base/str(row['level'])/'bossrush/User'
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        with (folder/f'{key}.events.tsv').open() as stream:
            raw_events=list(csv.DictReader(stream,delimiter='\t'))
        profile=np.zeros(row['host_frames'])
        for event in events:profile[encounter_departure(event)]+=event_weight(event)
        cumulative=np.cumsum(np.r_[0.,profile])
        for window,color,label in [(60,'#989FA8','滑动1秒分'),(120,'#286482','滑动2秒分')]:
            rolling=(cumulative[window:]-cumulative[:-window])*100*60/window
            full.plot(np.arange(len(rolling))/60,rolling,color=color,lw=.8,label=label)
        start,end=peak['start_seconds'],peak['end_seconds_exclusive']
        full.axvspan(start,end,color='#E8AE40',alpha=.32)
        full.scatter([start],[peak['score']],s=18,color='#BD7A13',zorder=4)
        full.set_title(f"{row['name']}：T1={row['operation_peaks']['60']['score']:.2f}，T2={peak['score']:.2f}",loc='left')
        full.set_xlim(0,row['seconds']);full.set_ylim(bottom=0)
        full.set_ylabel('窗口负担分');full.grid(alpha=.15)
        first,last=peak['start_frame'],peak['end_frame_exclusive']
        mask=(route[:,0]>=first)&(route[:,0]<last)
        selected=[events[i] for i in peak['encounter_indices']]
        confirmed_ticks={encounter_departure(e) for e in selected}
        for ax,column,color,label in [(xax,1,'#286482','自机 x'),(yax,2,'#686868','自机 y')]:
            ax.plot(route[mask,0]/60,route[mask,column],color=color,lw=1.4,drawstyle='steps-post')
            for event in raw_events:
                tick=int(event['depart'])
                if int(event['executed']) and first<=tick<last and tick not in confirmed_ticks:
                    ax.axvline(tick/60,color='#BBBBBB',lw=.6,alpha=.6)
            for tick in confirmed_ticks:ax.axvline(tick/60,color='#B12C62',lw=.8)
            ax.set_xlim(start,end);ax.set_ylabel(f'{label}（游戏坐标）');ax.grid(alpha=.15)
            low,high=route[mask,column].min(),route[mask,column].max()
            ax.set_ylim(low-max(.6,(high-low)*.12),high+max(.6,(high-low)*.12))
        xax.set_title(f"最高2秒负担：{start:.3f}–{end:.3f}秒",loc='left')
        yax.set_title(f"必要操作{len(selected)}次，{len(selected)/2:.1f}次/秒",loc='left')
    for ax in axes[-1]:ax.set_xlabel('从卡片 init 起的时间（秒）')
    axes[0,0].legend(loc='upper right',fontsize=8)
    fig.suptitle('峰值连续1秒/2秒的必要操作负担；以2秒峰值评分\n左：横轴是滑动窗口起点，黄色标出2秒峰值区间；右：该区间的实际坐标，红线为必要操作起步，灰线为其他执行事件。',fontsize=13)
    args.out.parent.mkdir(parents=True,exist_ok=True);fig.savefig(args.out,dpi=150)
    print(args.out)


if __name__=='__main__':main()
