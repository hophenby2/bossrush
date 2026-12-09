#!/usr/bin/env python3
"""比较原版录像与原版闭环控制的实际位置，不把固定弹场路线当作反馈执行。"""
import argparse
import csv
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
import numpy as np

from align_refuge import movement_summary


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('runs',nargs='+',type=Path)
    parser.add_argument('--out',type=Path,required=True)
    args=parser.parse_args()
    font=Path('/System/Library/Fonts/STHeiti Light.ttc')
    if font.exists():
        font_manager.fontManager.addfont(str(font))
        plt.rcParams['font.family']=font_manager.FontProperties(fname=str(font)).get_name()
    plt.rcParams['axes.unicode_minus']=False
    fig,axes=plt.subplots(len(args.runs),2,figsize=(13,3.2*len(args.runs)),squeeze=False,layout='constrained')
    summaries=[]
    for folder,pair in zip(args.runs,axes):
        result=json.loads((folder/'live-result.json').read_text())
        assert result['kind']=='original_th10_live_solver_inputs'
        assert result['native_input_mismatches']==0 and result['maximum_input_feedback_error']<1e-4
        spec=result['case']
        with (folder/'input-feedback.tsv').open() as stream:
            live=list(csv.DictReader(stream,delimiter='\t'))
        with (Path(spec['reference'])/'native-replay.tsv').open() as stream:
            original={int(r['counter']):r for r in csv.DictReader(stream,delimiter='\t') if int(r['stage'])==spec['stage']}
        counters=np.array([int(r['counter']) for r in live])
        assert np.array_equal(counters,np.arange(spec['first'],spec['first']+len(live)))
        times=(counters-result.get('source_first',spec['first']))/60
        p=np.array([[float(r['x']),float(r['y'])] for r in live])
        q=np.array([[int(original[t]['x100'])/100,224-int(original[t]['y100'])/100] for t in counters])
        for dim,ax in enumerate(pair):
            ax.plot(times,q[:,dim],color='#7a7a7a',lw=1.1,label='原版 rep')
            ax.plot(times,p[:,dim],color='#246ca6',lw=1.25,label='原版闭环求解器')
            ax.set(xlabel='自选段起算时间（秒，60帧/秒）',ylabel=f"游戏 {'xy'[dim]}",ylim=(-224,224))
            ax.set_title(f"{spec['key']} · {'xy'[dim]} · 接管 {len(live)} 帧 · 原版死亡帧 {result['native_dead_frames']}")
            ax.grid(alpha=.2);ax.legend(frameon=False,loc='upper right')
        summaries.append(dict(key=spec['key'],first=spec['first'],last=int(counters[-1]),frames=len(live),
                              opening_replay_frames=result.get('opening_replay_frames',0),
                              complete_requested_window=result['complete_requested_window'],
                              native_dead_frames=result['native_dead_frames'],
                              replay=movement_summary(q),solver=movement_summary(p),
                              kernel_sha256=result['kernel_sha256']))
    fig.suptitle('相同原版初始状态；接管后各自更新自机狙与伤害，后续弹场会分叉\n移动段不等于必要操作；本图不证明人类难度已经校准',fontsize=13)
    args.out.parent.mkdir(parents=True,exist_ok=True)
    fig.savefig(args.out,dpi=145);plt.close(fig)
    args.out.with_suffix('.json').write_text(json.dumps(summaries,ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':main()
