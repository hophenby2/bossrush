#!/usr/bin/env python3
"""绘制实战录像与三个种子的原生通道走法；只使用报告中保留的实测坐标。"""
import json
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties,fontManager

HERE=Path(__file__).resolve().parent


def main():
    data=json.loads((HERE/'hands_route_validation_20261208.json').read_text())
    font=FontProperties(fname=HERE.parents[1]/'THlib/UI/font/NotoSansCJKjp-Bold.otf')
    fontManager.addfont(font.get_file())
    plt.rcParams.update({'font.family':font.get_name(),'axes.unicode_minus':False,'font.size':11})
    fig=plt.figure(figsize=(14,9),layout='constrained')
    grid=fig.add_gridspec(2,2,height_ratios=[1,1.1])
    for col,(name,route,crossings) in enumerate([
        ('你的录像 · 种子52678',data['human']['route'],data['human']['ring_crossings']),
        ('自动规划 · 独立种子20450972',data['policies'][0]['first_two_waves'],data['policies'][0]['ring_crossings'])]):
        ax=fig.add_subplot(grid[0,col]);a=np.asarray(route)
        ax.plot(a[:,0]/60,a[:,2],color='#1c2732',lw=1.7,label='自机 y')
        for birth in [157,517]:
            t=np.arange(birth,int(a[-1,0])+1);y=96-.52*(t-birth)
            visible=y>=-224
            ax.plot(t[visible]/60,y[visible],color='#477b9e',ls='--',lw=1.05,label='慢米弹环最低点' if birth==157 else None)
        for i,c in enumerate(crossings,1):
            ax.scatter(c['frame']/60,c['y'],s=45,color='#c47122',zorder=4)
            ax.annotate(f"穿环{i} · {c['frame']/60:.2f}秒",(c['frame']/60,c['y']),xytext=(-20,-33),textcoords='offset points',fontsize=10)
        ax.set_title(name,loc='left');ax.set_ylim(-192,112);ax.set_xlim(0,a[-1,0]/60)
        ax.set_xlabel('符卡开始后的时间（秒）');ax.set_ylabel('游戏 y');ax.grid(alpha=.15)
        ax.legend(loc='upper right',fontsize=9)
    ax=fig.add_subplot(grid[1,:])
    for i,r in enumerate(data['policies']):
        a=np.asarray(r['full_route_plot'])
        ax.plot(a[:,0]/60,a[:,2],lw=1.05,alpha=.8,label=f"种子{r['seed']} · {r['confirmed_switches']}次换位")
    for e in data['policies'][0]['events']:
        ax.axvline(e['depart']/60,color='#b05c55',lw=.65,alpha=.4)
    ax.set_xlim(0,data['policies'][0]['seconds']);ax.set_ylim(-208,96)
    ax.set_title('完整105秒 · 三个种子均无碰撞、无容错失效、无紧急反应',loc='left')
    ax.set_xlabel('符卡开始后的时间（秒）；细红线为第一个种子的换位出发时刻');ax.set_ylabel('游戏 y')
    ax.grid(alpha=.15);ax.legend(loc='lower right',ncol=3,fontsize=9)
    fig.suptitle('手长足长大人：通道内上下跟随，与穿过米弹环的换区分开统计',fontsize=17)
    out=HERE/'figures/hands_route_validation.png';out.parent.mkdir(exist_ok=True)
    fig.savefig(out,dpi=140);print(out)


if __name__=='__main__':main()
