#!/usr/bin/env python3
"""无双风神择位与正直者激光预测的原生回归证据，不输出难度排名。"""
import csv
import hashlib
import json
from pathlib import Path

import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties, fontManager

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]


def read(base,key,level):
    base=Path(base);folder=base/str(level)/'bossrush/User'
    c=json.loads((folder/f'{key}.capture.json').read_text())
    r=json.loads((folder/f'{key}.refuge.json').read_text())
    assert c['complete'] and c['geometry_complete'] and c['lifecycle_complete'] and c['ended']=='card_end'
    assert c['feedback'] and not c['observation_only'] and c['sampled_frames']==r['frames']
    with (folder/f'{key}.hits.tsv').open() as stream:
        hits=[int(e['frame']) for e in csv.DictReader(stream,delimiter='\t')]
    assert hits==c.get('native_collision_ticks',[]) and len(hits)==r['collision_frames']
    for f in ['window_state','final_window_state']:
        s=c[f];assert not s['visible'] and not s['focused'] and s['activation_policy']==2
    a=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
    assert len(a)==r['frames'] and np.all(a[0,1:]==[0,-176])
    assert np.all(np.diff(a[:,0])==1)
    assert np.max(np.linalg.norm(np.diff(a[:,1:],axis=0),axis=1))<=4.5001
    flow=folder/f'{key}.entry_flow.tsv'
    data={'run_dir':str(base),'key':key,'seed_base':c['seed'],
          'actual_seed':c['seed']+c['spec']['index']*7919,'fingerprint':c['fingerprint'],
          'seconds':r['frames']/60,**r,
          'x_range':[float(a[:,1].min()),float(a[:,1].max())],
          'y_range':[float(a[:,2].min()),float(a[:,2].max())],
          'final_position':a[-1,1:].tolist(),
          'route_sha256':hashlib.sha256((folder/f'{key}.route.tsv').read_bytes()).hexdigest()}
    if flow.exists():data['entry_flow_sha256']=hashlib.sha256(flow.read_bytes()).hexdigest()
    return data,a,np.loadtxt(flow,skiprows=1) if flow.exists() else None


