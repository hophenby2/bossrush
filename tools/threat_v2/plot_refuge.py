#!/usr/bin/env python3
"""绘制实际自机坐标与确认换位时刻；不把轨迹线冒充子弹形状。"""
import argparse
import csv
import json
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties,fontManager

HERE=Path(__file__).resolve().parent


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--data',type=Path,default=HERE/'refuge_all_20261208.json')
    p.add_argument('--out',type=Path,default=HERE/'figures/refuge_reference_timeline.png')
    p.add_argument('--keys',default='3000021,3300003,3300024,3000005')
    args=p.parse_args()
    data=json.loads(args.data.read_text());base=Path(data['run_dir'])
    font_path=HERE.parents[1]/'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font_path)
    font=FontProperties(fname=font_path)
    plt.rcParams.update({'font.family':font.get_name(),'axes.unicode_minus':False,'font.size':11})
    keys=list(map(int,args.keys.split(',')))
    fig,axes=plt.subplots(len(keys),1,figsize=(14,2.5*len(keys)),layout='constrained',squeeze=False)
    axes=axes[:,0]
    for ax,key in zip(axes,keys):
        row=next(r for r in data['rows'] if r['key']==key)
        folder=base/str(row['level'])/'bossrush/User'
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        with (folder/f'{key}.events.tsv').open() as stream:
            events=list(csv.DictReader(stream,delimiter='\t'))
        ax.plot(route[:,0]/60,route[:,1],label='自机 x',color='#286482',lw=1.25)
        ax.plot(route[:,0]/60,route[:,2],label='自机 y',color='#686868',lw=1.25)
        confirmed_departures={int(e.get('encounter_first_depart',e['depart'])) for e in row['encounters']}
        for event in events:
            if not int(event['executed']):continue
            confirmed=int(event['depart']) in confirmed_departures
            ax.axvline(float(event['depart'])/60,color='#b12c62' if confirmed else '#c9c9c9',
                       lw=.8 if confirmed else .5,alpha=.8 if confirmed else .45)
        ax.set_xlim(0,row['seconds']);ax.set_ylabel('游戏坐标')
        ax.grid(alpha=.16)
        status='路线通过' if row['status']=='valid' else f"策略未解：接触{row['native_hit_frames']}帧，紧急反应{row['late_notices']}次"
        peak=row.get('operation_peaks',{}).get('120')
        if peak is not None:
            ax.axvspan(peak['start_seconds'],peak['end_seconds_exclusive'],color='#E8AE40',alpha=.3)
            title=(f"{row['name']}  ·  最高2秒内必要操作 {peak['necessary_operations']} 次"
                   f"（{peak['necessary_operations_per_second']:.2f}次/秒） · 分数 {peak['score']:.2f} · {status}")
        else:title=f"{row['name']}  · 全程操作 {row['confirmed_switches']} 次（历史诊断，不作峰值评分） · {status}"
        ax.set_title(title,loc='left',fontsize=11)
    axes[0].legend(loc='upper right',ncol=2)
    axes[-1].set_xlabel('从卡片 init 起的宿主时间（秒，60 帧/秒）')
    fig.suptitle('实际自机走位与必要操作\n红线：继续原走法后来会遇险；灰线：其他已执行事件。标记不表示整片安全区关闭。',fontsize=15)
    args.out.parent.mkdir(parents=True,exist_ok=True)
    fig.savefig(args.out,dpi=150)
    print(args.out)


if __name__=='__main__':main()
