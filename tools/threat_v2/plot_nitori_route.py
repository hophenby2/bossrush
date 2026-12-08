#!/usr/bin/env python3
"""直接画原生运行记录的自机x(t)、y(t)，不将点位失效称为安全区关闭。"""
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
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',type=Path,required=True)
    parser.add_argument('--out',type=Path,default=HERE/'figures/nitori_player_xy.png')
    args=parser.parse_args()
    folder=args.run_dir/'33/bossrush/User';key=3300003
    route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
    with (folder/f'{key}.events.tsv').open() as stream:
        events=list(csv.DictReader(stream,delimiter='\t'))
    counted=[e for e in events if int(e['actual_closure'])>=0]
    result=json.loads((folder/f'{key}.refuge.json').read_text())
    capture=json.loads((folder/f'{key}.capture.json').read_text())
    font_path=HERE.parents[1]/'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font_path);font=FontProperties(fname=font_path)
    plt.rcParams.update({'font.family':font.get_name(),'axes.unicode_minus':False,'font.size':12})
    fig,axes=plt.subplots(2,1,figsize=(13,7.5),sharex=True,layout='constrained')
    colors=['#276482','#575f68']
    for ax,column,label,color in zip(axes,[1,2],['自机 x','自机 y'],colors):
        ax.plot(route[:,0]/60,route[:,column],color=color,lw=1.7,label='实际坐标')
        ax.scatter([int(e['depart'])/60 for e in counted],[float(e['x0' if column==1 else 'y0']) for e in counted],
                   s=16,color='#bd642b',zorder=3,label='被计入的移动起点（56次）')
        ax.set_ylabel(label+'（游戏坐标）');ax.grid(alpha=.18)
        ax.set_xlim(0,result['frames']/60);ax.set_xticks(np.arange(0,61,5))
    axes[0].set_ylim(-200,40);axes[0].set_yticks([-192,-144,-96,-48,0,32])
    axes[1].set_ylim(-216,-152);axes[1].set_yticks(np.arange(-208,-151,8))
    axes[1].set_xlabel('从符卡 init 起的宿主时间（秒，60 帧／秒）')
    axes[0].legend(loc='upper right',ncol=2,fontsize=11)
    fig.suptitle('荷取一非：本次自动路线的 x(t)、y(t)\n这是程序实际走过的路线，不代表正确或最简走法',fontsize=17)
    moving=np.linalg.norm(np.diff(route[:,1:],axis=0),axis=1)>1e-5
    fig.supxlabel(f"完整 {result['frames']/60:.2f} 秒 · 发起 {len(events)} 次移动，计入 {len(counted)} 次 · 静止帧 {100*(~moving).mean():.2f}%\n"
                  '橙点只表示旧计数器计入的移动，不能据此认定整个安全区关闭。y 轴使用板底局部范围。',fontsize=11)
    args.out.parent.mkdir(parents=True,exist_ok=True);fig.savefig(args.out,dpi=160)
    excerpt={'run_dir':str(args.run_dir.resolve()),'capture_fingerprint':capture['fingerprint'],
             'seed':capture['seed']+3*7919,'route':route.tolist(),'events':events,
             'interpretation':'actual automated route, not a validated regional-closure count'}
    args.out.with_suffix('.json').write_text(json.dumps(excerpt,ensure_ascii=False,indent=2)+'\n')
    print(args.out.resolve())


if __name__=='__main__':main()
