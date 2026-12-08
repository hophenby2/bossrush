#!/usr/bin/env python3
"""报告完整样例试跑；区域原型读数与碰撞通过、难度有效性分别标注。"""
import argparse
import csv
import hashlib
import json
from pathlib import Path

import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties, fontManager

from score_refuge import read_card, PARAMETERS

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
KEYS = [3300003, 3000005, 3300013, 3000021, 3300024, 3300015,
        2900043, 3300001, 2900048]
NAMES = ['荷取一非', '红色幻想乡', '二百十日', '彩虹的风铃',
         '手长足长大人', '无双风神', '正直者之死', '神德', '妹红八非']


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def plot_routes(rows, base, out):
    font_path = ROOT / 'THlib/UI/font/NotoSansCJKjp-Bold.otf'
    fontManager.addfont(font_path)
    plt.rcParams.update({'font.family': FontProperties(fname=font_path).get_name(),
                         'axes.unicode_minus': False, 'font.size': 10})
    figures = []
    for page in range(3):
        fig, axes = plt.subplots(3, 2, figsize=(14, 10), layout='constrained')
        for pair, row in zip(axes, rows[page*3:page*3+3]):
            folder = base / str(row['level']) / 'bossrush/User'
            route = np.loadtxt(folder / f"{row['key']}.route.tsv", skiprows=1, ndmin=2)
            events = row['events']
            closed = [e for e in events if int(e['region_closure_tick']) >= 0]
            with (folder / f"{row['key']}.hits.tsv").open() as stream:
                hits = [int(e['frame']) for e in csv.DictReader(stream, delimiter='\t')]
            for ax, column, label in zip(pair, [1, 2], ['x', 'y']):
                ax.plot(route[:, 0]/60, route[:, column], lw=1.2,
                        color='#355970', label='实际自机坐标')
                valid_ticks = [int(e['depart']) for e in closed if int(e['depart']) < len(route)]
                if valid_ticks:
                    ax.scatter(np.array(valid_ticks)/60, route[valid_ticks, column],
                               color='#ca7a25', s=20, zorder=3, label='原型判为区域关闭的移动')
                if hits:
                    ax.scatter(np.array(hits)/60, route[hits, column], color='#bd2545',
                               marker='x', s=18, zorder=4, label='实际接触')
                ax.set_xlim(0, row['seconds'])
                ax.set_ylim((-192, 192) if column == 1 else (-216, 200))
                ax.set_ylabel(f'游戏坐标 {label}')
                ax.set_xlabel('从卡 init 起的宿主时间（秒）')
                ax.grid(alpha=.17)
                ax.set_title(f"{row['short_name']} · {label}(t) · "
                             f"移动 {row['moves']} / 原型关闭 {row['confirmed_switches']} / "
                             f"接触 {row['native_hit_frames']} 帧", loc='left')
                ax.legend(loc='best', fontsize=8)
        fig.suptitle('九张样例：程序实际走位；橙点是待验证判定，不代表正确换区', fontsize=15)
        path = out / f'refuge_samples9_routes_{page+1}.png'
        fig.savefig(path, dpi=150)
        plt.close(fig)
        figures.append(path)
    return figures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', required=True, type=Path)
    parser.add_argument('--out', type=Path, default=HERE/'refuge_samples9_trial_20261208.json')
    parser.add_argument('--report', type=Path, default=ROOT/'安全区九张样例试跑报告.md')
    args = parser.parse_args()
    args.out=args.out.resolve()
    args.report=args.report.resolve()
    base = args.run_dir.resolve()
    plan = json.loads((base/'plan.json').read_text())
    specs = {s['key']: s for s in plan['cards']}
    assert set(specs) == set(KEYS), '本报告必须完整包含指定九张，不能少卡或混入别卡'
    assert plan['headless'], '本次要求无窗口运行'
    rows = []
    for key, name in zip(KEYS, NAMES):
        row = read_card(base, specs[key], include_events=True)
        folder = base/str(row['level'])/'bossrush/User'
        capture = json.loads((folder/f'{key}.capture.json').read_text())
        assert capture['fingerprint'] == plan['fingerprint'], '混用版本'
        for field in ['window_state', 'final_window_state']:
            state = capture[field]
            assert state['visible'] is False and state['focused'] is False
            assert state['activation_policy'] == 2
        route = np.loadtxt(folder/f'{key}.route.tsv', skiprows=1, ndmin=2)
        events = row['events']
        row.update(short_name=name, route_validation=row['status'], score_validated=False,
                   experimental_readout=row['observed_action_load'],
                   score=None,
                   x_range=[float(route[:, 1].min()), float(route[:, 1].max())],
                   y_range=[float(route[:, 2].min()), float(route[:, 2].max())],
                   stationary_fraction=float(np.mean(np.linalg.norm(np.diff(route[:, 1:], axis=0), axis=1)<1e-5)),
                   tiny_parent_regions=sum(0<int(e['region_before_cells'])<=12 for e in events),
                   empty_target_regions=sum(int(e['region_after_cells'])==0 for e in events),
                   headless_states={f: capture[f] for f in ['window_state', 'final_window_state']},
                   file_sha256={suffix: digest(folder/f'{key}.{suffix}') for suffix in
                       ['capture.json', 'refuge.json', 'events.tsv', 'route.tsv', 'frames.f32.gz', 'hits.tsv']})
        row['status'] = 'diagnostic_model_unvalidated'
        rows.append(row)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    out = HERE/'figures'
    out.mkdir(exist_ok=True)
    figures = plot_routes(rows, base, out)
    data = {'kind': 'diagnostic_trial_not_a_difficulty_ranking', 'model_validated': False,
            'expected': len(KEYS), 'completed': len(rows), 'run_dir': str(base),
            'fingerprint': plan['fingerprint'], 'plan_sha256': digest(base/'plan.json'),
            'parameters': {**PARAMETERS, 'experimental_region_half_extent': 24,
                           'experimental_region_grid': .5},
            'raw_capture_reused': plan['raw_capture_reused'], 'rows': rows,
            'figures': [str(p) for p in figures]}
    args.out.write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False)+'\n')
    text = ['# 安全区九张样例试跑', '',
            '九张均重新从 init 跑到自然结束，使用同版内核与观察器、同一种子基数和实际自机反馈；没有复用旧弹场。本轮不调整评分权重，择位算法以运行计划记录为准。', '',
            '**结论：当前原型尚未通过安全区语义验证，以下读数不是有效难度分或排名。** 无碰撞只说明这条自动路线通过碰撞检查，不能证明其换区计数合理；有碰撞或紧急反应的路线另行标明。', '',
            '| 样例 | 时长/秒 | 已登记移动 | 旧点容错失效 | 原型区域关闭 | 已分类读数† | 实际接触/帧 | 容错失效/帧 | 紧急反应/次 | 待归类横向移动/帧 |',
            '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |']
    for r in rows:
        text.append(f"| {r['short_name']} | {r['seconds']:.2f} | {r['moves']} | "
                    f"{r['old_point_contacts']} | {r['confirmed_switches']} | {r['experimental_readout']:.2f} | "
                    f"{r['native_hit_frames']} | {r['margin_violation_frames']} | {r['late_notices']} | {r['unclassified_horizontal_moving_frames']} |")
    text.extend(['', '† 为已登记事件按现有原型公式得到的诊断输出。未通过安全区识别验收；待归类横向移动不作为零难度，存在此类移动时评分入口拒绝输出分数。失败路线上的数值更不能作为难度分。旧点容错失效指旧坐标的 1 像素容错邻域后来被占据，不等于该处发生实际接触。', '',
                 '诊断公式为 `100 × Σ事件权重 / 完整秒数`，权重 `R × (1 + P + C)`。`R = 1 + min(U/28, 3)`；`P = [12/(g+12)]²`；`C` 取反应余量与可提前/延迟出发窗口两项时间精度读数的较大者。弹列标签不改变权重。公式输入的区域事件尚不可靠，所以这里没有通过改权重使排序符合预期。', '',
                 '## 本轮检查了什么', '',
                 '每张卡均核对完整生命周期、连续宿主帧、几何记录总量、实时 float64 几何、同版指纹，以及原生碰撞和独立几何检查的接触帧数及逐帧时刻。开卡、结卡均验证窗口不可见、不取焦点且无 Dock 图标。关闭受击后消弹，因此失败路线仍保留完整原弹场。', '',
                 '## 为什么不能按这些数值排名', '',
                 '原型将半径 24、网格 0.5 的局部正方形当作区域；后续 regionFor 会复制父区域，再排除预测中会被占据的位置。这个逐次相交的集合只会缩小，已经离开的弹体不会使父区域恢复，不能代表随时间延续的真实安全通道。', '',
                 '随后验证的是“还能否在这片固定集合内连续绕弹”。存在一条复杂绕弹路线，也不等于原有的可停留区域没有关闭。因此原型既可能把人为裁碎的集合消失误计为关闭，也可能把多次主动避弹漏计为同一区域延续。', '',
                 '荷取的平行弹列间通道应当与后续同列弹经过区分；二百十日的独立来弹则不能仅因仍能在邻域里绕开而漏计。这一轮用于暴露两种错误，不能用调权重修饰计数。', '',
                 '## 实际自机轨迹', '',
                 '横轴为实际宿主时间；x、y 分开画。橙点标出原型计数对应的移动，红叉为实际接触。没有将移动次数或旧点接触次数改称正确换区次数。', ''])
    for path in figures:
        text.extend([f'![九张样例实际轨迹]({path.relative_to(ROOT).as_posix()})', ''])
    text.extend(['## 复现与证据', '',
                 f'运行目录：`{base}`。', '',
                 f'同版指纹：`{plan["fingerprint"]}`。', '',
                 f'结构化明细：[{args.out.name}]({args.out.relative_to(ROOT).as_posix()})，包含各卡种子、全量事件、坐标范围和六类原始文件 SHA-256。', '',
                 '```sh',
                 f"python3 tools/threat_v2/run_refuge.py --run-dir {base} --keys 3300003,3000005,3300013,3000021,3300024,3300015,2900043,3300001,2900048 --workers 3 --target-policy {plan.get('target_policy','nearest')}",
                 f'python3 tools/threat_v2/report_refuge_samples.py --run-dir {base}',
                 '```', ''])
    args.report.write_text('\n'.join(text))
    print(args.report)
    for r in rows:
        print(r['short_name'], f"{r['experimental_readout']:.2f}",
              '关闭', r['confirmed_switches'], '接触', r['native_hit_frames'],
              '容错', r['margin_violation_frames'], '紧急', r['late_notices'])


if __name__ == '__main__':
    main()
