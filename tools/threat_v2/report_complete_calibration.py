#!/usr/bin/env python3
"""把完整轨迹的实测分量、参数依据、敏感性和独立验证写成报告；不生成人类难度排名。"""
import argparse,hashlib,json,statistics
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
from calibrate_complete import REFERENCE,HOLDOUT

HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[1]
POLICIES=['fixed_centre','centre_micro','sparse_route']
LABELS={2900048:'妹红八非',3300015:'无双风神',3300002:'水迷彩',3300013:'二百十日',3300001:'神德'}


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--experiment-dir',type=Path,required=True);a=p.parse_args()
    config_path=HERE/'parameters_host_reimu_20261207.json';config=json.loads(config_path.read_text());sha=hashlib.sha256(config_path.read_bytes()).hexdigest()
    protocol=json.loads((HERE/'host_holdout_protocol_20261207.json').read_text());assert protocol['unchanged'] and protocol['seed']==config['holdout_seed']
    assert protocol['parameters_sha256_before']==protocol['parameters_sha256_after']==sha
    model_files=['complete_model.py','complete_kernel.cpp','complete_motion.cpp','relative_motion.py','path_dp.cpp']
    model_sha=hashlib.sha256(b''.join((HERE/name).read_bytes() for name in model_files)).hexdigest()
    assert protocol['model_code_sha256_before']==protocol['model_code_sha256_after']==config['model_code_sha256']==model_sha
    field_sha=hashlib.sha256(b''.join((HERE/name).read_bytes() for name in ['complete_model.py','complete_kernel.cpp','path_dp.cpp'])).hexdigest()
    motion_sha=hashlib.sha256(b''.join((HERE/name).read_bytes() for name in ['complete_motion.cpp','relative_motion.py','complete_kernel.cpp'])).hexdigest()
    directories={20260916:'host-final-relative',11111:'host-final-relative11111',config['holdout_seed']:'host-final-relative'+str(config['holdout_seed'])}
    groups={seed:{r['key']:r for r in json.loads((a.experiment_dir/name/'summary.json').read_text())['rows']}
            for seed,name in directories.items()}
    assert set(groups[20260916])==set(REFERENCE+HOLDOUT)
    assert set(groups[11111])==set(groups[config['holdout_seed']])==set(REFERENCE)
    rows=[]
    for seed,cards in groups.items():
        for row in cards.values():
            assert row['frozen_parameters_sha256']==sha and row['parameters']==config['parameters']
            source_path=a.experiment_dir/directories[seed].replace('-relative','')/f"{row['key']}.json"
            assert row['motion_code_sha256']==motion_sha and row['source_score_sha256']==hashlib.sha256(source_path.read_bytes()).hexdigest()
            assert json.loads(source_path.read_text())['calibration_code_sha256']==field_sha
            row={**row,'seed_base':seed,'split':'independent_seed' if seed==config['holdout_seed'] else 'holdout_card' if row['key'] in HOLDOUT else 'development'}
            for metric in row['policies'].values():
                metric['active_seconds']=(row['frames']-row['active_from'])/60
                metric['integrated_pressure']=metric['mean_score']*metric['active_seconds']
            rows.append(row)
    baseline=groups[20260916];summaries=[]
    for key in REFERENCE:
        selected=[r for r in rows if r['key']==key]
        summaries.append({'key':key,'name':LABELS[key],'policies':{policy:{
            'median_p90':statistics.median(r['policies'][policy]['sustained_p90'] for r in selected),
            'min_p90':min(r['policies'][policy]['sustained_p90'] for r in selected),
            'max_p90':max(r['policies'][policy]['sustained_p90'] for r in selected),
            'median_exposure':statistics.median(r['policies'][policy]['integrated_pressure'] for r in selected)} for policy in POLICIES}})
    old=json.loads((a.experiment_dir/'host/3300015.json').read_text())
    new=json.loads((a.experiment_dir/'host-final/3300015.json').read_text())
    diagnostic={'key':3300015,'same_physical_parameters':old['parameters']==new['parameters'],
        'before_invalid_anchor_speed':old['policies']['centre_micro']['sustained_p90'],
        'after_surface_speed':new['policies']['centre_micro']['sustained_p90'],
        'policy':'centre_micro','K_definition':'absolute in both, to isolate the laser field correction'}
    assert diagnostic['same_physical_parameters']
    artifact={'method':'完整schema4/实际0,2,3几何/父对象聚合/局部速度角度U/相对速度K',
        'parameter_sha256':sha,'model_code_sha256':model_sha,'model_files':model_files,
        'parameters':config['parameters'],'protocol':protocol,'reference_summary':summaries,
        'human_labels_used':False,'weight_fit_performed':False,'calibration_scope':'21个完整条目实验；非1219项全目录排名',
        'laser_bug_diagnostic':diagnostic,'rows':rows}
    (HERE/'complete_parameter_validation_20261207.json').write_text(json.dumps(artifact,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    # 灵敏度只使用开发种子，最终独立种子只检验冻结配置。
    font=FontProperties(fname='/System/Library/Fonts/STHeiti Light.ttc');plt.rcParams['axes.unicode_minus']=False
    colors=['#255C99','#D17A18','#008D86','#9355A6','#507A27']
    fig,axes=plt.subplots(1,2,figsize=(12,4.5),constrained_layout=True)
    for key,color in zip(REFERENCE,colors):
        for axis,variable,candidates,fixed in [(axes[0],'reading_span',[14,28,40,56,84],('kinetic_weight',1.5)),(axes[1],'kinetic_weight',[.5,1,1.5,2,3],('reading_span',28))]:
            values=[]
            base=statistics.median(groups[s][key]['policies']['centre_micro']['sustained_p90'] for s in [20260916,11111])
            for value in candidates:
                observed=[]
                for seed in [20260916,11111]:
                    trial=next(t for t in groups[seed][key]['sensitivity']['centre_micro'] if t[variable]==value and t[fixed[0]]==fixed[1])
                    observed.append(trial['sustained_p90'])
                values.append(statistics.median(observed)/base)
            axis.plot(candidates,values,'o-',color=color,label=LABELS[key],linewidth=1.8,markersize=4)
    for axis,title,xlabel in zip(axes,['阅读角度折算尺度','操作压力权重'],['reading_span：度','kinetic_weight：无量纲']):
        axis.set_title(title,fontproperties=font);axis.set_xlabel(xlabel,fontproperties=font);axis.set_ylabel('相对冻结配置的读数',fontproperties=font)
        axis.axhline(1,color='#888',linestyle='--',linewidth=.7);axis.grid(alpha=.2)
    axes[0].axvline(28,color='#555',linestyle=':',linewidth=1);axes[1].axvline(1.5,color='#555',linestyle=':',linewidth=1)
    axes[1].legend(prop=font,frameon=False,fontsize=9)
    fig.savefig(HERE/'complete_parameter_sensitivity_20261207.png',dpi=160);plt.close(fig)
    fig,ax=plt.subplots(figsize=(11,4.5),constrained_layout=True);x=np.arange(len(REFERENCE));width=.24
    for j,(policy,label,color) in enumerate(zip(POLICIES,['原地中央','中央±24微避','全宽择位'],['#9AA4AE','#255C99','#D17A18'])):
        values=[s['policies'][policy]['median_p90'] for s in summaries]
        ax.bar(x+(j-1)*width,values,width,label=label,color=color)
    ax.set_xticks(x,[LABELS[k] for k in REFERENCE],fontproperties=font);ax.set_ylabel('120帧持续压力P90（三种子中位数）',fontproperties=font)
    ax.set_title('同一固定中央弹场下的策略对照；不是人类难度排名',fontproperties=font)
    ax.legend(prop=font,frameon=False);ax.grid(axis='y',alpha=.2)
    fig.savefig(HERE/'complete_policy_comparison_20261207.png',dpi=160);plt.close(fig)
    p=config['parameters'];text=['# 完整数据上的参数校验与优化','',
        '这次先纠正评分器对完整数据的解释，再核定物理参数。没有修改符卡的发弹、速度、判定或原始轨迹，也没有按卡名加减分。最终配置采用当前通用灵梦的零半径、4.5高速和0.5坐标网格；U折算尺度28、操作权重1.5及原合分权重保持基线。','',
        f"五张参考卡均使用完整时长，另有六张留出卡。开发种子为20260916、11111；激光问题修复并冻结实现及参数后，新增{config['holdout_seed']}作独立验证。共21个完整条目实验，而非重新给1219项排名。冻结前后参数与数值实现哈希相同，验证记录见[host_holdout_protocol_20261207.json](tools/threat_v2/host_holdout_protocol_20261207.json)。",'',
        '## 先修正了什么','',
        '**激光锚点不是激光侧边。** 无双风神记录中存在沿自身轴线每帧滑动约60坐标单位的激光锚点。设轴向u=(cosθ,sinθ)，侧边法向n=(−sinθ,cosθ)，则轴向速度su满足su·n=0：锚点很快，侧边却没有横扫。旧计算取max(锚点速度,边界速度)，会把这种滑动错误扩大成全屏动态压力。现在只从当前位置到真正锥端/中段判定的有符号距离变化，计算该处边界速度；横向扫动、转动和端部经过仍有相应速度。','',
        f"同一零半径、4.5移速、同一数据和绝对速度K对照，无双风神中央微避P90从错误的{diagnostic['before_invalid_anchor_speed']:.2f}降到{diagnostic['after_surface_speed']:.2f}。这个差异来自模型解释修复，不是缩小权重。边界距离直接按原锥端宽度计算；锚点沿轴运动与真正横扫分别有回归测试。",'',
        '**复合分部按一个父对象计算。** 距离取参与判定各分部的最小值，压力取该对象各分部贡献的最大值。拖尾或重复节点不会被重复算作多发弹；O只累加其他独立对象。','',
        '**阅读压力在发生时计入。** U仍是自机附近32坐标单位内，普通来弹实测速度方向的圆周标准差，单位为度，未读取发弹源位置。Rₜ=1+min(Uₜ/28,3)，缺少移动方向的帧取R=1。合分用mean(RₜAₜ)，避免把安静时段的角度散布乘到整场压力上；mean(RA)与mean(R)mean(A)相差协方差，时间对应不能省掉。激光不以锚点移动方向伪造U。','',
        '**操作项看相对运动。** K=(|v弹−v机|/4)²，仅最近实际判定表面余量小于16时计入。激光只取判定表面与自机的相对法向速度；自机沿激光平移也不算横穿压力，不使用锚点切向速度。双方共同平移不改变这个相对速度；向同一方向跟随与迎着弹移动的时机要求因而不同。','',
        '## 哪些参数按事实改了','',
        '| 参数 | 旧原型 | 本轮配置 | 依据 |','| --- | ---: | ---: | --- |',
        '| 自机参考半径 | 0.75 | 0 | 通用灵梦init明确A=B=0，采样帧状态同样为0 |',
        '| 横向最大速度 | 4 | 4.5 | 通用灵梦hspeed=4.5；低速默认2只是机体事实，当前理想规划器尚未完整模拟按键高低速切换 |',
        '| 空间网格 | 2 | 0.5 | 4.5恰为9个网格；1坐标网格取整后只能表示4，速度会少11.1% |','',
        '来源为[reimu.lua](THlib/player/reimu/reimu.lua)的init与[player_system.lua](THlib/player/player_system.lua)的低速默认值；[WalkImageSystem.lua](THlib/WalkImageSystem.lua)中PlayerWalkImageSystem:UpdateImage每帧将A/B写入实际a/b，确认零值确实进入引擎判定。这些是物理输入，不应用来凑难度顺序。本报告的所有长度单位均为游戏逻辑坐标，与窗口放大倍数无关。旧0.75/4只作为开发参考值，不能冒充现用机体。','',
        '## 保留参数各管什么','',
        '| 参数 | 值和单位 | 在模型中的具体作用 |','| --- | --- | --- |',
        '| y | −176坐标 | 只研究这一条板底横线；不能代表上下走位 |',
        '| 横向范围 | −184～184坐标 | 原型控制器允许寻找通路的范围 |',
        '| horizon | 120帧＝2秒 | 每次规划向前看多长；不是截断采样长度 |',
        '| reaction / decision | 各12帧＝0.2秒 | 已承诺输入保留12帧，每12帧重规划 |',
        '| comfort | 3坐标 | 距离压力的静态缓冲尺度，不是自机判定半径 |',
        '| timing_error | 3帧＝0.05秒 | 通过ℓ=3+3v，把通过时机误差换算为空间要求；不是反应时间 |',
        '| reading_span | 28度 | U=28时R=2，U=84时达到上限4；没有采用旧源点散布或已撤回的112 |',
        '| kinetic_range | 16坐标 | K只处理贴身运动精度，不让远处快弹直接加操作分 |',
        '| kinetic_weight | 1.5 | 相对速度操作项的合分权重，未按卡名调整 |',
        '| precision_span | 12坐标 | P=(12/(g+12))²；g=12时P=0.25，g=24时P≈0.111 |',
        '| sustained_window | 120帧＝2秒 | 对逐帧读数做2秒平均，再取窗口P90；与全程均值同时报告 |','',
        'g由扣除自机判定后的连续可通行区间求得，使用真实距离零点插值，不把一个网格点直接当成固定缝宽。普通弹按圆/旋转框，激光按真实锥端；不拿贴图大小或最大半轴圆代替。','',
        '逐帧合分保留Aₜ=0.7Fₜ+0.35Oₜ+Pₜ+2I(接触)，Tₜ=100[RₜAₜ+1.5Kₜ]。F的单对象项为exp(−max(m,0)/(3+3v))×max(v/2,0.15)，超过3倍尺度不计；O=F−最大单对象项。F中速度除以2、K中速度除以4是固定归一化单位，不能随着机体移速改成4.5而偷偷改变标尺。100只是显示倍率，T不是死亡概率。','',
        '## 三种子结果','',
        '下面统一比较中央±24微避，避免给不同卡事后挑不同的最低策略。范围是本次三个种子的实测范围，不是全部随机性的上下界。','',
        '| 卡 | 完整采样帧 | 持续压力P90中位数 | 三种子范围 | 累积压力中位数 |','| --- | ---: | ---: | --- | ---: |']
    for s in summaries:
        m=s['policies']['centre_micro'];r=baseline[s['key']]
        text.append(f"| {s['name']} | {r['frames']} | {m['median_p90']:.2f} | {m['min_p90']:.2f}～{m['max_p90']:.2f} | {m['median_exposure']:.0f} |")
    text+=['','累积压力=全程平均T×活跃时长（秒），单位为读数·秒，单列展示而不塞入总分。18秒耐久与约60秒非符即使局部强度接近，持续负担也不同；同样不能把两个压力读数的比值解释为人类难度倍数。','',
        '![三策略对照](tools/threat_v2/complete_policy_comparison_20261207.png)','',
        '## 参数敏感性与留出卡','',
        '在开发种子上交叉比较reading_span=14/28/40/56/84与kinetic_weight=0.5/1/1.5/2/3，共25组。下图每张卡都除以自身冻结配置的读数，只观察改参数的影响，不把不同卡强行拉成指定间隔。没有经确认的人类难度标注，因此不以历史猜测的严格顺序拟合；保留28和1.5。','',
        '![参数敏感性](tools/threat_v2/complete_parameter_sensitivity_20261207.png)','',
        '| 留出卡（未用于定物理参数） | 中央微避P90 | 全宽择位P90 |','| --- | ---: | ---: |']
    for key in HOLDOUT:
        r=baseline[key];text.append(f"| {r['spec']['name']} | {r['policies']['centre_micro']['sustained_p90']:.2f} | {r['policies']['sparse_route']['sustained_p90']:.2f} |")
    y=baseline[3200062]['policies']
    text+=['',f"例如完全墨染的樱花，中央微避{y['centre_micro']['sustained_p90']:.2f}、全宽择位{y['sparse_route']['sustained_p90']:.2f}；这个差异是在同一个条件弹场中进入较薄区域后测到的，不是给卡名加了难度修正。移动自身也计入相对速度K，所以择位读数不会因找到低密度区就自动归零。",'',
        '## 这次没有声称解决的部分','',
        '当前规划器允许每帧选择有限范围内的位移，仍不是完整的键盘按下/释放模型；它只在y=−176横线上移动。自机狙仍来自中央固定站位的记录，候选路线不会反馈到下一次发弹。已见弹的未来曲线使用记录中的后续轨迹，信息量也比临场玩家充分。因此本轮结果是固定条件下的局部场与控制压力，不能直接当作收取难度或全游戏排名。','',
        '没有用提高K权重去掩盖这些结构限制，也没有复用被撤回的1800帧、源点散布或圆近似评分。新入口仅支持本次验证的shape0/2/3；其他形状会明确拒绝，1219项采样完成不等于1219项新评分已完成。','',
        '## 复现','',
        '```sh',
        'python3 tools/threat_v2/calibrate_complete.py --run-dir /tmp/bossrush-complete-current-20261207 --output-dir /tmp/complete-score --parameters tools/threat_v2/parameters_host_reimu_20261207.json',
        'python3 tools/threat_v2/relative_motion.py --run-dir /tmp/bossrush-complete-current-20261207 --scores /tmp/complete-score --output-dir /tmp/complete-relative --parameters tools/threat_v2/parameters_host_reimu_20261207.json',
        "python3 -m unittest discover -s tools/threat_v2 -p 'test_*.py'",'```','',
        '冻结配置见[parameters_host_reimu_20261207.json](tools/threat_v2/parameters_host_reimu_20261207.json)，完整21组分量与25组敏感性见[complete_parameter_validation_20261207.json](tools/threat_v2/complete_parameter_validation_20261207.json)。原始轨迹仍在隔离目录，未改写、未进入Git。','']
    (ROOT/'威胁度完整数据参数校验与优化报告.md').write_text('\n'.join(text))
    print('报告完成：21组完整实验，冻结参数与实现通过独立种子验证',flush=True)

if __name__=='__main__':main()
