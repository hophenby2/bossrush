#!/usr/bin/env python3
"""只在九张、三个种子的验收文件通过后生成当前报告。"""
import argparse
import csv
import hashlib
import json
from pathlib import Path

import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties,fontManager
from score_refuge import read_card,PARAMETERS

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
KEYS=[3300003,3000005,3300013,3000021,3300024,3300015,2900043,3300001,2900048]
NAMES=['荷取一非','红色幻想乡','二百十日','彩虹的风铃','手长足长大人','无双风神','正直者之死','神德','妹红八非']


def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()


def plot_routes(rows,base,out):
    font=ROOT/'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font)
    plt.rcParams.update({'font.family':FontProperties(fname=font).get_name(),'axes.unicode_minus':False,'font.size':10})
    figures=[]
    for page in range(3):
        fig,axes=plt.subplots(3,2,figsize=(14,10),layout='constrained')
        for pair,row in zip(axes,rows[page*3:page*3+3]):
            folder=base/str(row['level'])/'bossrush/User'
            route=np.loadtxt(folder/f"{row['key']}.route.tsv",skiprows=1,ndmin=2)
            ticks=sorted({int(e['depart']) for e in row['encounters'] if int(e['depart'])<len(route)})
            for ax,col in zip(pair,[1,2]):
                ax.plot(route[:,0]/60,route[:,col],color='#355970',lw=1.1,label='实际自机坐标')
                if ticks:ax.scatter(np.array(ticks)/60,route[ticks,col],s=13,color='#ba6742',zorder=3,label='必要操作：原走法后来会遇险')
                ax.set(xlim=(0,row['seconds']),ylim=(-192,192) if col==1 else (-216,200),
                       xlabel='从卡 init 起的宿主时间 / 秒',ylabel='游戏 '+('x' if col==1 else 'y'))
                ax.set_title(f"{row['short_name']} · {'x' if col==1 else 'y'}(t) · 实际接触 {row['native_hit_frames']} 帧",loc='left')
                ax.grid(alpha=.17);ax.legend(loc='best',fontsize=7)
        fig.suptitle('第一种子的实际走位；标记不代表整个安全区关闭',fontsize=15)
        p=out/f'refuge_samples9_validated_routes_{page+1}.png';fig.savefig(p,dpi=150);plt.close(fig);figures.append(p)
    return figures


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--validation',type=Path,default=HERE/'refuge_validation.json')
    ap.add_argument('--out',type=Path,default=HERE/'refuge_samples9_validated_20261208.json')
    ap.add_argument('--report',type=Path,default=ROOT/'安全区九张样例验收报告.md')
    args=ap.parse_args();gate=json.loads(args.validation.read_text())
    assert gate['passed'] and gate['sample_reference_passed'],'先修复和验收，不能将失败运行写成有效分数'
    assert gate['scorer_sha256']==digest(HERE/'score_refuge.py')
    bases=[Path(gate['native_run']),*map(Path,gate['additional_runs'])];all_rows=[];first=[]
    for i,base in enumerate(bases):
        plan=json.loads((base/'plan.json').read_text());specs={s['key']:s for s in plan['cards']}
        assert plan['fingerprint']==gate['source_fingerprint']+':'+gate['kernel_sha256']
        for key,name in zip(KEYS,NAMES):
            r=read_card(base,specs[key],include_events=True);assert r['score_eligible']
            folder=base/str(r['level'])/'bossrush/User';route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
            r.update(short_name=name,run_dir=str(base),x_range=[float(route[:,1].min()),float(route[:,1].max())],
                     y_range=[float(route[:,2].min()),float(route[:,2].max())],final_position=route[-1,1:].tolist(),
                     file_sha256={suffix:digest(folder/f'{key}.{suffix}') for suffix in
                        ['capture.json','refuge.json','route.tsv','events.tsv','commands.tsv','continuations.tsv','region_masks.bin.gz','frames.f32.gz','hits.tsv','late.tsv','identity.tsv']})
            all_rows.append(r)
            if i==0:first.append(r)
    out=HERE/'figures';out.mkdir(exist_ok=True);figures=plot_routes(first,bases[0],out)
    data=dict(kind='nine_reference_validation',scope=gate['scope'],validation_sha256=digest(args.validation),
              fingerprint=gate['source_fingerprint']+':'+gate['kernel_sha256'],parameters=PARAMETERS,
              accepted_checks=gate['qualitative_checks'],rows=all_rows,figures=list(map(str,figures)))
    args.out.write_text(json.dumps(data,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    text=['# 九张样例的安全区、实际走位与计分核对','',
      '本轮范围为指定的九张关底符卡/非符，每张三个独立种子。全部从 init 原生无头运行到自然结束，自机坐标反馈参与后续发弹；没有拿固定弹场代替自机诱导后的实际弹场。','',
      '通过的是本报告列出的物理约束和预登记样例条件。这不证明其余未跑条目已经通过，也不等同于全角色、全策略的人类难度排名。','',
      '## 安全区缩小不等于必须躲避','',
      '令场内可移动范围为 D，当前各弹体对自机的危险判定集合为 Cᵢ(t)，则当前自由集合是 S(t)=D∖⋃Cᵢ(t)。来弹穿过某处，只削去它实际覆盖的部分；其余部分可以继续存在，弹体离开后空间也会恢复。不能把“有弹进入邻域”直接改写成“自机受到威胁”或“整区关闭”。','',
      '| 实际情况 | 几何更新 | 控制和统计 |','| --- | --- | --- |',
      '| 子弹进入区域的一侧，原站位始终安全 | 区域缩小或分裂 | 保持不动，无躲避事件 |',
      '| 旧站位即将失效，剩余区域仍有可达位置 | 从原站位向剩余可用部分找路线 | 记录真实躲避；不称整区关闭 |',
      '| 区域整体平移，能够连续跟随 | 更新可用区域及位置 | 连续跟随单列，不把每帧运动计作换区 |',
      '| 剩余区域无法继续提供可达路线 | 寻找其他区域 | 路径必须通过真实移速、反应及碰撞检查 |','',
      '实现以 0.5 坐标网格计算预测窗口内的自由点集，再取得落点所在的连通分量，保留其凹槽、孔洞和弯曲部分。它是离散近似，不是用内接矩形面积代替整片区域。原走法将失效时，寻找可达的持续落点或路线；可在现有分量内继续，也可在确有更好可达落点时择位。不重新围着旧站位画矩形。区域模板保留，实际占用随新弹场逐帧检查；来弹离开后，模板内的空间可以恢复。无近期威胁且能够完整停留时更新证书。','',
      '## 当前计分的确切含义','',
      '先核对已执行动作：决策时已可见的真实弹体后来确实会占据原走法的 1 像素容错邻域，才保留这一经过。原走法可能是原地站立，也可能是已经选择的移动路线；必要停步同样记录。相同弹体的一次经过产生的规划分段合并，避免三帧重规划被乘算成多次躲避。远处来弹造成的区域削减不会独自生成分数。','',
      '保留既有修饰量：R=1+min(U/28,3)，P=[12/(g+12)]²；C 由反应余量和经实际轨迹复核的提前/延迟窗口决定。U 只取自机附近来弹的速度方向，不取发射源分布。R(1+P+C) 的范围为 1～12，发射源位置与边界弹沿边高速运动均不直接加分。','',
      '主量为必要输入调整的频率：T=100·Σ[Rᵢ(1+Pᵢ+Cᵢ)]/完整秒数。安全区面积变化只保留为几何诊断，不参与乘分，也不独自生成任何避弹事件。原走法仍安全时，不因区域远处被削减就移动。','',
      'T=100×必要操作频率×平均修饰量。原始移动数量、继续旧走法的接触、旧分量内的可达性耗尽诊断、连续跟随时长分别保留；不能将可达性耗尽改称整片自由空间消失。','',
      '## 三个种子的实测结果','',
      '| 样例 | 分数中位数〔范围〕 | 必要操作频率 / 秒 | 平均修饰量 | 原生/几何/容错失效/紧急反应 |',
      '| --- | ---: | ---: | ---: | --- |']
    for key,name in zip(KEYS,NAMES):
        group=[r for r in all_rows if r['key']==key];v=[r['score'] for r in group]
        med=lambda k:float(np.median([r[k] for r in group if r[k] is not None])) if any(r[k] is not None for r in group) else None
        modifier=med("event_weight_mean");modifier_text=f"{modifier:.2f}" if modifier is not None else "—"
        text.append(f'| {name} | {np.median(v):.2f}〔{min(v):.2f}～{max(v):.2f}〕 | {med("switch_hz"):.3f} | {modifier_text} | 全部为 0 |')
    text+=['','这些数值是当前控制策略的负担估计。安全区几何通过反例检查，并不自动证明该策略的必要操作频率等于人类难度；参照范围以外应继续用实际路线检验。','',
      '## 修复与独立验证','',
      f'正式判定逐点对照 {gate["geometry_oracle_points"]:,} 点。行为测试覆盖区域侧面被削去而自机不动、普通横切来弹、三档平行弹速、连续移动通道、稀疏弹环、预警与反射、出生减速和既定等待后加速。','',
      'TH10 的出生减速、最后一帧半步加整步、以及已安装的等待后加速程序被分别观察，预测不再把出生瞬时高速永久外推，也不把尚未随机确定的未来方向提前读出来。确定反射由可见父段提供预警，实际子段需在预计出生帧及几何一致时才继承该预警时钟。','',
      '相同宽度的平行通道旋转 0°、3°、6°、15° 后，连通区域面积变化不超过 5%。另有孔洞反例：通道能够绕过障碍连接其上下两侧，不能按一个内接矩形丢掉上半部分。每次区域内规划都保存分量掩码，计分前用实际指令逐点核对分量归属，而不只检查外包围框。','',
      '全部指令逐帧核对实际起点和下一帧反馈。原生碰撞、独立几何接触、自机死亡/受击状态、1 像素容错、反应约束、完整生命周期和窗口状态均独立检查。没有通过隐去失败动作或改变受击判定放行。','',
      '## 实际自机坐标','',
      '下面绘制第一种子的 x(t)、y(t)。标记表示执行过的必要操作且继续原走法后来会遇险，不表示整片安全区关闭。另外两个种子的坐标范围、最终位置、全部事件和文件哈希见结构化结果。','']
    for f in figures:text += [f'![九张样例实际坐标]({f.relative_to(ROOT).as_posix()})','']
    text += ['## 复现与范围','',
      f'结构化结果：[{args.out.name}]({args.out.relative_to(ROOT).as_posix()})。验收：[refuge_validation.json](tools/threat_v2/refuge_validation.json)。',
      '',f'内核 SHA-256：`{gate["kernel_sha256"]}`。','',
      '四作全目录不能从九张参照的通过状态直接推断；未实际运行、未覆盖的作品或条目仍须单独验收。','']
    args.report.write_text('\n'.join(text))
    print(args.report)

if __name__=='__main__':main()
