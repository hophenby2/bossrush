#!/usr/bin/env python3
"""将常速主线程CPU与真实38战路线画成独立图件，均值叠加、不相加P95。"""
import argparse
import json
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--normal',type=Path,required=True)
    ap.add_argument('--challenge',type=Path)
    ap.add_argument('--output',type=Path,required=True)
    args=ap.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    available={f.name for f in font_manager.fontManager.ttflist}
    family=next((f for f in ['PingFang SC','Arial Unicode MS','Hiragino Sans GB','Heiti TC'] if f in available),None)
    plt.rcParams.update({'font.family':family or 'DejaVu Sans','axes.unicode_minus':False,'font.size':10,
        'axes.spines.top':False,'axes.spines.right':False,'figure.facecolor':'white','savefig.facecolor':'white'})
    normal=json.loads(args.normal.read_text());latest={}
    for card in normal['cards']:
        if card['combat']['post_render_cpu_ms']['count']:
            latest[card['card']]=card
    def cpu(card,key):return card['combat'][key].get('mean',0)
    keys=['logic_cpu_ms','render_cpu_ms','post_render_cpu_ms']
    chosen=sorted(latest.values(),key=lambda c:sum(cpu(c,k) for k in keys),reverse=True)[:12]
    if chosen:
        chosen.reverse();fig,ax=plt.subplots(figsize=(11,7))
        left=[0.0]*len(chosen)
        labels=['逻辑 CPU','Lua 绘制 CPU','原生提交及帧间 CPU'] if family else ['Game logic CPU','Lua rendering CPU','Native/post-render CPU']
        for key,color,label in zip(keys,['#3973ac','#49a88f','#dc9b3b'],labels):
            values=[cpu(c,key) for c in chosen]
            ax.barh(range(len(chosen)),values,left=left,color=color,label=label,height=.7)
            left=[a+b for a,b in zip(left,values)]
        titles=[str(c['card'])+' '+c['title'] if family else str(c['card'])+' '+c['source'] for c in chosen]
        ax.set_yticks(range(len(chosen)),titles)
        ax.axvline(1000/60,color='#a53434',ls='--',lw=1.2,label='60 fps / 16.7 ms')
        ax.set_xlabel('主线程毫秒 / 显示帧（均值）' if family else 'Main-thread milliseconds / displayed frame (mean)')
        ax.set_title('安卓模拟器热点复测：正常速度的主线程 CPU 耗时' if family else 'Selected card reruns: main-thread CPU at normal speed',loc='left',pad=16)
        ax.grid(axis='x',alpha=.15);ax.set_axisbelow(True);ax.legend(loc='lower right',fontsize=9)
        for i,total in enumerate(left):ax.text(total+.3,i,f'{total:.1f}',va='center',fontsize=9)
        ax.set_xlim(0,max(max(left)*1.14,20))
        note='单模拟器、原生灵梦、初始火力、持续射击与库存内定时扔雷。末段含提交及输入/音频，不是 GPU 时间戳。' if family else 'One emulator; native Reimu; initial power; shooting + stock bombs. Post-render CPU includes native submit/input/audio; not GPU timing.'
        note+='\n首尾同卡耗时变化明显；数值只代表此次模拟器运行，不能外推手机或当作稳定的逐卡排名。' if family else '\nSame-card timings varied across the run; these are observed emulator costs, not a stable ranking or phone FPS.'
        fig.text(.02,.025,note,fontsize=8,color='#555555')
        fig.tight_layout(rect=(0,.06,1,1));fig.savefig(args.output/'normal-main-thread.png',dpi=170);plt.close(fig)
    if args.challenge:
        data=json.loads(args.challenge.read_text());cards={c['route_index']:c for c in data['cards'] if c.get('route_index')}
        order=sorted(cards);fig,axes=plt.subplots(3,1,figsize=(12,10),sharex=True)
        axes[0].plot(order,[cards[i]['combat']['interval_ms'].get('mean',float('nan')) for i in order],'-o',ms=3,label='平均帧间隔' if family else 'Mean interval',color='#3973ac')
        axes[0].plot(order,[cards[i]['combat']['interval_ms'].get('p95',float('nan')) for i in order],'-o',ms=3,label='P95',color='#d18532')
        axes[0].axhline(1000/60,color='#888888',ls='--',lw=1,label='16.7 ms');axes[0].set_ylabel('ms / frame');axes[0].legend(ncol=3,fontsize=9)
        axes[0].set_title('38 战完整挑战：持续中间强化与库存内定时扔雷' if family else 'Full 38-card challenge: middle upgrades and periodic stock bombs',loc='left',pad=15)
        left=[0.0]*len(order)
        labels=['逻辑 CPU','Lua 绘制 CPU','原生提交及帧间 CPU'] if family else ['Logic CPU','Lua rendering CPU','Native/post-render CPU']
        for key,color,label in zip(keys,['#3973ac','#49a88f','#dc9b3b'],labels):
            values=[cpu(cards[i],key) for i in order]
            axes[1].bar(order,values,bottom=left,color=color,label=label,width=.7);left=[a+b for a,b in zip(left,values)]
        axes[1].set_ylabel('CPU ms / frame');axes[1].legend(ncol=3,fontsize=9)
        result=data['runs'][0]['results'][0];history=result.get('resource_history',[])
        hi=[r['index'] for r in history]
        axes[2].plot(hi,[r['state'].get('rss_kb',0)/1024 for r in history],'-o',ms=3,color='#3973ac',label='进程 RSS' if family else 'Process RSS')
        axes[2].set_ylabel('RSS MiB');other=axes[2].twinx()
        other.plot(hi,[r['resources']['global_total']+r['resources']['stage_total'] for r in history],'-o',ms=3,color='#d18532',label='资源登记项' if family else 'Resource entries')
        other.set_ylabel('资源登记项' if family else 'Resource entries');other.spines['right'].set_visible(True)
        axes[2].legend(loc='upper left',fontsize=9);other.legend(loc='upper right',fontsize=9)
        for ax in axes:
            for boundary in [4.5,9.5,15.5,22.5,29.5]:ax.axvline(boundary,color='#cccccc',lw=.8)
            ax.grid(axis='y',alpha=.15);ax.set_axisbelow(True)
        ticklabels=[]
        for stage,count in enumerate([4,5,6,7,7,9],1):ticklabels.extend(f'{stage}#{i}' for i in range(1,count+1))
        axes[-1].set_xticks(range(1,39),ticklabels,rotation=65,fontsize=8);axes[-1].set_xlim(.3,38.7)
        bombs=result.get('bombs',[]);fired=sum(bool(b['fired']) for b in bombs)
        text=f"正常速度；{len(result.get('upgrades',[]))} 次中间强化；{fired}/{len(bombs)} 次扔雷成功。资源为开卡时的 Sub API 登记项（含字体别名），用于观察趋势。" if family else f"Normal speed; {len(result.get('upgrades',[]))} middle upgrades; {fired}/{len(bombs)} bomb attempts fired. Resources sampled at card entry, including font aliases."
        fig.text(.02,.015,text,fontsize=8,color='#555555');fig.tight_layout(rect=(0,.045,1,1))
        fig.savefig(args.output/'challenge38-profile.png',dpi=170);plt.close(fig)
    print(str(args.output))


if __name__=='__main__':main()
