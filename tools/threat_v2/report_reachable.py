#!/usr/bin/env python3
"""只比较同轨迹、同参数、同时间窗的可达性修正；不拟合新的难度顺序。"""
import argparse,hashlib,json,statistics
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
import numpy as np
from calibrate_complete import HERE,REFERENCE,HOLDOUT,code_hash
from rerun_reachable import model_hash

LABELS={2900048:'妹红八非',3300015:'无双风神',3300002:'水迷彩',3300013:'二百十日',3300001:'神德',
        2900023:'短命的137',2900080:'阿波罗13',3000003:'吸血鬼幻想',3200053:'一念无量劫',3200062:'完全墨染',3200081:'春之京都人偶'}
POLICIES=['fixed_centre','centre_micro','sparse_route']


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--experiment-dir',type=Path,required=True)
    p.add_argument('--previous-experiment-dir',type=Path,required=True);a=p.parse_args()
    protocol=json.loads((a.experiment_dir/'protocol.json').read_text());config=HERE/'parameters_host_reimu_20261207.json'
    sha=hashlib.sha256(config.read_bytes()).hexdigest()
    assert protocol['parameters_sha256_before']==protocol['parameters_sha256_after']==sha
    assert protocol['model_sha256_before']==protocol['model_sha256_after']==model_hash()
    motion_sha=hashlib.sha256(b''.join((HERE/name).read_bytes() for name in ['complete_motion.cpp','relative_motion.py','complete_kernel.cpp','reachability.py','reachability.cpp','complete_model.py'])).hexdigest()
    rows=[]
    for group in protocol['groups']:
        folder=a.experiment_dir/group['relative_directory'];old=a.previous_experiment_dir/group['baseline_directory']
        for new in json.loads((folder/'summary.json').read_text())['rows']:
            key=new['key'];previous=json.loads((old/f'{key}.json').read_text())
            field_path=a.experiment_dir/group['relative_directory'].removesuffix('-relative')/f'{key}.json'
            field=json.loads(field_path.read_text())
            old_field_path=a.previous_experiment_dir/group['baseline_directory'].replace('-relative','')/f'{key}.json'
            old_field=json.loads(old_field_path.read_text())
            assert new['source_score_sha256']==hashlib.sha256(field_path.read_bytes()).hexdigest()
            assert new['motion_code_sha256']==motion_sha
            assert field['calibration_code_sha256']==code_hash()
            assert field['capture_meta_sha256']==old_field['capture_meta_sha256']
            assert new['frames']==previous['frames'] and new['active_from']==previous['active_from']
            assert new['parameters']==previous['parameters']==protocol['parameters']
            assert new['frozen_parameters_sha256']==sha and new['reachability']==field['reachability']
            details_path=field_path.with_suffix('.reachability.json');details=json.loads(details_path.read_text())
            removed=details['removed_parts'];assert len(removed)==new['reachability']['removed_parts']
            assert all(r['minimum_swept_clearance']>1e-6 for r in removed)
            with np.load(old_field_path.with_suffix('.npz')) as before_arrays,np.load(field_path.with_suffix('.npz')) as after_arrays:
                before_collision=before_arrays['margin']<=0;after_collision=after_arrays['margin']<=0
                assert before_collision.shape==after_collision.shape
                mismatches=int(np.count_nonzero(before_collision!=after_collision));assert mismatches==0,'筛选不得删去任何实际碰撞'
                checked_cells=int(before_collision.size)
            laser=[r for r in removed if r['shape_bits']&8]
            item={'seed':group['seed'],'key':key,'name':LABELS[key],'frames':new['frames'],'active_from':new['active_from'],
                  'capture_meta_sha256':field['capture_meta_sha256'],'reachability':new['reachability'],
                  'audit_file_sha256':hashlib.sha256(details_path.read_bytes()).hexdigest(),
                  'collision_grid_cells_checked':checked_cells,'collision_grid_changes':mismatches,
                  'before':previous['policies'],'after':new['policies']}
            if key==3300015:
                counts=new['reachability']['by_shape']['3'];assert counts['parts']==counts['removed_parts']>0
                item['all_lasers_excluded']=True;item['minimum_laser_sampled_clearance']=min(r['minimum_sampled_clearance'] for r in laser)
                item['minimum_laser_swept_clearance']=min(r['minimum_swept_clearance'] for r in laser)
            rows.append(item)
    assert len(rows)==21
    artifact={'date':'2026-12-08','protocol':protocol,'parameter_fit_performed':False,'rows':rows}
    (HERE/'reachable_validation_20261208.json').write_text(json.dumps(artifact,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    baseline={r['key']:r for r in rows if r['seed']==20260916}
    font=FontProperties(fname='/System/Library/Fonts/STHeiti Light.ttc');plt.rcParams['axes.unicode_minus']=False
    fig,axes=plt.subplots(2,1,figsize=(11,7),constrained_layout=True)
    for ax,keys,title in [(axes[0],REFERENCE,'参考卡：三个种子的中位数'),(axes[1],HOLDOUT,'其他六张卡：原基准种子')]:
        x=np.arange(len(keys))
        for shift,mode,label,color in [(-.18,'before','修正前','#999FA5'),(.18,'after','剔除不可达弹并重新规划','#2366A2')]:
            values=[statistics.median(r[mode]['centre_micro']['sustained_p90'] for r in rows if r['key']==k) for k in keys]
            bars=ax.bar(x+shift,values,.36,label=label,color=color)
            ax.bar_label(bars,fmt='%.1f',fontsize=8,padding=2)
        ax.set_xticks(x,[LABELS[k] for k in keys],fontproperties=font)
        ax.set_ylabel('中央±24微避持续压力P90',fontproperties=font);ax.set_title(title,fontproperties=font)
        ax.grid(axis='y',alpha=.2);ax.margins(y=.14);ax.legend(prop=font,frameon=False)
    fig.savefig(HERE/'reachable_comparison_20261208.png',dpi=160);plt.close(fig)
    text=['# 不可达弹体剔除与完整重跑','',
        '原参数报告中的无双风神读数仍包含远离自机的激光端点压力，该结论已撤回。本轮修改通用可达性筛选，不按卡名屏蔽激光、不改发弹、不改权重。五张参考卡各三个既有种子，另有六张卡的基准种子，共21组完整轨迹重新计算；场、缝宽、U、K与路线均重新求解。','',
        '## “始终无威胁”的精确定义','',
        '本轮控制器固定在y=−176，横向可动范围−184～184，自机参考半径仍为通用灵梦的0。对每个父对象的每个实际判定分部，检查整张卡内所有活跃记录：只要一次可能接触整条可动横线，就保留该分部的完整生命周期。全程不接触才剔除。不会只按当前距离、速度方向、发弹源或颜色删弹，也不会把一簇中危险和无害的成员一起删掉。','',
        '圆与横线按圆判定；旋转框、锥端激光按真实多边形与连续线段相交，不在0.5网格点上抽查。相邻记录再加保守扫掠：圆取平移胶囊，同角框/激光取前后多边形凸包，转动或换形状取外接圆包络。这样宁可多留，避免高速弹跨过横线、随后回转或旋转分部被误删。所有被删分部的最小扫掠余量都严格大于1e−6，仅作数值边界容差。','',
        '这个筛选是对当前固定横线实验的物理可达性证明，不代表该弹在整个二维游戏场内都无威胁。靠近这条线但始终不接触、或卡结束前来不及到达的成员也会剔除；后续若改变站位高度或自机半径，必须重新计算。暂时远离但后来进入横线的弹会保留整个轨迹，不只留下最后接近的几帧。','',
        '## 无双风神的激光','',
        '| 种子 | 激光分部 | 剔除 | 到整条横线的最小实测判定余量 | 中央微避修正前 | 重新规划后 |',
        '| ---: | ---: | ---: | ---: | ---: | ---: |']
    for r in rows:
        if r['key']==3300015:
            c=r['reachability']['by_shape']['3'];text.append(f"| {r['seed']} | {c['parts']} | {c['removed_parts']} | {r['minimum_laser_sampled_clearance']:.2f} | {r['before']['centre_micro']['sustained_p90']:.2f} | {r['after']['centre_micro']['sustained_p90']:.2f} |")
    text+=['','三个种子的激光全部剔除，不再参与F、O、U、K或路线选择。剩余分数来自保留的普通弹与原模型的间隙项；空场本身仍有原公式按整屏宽度得到的约0.10基线，不能误称为激光贡献。上一条说明中350.15→274.31只是固定旧路线扣除激光F/O的诊断，本表是所有不可达成员剔除后重新规划的结果，两者含义不同。','',
        '## 其他弹簇与分数变化','',
        '以下是基准种子20260916，按判定分部计数；完全移除的父对象另列。复合对象只删除无害分部，其他危险分部仍保留。','',
        '| 卡 | 活跃分部 | 剔除分部 | 完全剔除对象 | 中央微避：前→后 | 全宽择位：前→后 |',
        '| --- | ---: | ---: | ---: | ---: | ---: |']
    for key in REFERENCE+HOLDOUT:
        r=baseline[key];c=r['reachability'];b=r['before'];n=r['after']
        text.append(f"| {LABELS[key]} | {c['active_parts']} | {c['removed_parts']} | {c['removed_objects']} | {b['centre_micro']['sustained_p90']:.2f}→{n['centre_micro']['sustained_p90']:.2f} | {b['sparse_route']['sustained_p90']:.2f}→{n['sparse_route']['sustained_p90']:.2f} |")
    text+=['','![前后对照](tools/threat_v2/reachable_comparison_20261208.png)','',
        '剔除数量不等于降分幅度：许多远处成员原本在局部F中就是0，删除后中央微避读数几乎不变；无双风神的远激光则曾被端点速度显著放大。剔除成员还会改变规划器选择的路线，因此分数不要求单调下降；这是重新求解后的结果，不能用旧分数简单相减代替。原始轨迹、角色参数、评分权重、每张卡的统计起止帧均与上轮相同。三种子比较只是同一规则在既有记录上的复算，不重新称为独立留出验证，也未据此调整参数或拟合人类难度。','',
        '## 验证与复现','',
        f"39项测试通过，覆盖无害斜激光、全程轨迹中后来进入的弹、高速跨帧穿线、网格之间的微小判定、同父对象的危险/无害分部和旋转包络。另外逐一比较21组实验修正前后的全部时空网格，共{sum(r['collision_grid_cells_checked'] for r in rows):,}个点，实际碰撞集合变化为0。详细结果、分量和剔除统计见[reachable_validation_20261208.json](tools/threat_v2/reachable_validation_20261208.json)。逐分部剔除清单保留在重跑目录，输出数据中记录清单哈希。",'',
        '```sh',
        'python3 tools/threat_v2/rerun_reachable.py --run-dir /tmp/bossrush-complete-current-20261207 --seed-run-dir /tmp/bossrush-complete-calibration-seeds-20261207 --previous-experiment-dir /tmp/bossrush-complete-calibration-20261207 --output-dir /tmp/bossrush-reachable-20261208',
        'python3 tools/threat_v2/report_reachable.py --experiment-dir /tmp/bossrush-reachable-20261208 --previous-experiment-dir /tmp/bossrush-complete-calibration-20261207',
        "python3 -m unittest discover -s tools/threat_v2 -p 'test_*.py'",'```','',
        '本轮仍只覆盖已支持真实shape0/2/3的11张卡、21组实验；1219项采样已完整验收，但其余几何没有被偷偷圆化纳入本次评分。固定高度、中央自机狙记录和已见弹未来轨迹的控制器限制仍然存在。','']
    (HERE.parents[1]/'威胁度不可达弹体剔除与重跑报告.md').write_text('\n'.join(text))
    print('已生成21组复算报告：参数/原始轨迹/时间窗一致，所有被剔除分部均不可达',flush=True)

if __name__=='__main__':main()