def main():
    font_path=ROOT/'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font_path)
    plt.rcParams.update({'font.family':FontProperties(fname=font_path).get_name(),
                         'axes.unicode_minus':False,'font.size':11})
    old=read('/tmp/bossrush-refuge-v29-20261208-musou-center',3300015,33)
    current=[read('/tmp/bossrush-refuge-v35-20261208-'+tag,3300015,33)
             for tag in ['samples9','musou11111','musou424242']]
    assert len({p[0]['fingerprint'] for p in current})==1
    for d,a,f in current:
        assert d['collision_frames']==d['margin_violation_frames']==d['late_notices']==0
        assert d['setup_frames']==0 and d['setup_goal']==[0,-176]
    fig,axes=plt.subplots(3,1,figsize=(13,11),layout='constrained')
    colors=['#24658c','#45824b','#b56b27']
    for ax,col in zip(axes[:2],[1,2]):
        ax.plot(old[1][:,0]/60,old[1][:,col],color='#8b8b8b',ls='--',lw=1.5,label='旧：只找最近合法点（种子基数20260916）')
        for (d,a,f),color in zip(current,colors):
            ax.plot(a[:,0]/60,a[:,col],color=color,lw=1.5,label=f"新：种子基数 {d['seed_base']}")
        ax.set_xlim(0,18.05);ax.set_xlabel('实际宿主时间（秒）')
        ax.set_ylabel('自机 '+('x' if col==1 else 'y')+'（游戏坐标）')
        ax.grid(alpha=.2)
    axes[0].set_ylim(-192,192);axes[0].set_yticks([-184,-168,-96,0,96,168,184])
    axes[0].legend(loc='upper right',fontsize=9)
    axes[1].set_ylim(-208,-144);axes[1].set_yticks([-208,-192,-176,-160,-144])
    for (d,a,f),color in zip(current,colors):
        q=f[f[:,1]==-176]
        axes[2].plot(q[:,0],q[:,2]/d['seconds'],color=color,lw=1.5,label=str(d['seed_base']))
    axes[2].set_xlabel('观察位置 x（游戏坐标，固定 y=-176）')
    axes[2].set_ylabel('邻域来弹加权进入量／秒')
    axes[2].grid(alpha=.2);axes[2].legend(title='种子基数',fontsize=9)
    axes[2].set_xlim(-184,184)
    axes[2].set_title('全程实际弹体轨迹得到的择位诊断量；不进入难度分',loc='left')
    fig.suptitle('无双风神：从同一中央起点选择外围通道\n全部实际步行；没有指定左右边缘，也没有修改攻击',fontsize=17)
    out=HERE/'figures/musou_target_selection_v35.png';out.parent.mkdir(exist_ok=True)
    fig.savefig(out,dpi=150);plt.close(fig)
    honest_old=read('/tmp/bossrush-refuge-v27-20261208-samples9',2900043,29)
    honest_new=[read('/tmp/bossrush-refuge-v28-20261208-honest'+tag,2900043,29)
                for tag in ['', '-seed11111','-seed424242']]
    for d,a,f in honest_new:assert d['collision_frames']==d['margin_violation_frames']==d['late_notices']==0
    honest_current=read('/tmp/bossrush-refuge-v35-20261208-samples9',2900043,29)
    assert honest_current[0]['collision_frames']==honest_current[0]['margin_violation_frames']==honest_current[0]['late_notices']==0
    fig,axes=plt.subplots(2,1,figsize=(13,7),sharex=True,layout='constrained')
    for ax,col in zip(axes,[1,2]):
        ax.plot(honest_old[1][:,0]/60,honest_old[1][:,col],color='#a0a0a0',lw=1,label='旧：激光阶段预测错误')
        ax.plot(honest_current[1][:,0]/60,honest_current[1][:,col],color='#24658c',lw=1.6,label='当前：激光阶段修复与通道择位')
        ax.set_ylabel('自机 '+('x' if col==1 else 'y')+'（游戏坐标）');ax.grid(alpha=.2)
        ax.set_ylim((-192,192) if col==1 else (-224,224));ax.set_xlim(0,70.05)
    axes[0].legend(loc='upper right');axes[1].set_xlabel('实际宿主时间（秒）')
    fig.suptitle('正直者之死：当前完整70.05秒，接触、容错失效与紧急反应均为0\n额外核查横向移动通道，避免为寻找静止点而逃向上方',fontsize=15)
    honest_fig=HERE/'figures/honest_phase_prediction_fix.png'
    fig.savefig(honest_fig,dpi=150);plt.close(fig)
    data={'kind':'route_regression_not_difficulty_validation',
          'musou_before':old[0],'musou_after':[d for d,a,f in current],
          'honest_before':honest_old[0],'honest_after':[d for d,a,f in honest_new],
          'honest_current':honest_current[0],
          'figures':[str(out),str(honest_fig)],'score_validated':False}
    details=HERE/'route_selection_validation_20261208.json'
    details.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
    text=['# 无双风神择位与正直者走位修复','',
          '这次核对的是实际路线是否合理，以及原生碰撞是否通过；没有据此宣布安全区评分或人类难度排序通过。','',
          '## 无双风神为什么留在中央','',
          '旧目标把所有可停留到120帧预测末尾的位置视为同档，只按最近距离选择，找到首个完整停留点就停止。因此它没有利用外围较疏的空间。仅指定一个边缘开局也不能修正这个选择目标。','',
          '新目标仍只在旧站位将失效时选择落点，但会在实际可达的横向通道里，比较已观察来弹进入邻域的累计通量、同窗二维可停留空间和通道宽度。来弹通量根据弹体前后帧的位置计算，不读发弹源；静止弹不会每帧重复贡献进入量。这些是择位依据，不进入难度公式。','',
          '所有验证从实际 `(0,-176)` 出生，未指定边缘，`setup_frames=0`。从中央到外围的移动全部通过逐帧速度、正式碰撞及1像素站位容错检查。短时空隙和随机波动仍可能使路线向内回摆，这些路线没有被称为最简或最优人类路线。','',
          '| 种子基数 | 时长/秒 | 实际x范围 | 最终x | 实际y范围 | 接触/容错失效/紧急反应 |',
          '| ---: | ---: | --- | ---: | --- | --- |']
    for d,a,f in current:
        text.append(f"| {d['seed_base']} | {d['seconds']:.2f} | {d['x_range']} | {d['final_position'][0]} | {d['y_range']} | 0 / 0 / 0 |")
    text+=['',f'![无双风神实际择位]({out.relative_to(ROOT).as_posix()})','',
           '下图第三栏取完整运行期间的实际轨迹，固定观察高度y=-176，使用同一邻域核比较各x位置。它说明本次弹场的外围来弹较少，不是“每一帧、每一个像素都严格单调”的证明。','',
           '## 正直者为什么跑到上半场','',
           '旧预测把预热时可见的完整预警提前当成有伤害的整束光柱，又没有预测固定的结束时间。被裁到光柱中点的短判定段还会随旋转移动，不能把这个移动误当作整束平移。错误预测排除了合法的板底路线，远处暂时空白区域反而被选中；长距离移动期间又受到新生狙弹影响。','',
           '现在观察适配器向规划器传递原laser198已有的60帧预热、120帧激活、20帧消散和180帧旋转参数，按正式几何还原短段、整段与旋转终止。不修改原攻击，不提前知道随机角，也不按卡名改变评分。','',
           f"旧路线实际接触{honest_old[0]['collision_frames']}帧，容错失效{honest_old[0]['margin_violation_frames']}帧，紧急反应{honest_old[0]['late_notices']}次；修正后20260916、11111、424242三个种子基数均完整70.05秒、三项均为0。",'',
           f"修正后路线x范围{honest_new[0][0]['x_range']}，y范围{honest_new[0][0]['y_range']}。三个种子弹场的快照不同，路线相同；没有把同一份弹场复制成三份结果。",'',
           f"当前本版路线x范围{honest_current[0]['x_range']}、y范围{honest_current[0]['y_range']}；横向后备路径单独记录，不将尚未归类的移动当成零分。",'',
           '反应12帧从威胁首次可见起计时，移动结束时不会重收一次反应等待；新出现的攻击仍须经过12帧。遇到只有短时静止点的局面，会先检查同一高度随时间移动的通道，每次执行3帧后重新观察，避免为凑满两秒静止而作大幅纵向转移。','',
           f'![正直者修复前后实际坐标]({honest_fig.relative_to(ROOT).as_posix()})','',
           '## 证据与适用范围','',
           f'完整运行目录、源码与内核指纹、实际种子和路线SHA-256见[{details.name}]({details.relative_to(ROOT).as_posix()})。两张主图采用v35的实际路线；v28三个种子的生命周期专项保留为独立历史证据，没有混用为本版种子验收。','',
           '当前固定局部集合的区域关闭计数仍未通过语义验证，不能因为路线现在无碰撞就宣布评分可信。这里只验证了这两个已查明的走位错误。','']
    report=ROOT/'无双风神与正直者走位修复.md'
    report.write_text('\n'.join(text))
    print(report)
    print(out)
    print(honest_fig)


if __name__=='__main__':main()
