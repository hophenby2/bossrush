#!/usr/bin/env python3
"""归档原版轨迹、绘制逐卡轨迹图，保存与移植版路线分开的回归记录。"""
import argparse
import csv
import gzip
import hashlib
import html
import json
import math
from pathlib import Path
import shutil
import warnings

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
import numpy as np
from PIL import Image

FONT = Path('/System/Library/Fonts/STHeiti Light.ttc')
if FONT.exists():
    font_manager.fontManager.addfont(str(FONT))
    plt.rcParams['font.family'] = font_manager.FontProperties(fname=str(FONT)).get_name()
plt.rcParams['axes.unicode_minus'] = False


def zipped(path, data):
    path.write_bytes(gzip.compress(data, compresslevel=6, mtime=0))


def plot_spells(a, out):
    spells = a['spells']
    h = math.ceil(len(spells) / 4)
    fig, axes = plt.subplots(h, 4, figsize=(11, h * 3.1), squeeze=False, layout='constrained')
    for ax, s in zip(axes.flat, spells):
        p = np.array(s['points'])
        ax.plot(p[:, 1], p[:, 2], color='#286ca4', linewidth=.65)
        ax.scatter(p[0, 1], p[0, 2], c='#208050', marker='o', s=15, label='开卡')
        ax.scatter(p[-1, 1], p[-1, 2], c='#ad375b', marker='x', s=17, label='结束')
        ax.set(xlim=(-192, 192), ylim=(-224, 224), aspect='equal', xticks=[-192, 0, 192], yticks=[-224, 0, 224])
        ax.set_title(f"S{s['stage']} · #{s['spell']} · {s['seconds']:.2f}s\n{s['name']}", fontsize=7)
        ax.tick_params(labelsize=7)
        ax.grid(alpha=.18)
    for ax in list(axes.flat)[len(spells):]:
        ax.set_visible(False)
    fig.suptitle(f"TH{a['game']:02d} · {a['name']} · 原版自机轨迹（游戏坐标）", fontsize=13)
    with warnings.catch_warnings():
        warnings.simplefilter('ignore', UserWarning)
        fig.savefig(out, dpi=140)
    plt.close(fig)


def selected_plot(audits, out):
    targets = [(6, 50, '红色幻想乡'), (7, 111, '完全墨染的樱花'), (8, 138, '阿波罗13'),
               (8, 186, '永夜返－寅时四刻'), (10, 52, '无双风神'), (10, 96, '神德')]
    fig, axes = plt.subplots(6, 2, figsize=(12, 17), gridspec_kw={'width_ratios': [1, 3]}, layout='constrained')
    for (game, sid, label), (spatial, timeline) in zip(targets, axes):
        a, s = next((a, s) for a in audits for s in a['spells'] if a['game'] == game and s['spell'] == sid)
        p = np.array(s['points'])
        t = (p[:, 0] - p[0, 0]) / 60
        spatial.plot(p[:, 1], p[:, 2], color='#286ca4', linewidth=.8)
        spatial.scatter(p[0, 1], p[0, 2], c='#208050', s=18, marker='o')
        spatial.scatter(p[-1, 1], p[-1, 2], c='#ad375b', s=22, marker='x')
        spatial.set(xlim=(-192, 192), ylim=(-224, 224), aspect='equal', xticks=[-192, 0, 192], yticks=[-224, 0, 224])
        spatial.set_title(label, fontsize=12)
        timeline.plot(t, p[:, 1], color='#286ca4', linewidth=1, label='自机 x')
        timeline.plot(t, p[:, 2], color='#a86c13', linewidth=1, label='自机 y')
        timeline.set(xlabel='原版活动符卡起算时间（秒，60逻辑帧/秒）', ylabel='游戏坐标', ylim=(-224, 224))
        timeline.set_title(f"TH{game:02d} · {len(p):,} 实测帧 · 含开卡整位与收点", fontsize=11)
        timeline.legend(loc='upper right', ncol=2, frameon=False)
        for ax in [spatial, timeline]:
            ax.grid(alpha=.2)
    fig.suptitle('原版成功录像的实际自机位置；圆点为开卡，叉号为结束', fontsize=15)
    fig.savefig(out, dpi=145)
    plt.close(fig)


def native_images(audits, out):
    pictures = []
    for game, sid, label in [(8, 138, '阿波罗13'), (10, 52, '无双风神'), (10, 96, '神德')]:
        a, s = next((a, s) for a in audits for s in a['spells'] if a['game'] == game and s['spell'] == sid)
        folder = Path(a['trace_folder'])
        assert not any('\tskip_main_draw\t1\t' in line for line in (folder / 'observer-events.tsv').read_text().splitlines())
        entries = list(csv.DictReader((folder / 'native-snapshots.tsv').read_text(encoding='cp932', errors='replace').splitlines(), delimiter='\t'))
        entries = [r for r in entries if int(r['stage']) == s['stage'] and int(r['spell']) == sid and s['start'] <= int(r['counter']) <= s['end']]
        entry = min(entries, key=lambda r: abs(int(r['counter']) - s['start'] - 600))
        counter = int(entry['counter'])
        point = next(p for p in s['points'] if p[0] == counter)
        filename = f'native-th{game}-spell{sid}-t{counter}.png'
        Image.open(folder / entry['file']).save(out / filename)
        pictures.append(f"<figure><img src='{filename}' width='640' height='480' alt='{label}原版实际画面'><figcaption>{label} · 原版关卡帧 {counter} · 自机 ({point[1]:.2f}, {point[2]:.2f})。此图是该原版帧实际绘制的画面。</figcaption></figure>")
    return ''.join(pictures)


def policy_comparison(candidate, baseline, out):
    plan = json.loads((candidate / 'plan.json').read_text())
    rows = []
    fig, axes = plt.subplots(len(plan['cards']), 2, figsize=(12, len(plan['cards']) * 2.25), layout='constrained')
    for spec, (a, b) in zip(plan['cards'], axes):
        key, level = spec['key'], spec['level']
        records = []
        for label, folder, color in [('修正前', baseline, '#9a9a9a'), ('修正后', candidate, '#286ca4')]:
            base = folder / str(level) / 'bossrush/User'
            data = np.loadtxt(base / f'{key}.route.tsv', skiprows=1)
            result = json.loads((base / f'{key}.refuge.json').read_text())
            records.append(result)
            a.plot(data[:, 0] / 60, data[:, 1], c=color, lw=.9, label=label)
            b.plot(data[:, 0] / 60, data[:, 2], c=color, lw=.9, label=label)
        before, after = records
        assert after['collision_frames'] == after['illegal_motion_frames'] == after['margin_violation_frames'] == after['late_notices'] == 0
        rows.append(dict(key=key, name=spec['name'], before_distance=before['distance'], after_distance=after['distance'],
                         raw_events_before=before['events'], raw_events_after=after['events'], frames=after['frames'],
                         collision_frames=0, illegal_motion_frames=0, margin_violation_frames=0, late_notices=0))
        a.set_title(spec['name'] + ' · x', fontsize=10)
        b.set_title(spec['name'] + ' · y', fontsize=10)
        for ax in [a, b]:
            ax.set(ylim=(-224, 208), xlabel='移植版自卡 init 起的宿主时间（秒）', ylabel='游戏坐标')
            ax.grid(alpha=.2)
        a.legend(ncol=2, frameon=False, fontsize=8)
    fig.suptitle('相同移植版攻击、相同种子、完整时限的算法回归；与原版录像时间轴分开', fontsize=13)
    fig.savefig(out / 'policy-comparison.png', dpi=140)
    plt.close(fig)
    (out / 'policy-comparison.json').write_text(json.dumps(dict(candidate=str(candidate), baseline=str(baseline), rows=rows), ensure_ascii=False, indent=2))
    return rows


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('audits', nargs='+', type=Path)
    p.add_argument('--output', required=True, type=Path)
    p.add_argument('--motion-audit', required=True, type=Path)
    p.add_argument('--render-comparison', required=True, type=Path)
    p.add_argument('--candidate', required=True, type=Path)
    p.add_argument('--baseline', required=True, type=Path)
    args = p.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    audits = [json.loads(f.read_text()) for f in args.audits]
    manifests, table, all_spells = [], [], []
    for source, a in zip(args.audits, audits):
        assert a['dead_frames'] == a['bomb_input_frames'] == 0
        assert all(s['input_mismatches'] == 0 for s in a['stage_audits'])
        label = source.stem.removesuffix('-audit')
        folder = Path(a['trace_folder'])
        raw = (folder / 'native-replay.tsv').read_bytes()
        assert hashlib.sha256(raw).hexdigest() == a['trace_sha256']
        zipped(out / f'{label}-native.tsv.gz', raw)
        zipped(out / f'{label}-audit.json.gz', source.read_bytes())
        shutil.copy2(folder / 'observer-events.tsv', out / f'{label}-events.tsv')
        plot_spells(a, out / f'{label}-routes.png')
        manifests.append(dict(label=label, game=a['game'], replay_sha256=a['replay_sha256'],
                              executable_sha256=a['executable_sha256'], trace_sha256=a['trace_sha256'],
                              observed_frames=a['observed_frames'], spell_count=a['spell_count'],
                              trace=f'{label}-native.tsv.gz', audit=f'{label}-audit.json.gz'))
        table.append(f"<tr><td>{html.escape(label)}</td><td>{a['observed_frames']:,}</td><td>{a['spell_count']}</td>"
                     f"<td>0 / 0 / 0</td><td><a href='{label}-routes.png'>逐卡轨迹图</a> · <a href='{label}-native.tsv.gz'>原始位置</a> · <a href='{label}-audit.json.gz'>逐帧符卡段</a></td></tr>")
        for s in a['spells']:
            all_spells.append(dict(replay=label, game=a['game'], **{k: v for k, v in s.items() if k != 'points'}))
    with (out / 'spell-index.csv').open('w') as f:
        fields = ['replay', 'game', 'stage', 'spell', 'name', 'start', 'end', 'frames', 'seconds', 'x_range', 'y_range', 'longest_stop_frames']
        w = csv.DictWriter(f, fields, extrasaction='ignore')
        w.writeheader()
        w.writerows(all_spells)
    shutil.copy2(args.motion_audit, out / 'motion-audit.json')
    shutil.copy2(args.render_comparison, out / 'render-comparison.json')
    selected_plot(audits, out / 'native-selected-routes.png')
    original_pictures = native_images(audits, out)
    policy = policy_comparison(args.candidate, args.baseline, out)
    for version, folder in [('before', args.baseline), ('after', args.candidate)]:
        target = out / f'policy-{version}'
        target.mkdir(exist_ok=True)
        shutil.copy2(folder / 'plan.json', target / 'plan.json')
        plan = json.loads((folder / 'plan.json').read_text())
        for spec in plan['cards']:
            base = folder / str(spec['level']) / 'bossrush/User'
            for suffix in ['route.tsv', 'commands.tsv', 'events.tsv', 'refuge.json', 'capture.json', 'late.tsv', 'hits.tsv']:
                source = base / f"{spec['key']}.{suffix}"
                shutil.copy2(source, target / source.name)
    total = sum(a['observed_frames'] for a in audits)
    count = sum(a['spell_count'] for a in audits)
    unique = len({(a['game'], s['spell']) for a in audits for s in a['spells']})
    (out / 'manifest.json').write_text(json.dumps(dict(observed_frames=total, spell_segments=count, unique_spells=unique,
                                                     runs=manifests, replay_input_mismatches=0, dead_frames=0, bomb_input_frames=0), ensure_ascii=False, indent=2))
    policy_rows = ''.join(f"<tr><td>{html.escape(r['name'])}</td><td>{r['frames']:,}</td><td>{r['before_distance']:.1f} → {r['after_distance']:.1f}</td><td>0 / 0 / 0 / 0</td></tr>" for r in policy)
    spells = ''.join(f"<tr><td>{s['replay']}</td><td>{s['stage']} / {s['spell']}</td><td>{html.escape(s['name'])}</td><td>{s['start']}–{s['end']}</td><td>{s['seconds']:.2f}</td><td>{s['longest_stop_frames']}</td></tr>" for s in all_spells)
    content = f'''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><title>原版录像走位与算法回归</title>
<style>body{{font:16px/1.65 system-ui,sans-serif;max-width:1180px;margin:36px auto;padding:0 24px;color:#20252b;background:#fff}}table{{border-collapse:collapse;width:100%;font-size:14px}}th,td{{text-align:left;padding:9px;border-bottom:1px solid #ddd}}img{{max-width:100%;height:auto}}a{{color:#1d6093}}details{{margin:24px 0}}code{{background:#eee;padding:2px 5px}}</style>
<h1>五份原版成功录像与安全区算法回归</h1><p>2026-12-09 · <b>{total:,} 个原版实测位置帧，{count} 个符卡段，去重 {unique} 张符卡</b>。原版输入逐帧一致，无关内缺帧、无死亡、无炸弹输入。位置来自原版进程，不是从按键积分的模拟坐标。</p>
<table><tr><th>录像</th><th>位置帧</th><th>符卡段</th><th>输入差异 / 死亡 / 炸弹</th><th>数据</th></tr>{''.join(table)}</table>
<p>永夜抄两份均走 4B 魔理沙，分别进入 6A、6B；没有覆盖 4A 灵梦或 Extra。149 段包含两份永夜抄共同的前五面，不能说成 149 张不同符卡。妖妖梦旧采集四面道中的 358 帧已重采齐，新旧共同的 107,475 帧全字段一致。风神录从一面连续播放，绕开原版四面起播问题。</p>
<h2>原版实际走法</h2><p>图中只有自机的真实轨迹。含开卡整位和收点；不能把所有移动都当成被迫避弹。横坐标为逻辑帧 / 60，纵坐标为游戏坐标。原始文件保留每帧输入与状态；妖妖梦的状态 4 是森罗结界，不能当死亡，也不能将结界内穿弹当成常态可行走法。</p><img src="native-selected-routes.png" alt="六张原版符卡的自机轨迹及 x、y 随时间变化">
<details open><summary>原版实际画面与同帧自机坐标</summary>{original_pictures}</details>
<h2>已经修改的通用逻辑</h2><p>固定整数帧方向键位移代替任意角度、小数速度插值。红魔乡灵梦 B 4/2、妖妖梦灵梦 B 4/1.6、永夜抄结界组 4/2、风神录灵梦 B 4.5/2；斜向使用实际组合速度，风神录每轴截断至百分之一，6/7/8 与移植宿主各自的 float 存储也纳入规划。减速只读取已知自机状态，不按符卡编号猜测。</p>
<p>先找移动后能停留的落点，找不到才用连续时空搜索。比较持续寿命、实际移动帧数与位移；连通余量仅用于平局。墙另一边的空区不算作当前通道余量，远处稍宽也不覆盖可就近停下的走法。连续跟随累计量化余量，防止反复重规划导致漂移。方向键、移速倍率与非法移动帧数均导出。</p>
<h2>相同移植版攻击与种子的完整回归</h2><p>六张均跑到自然结卡，原版攻击参数和难度公式权重没有改动。此前一批在换卡前窗口状态检查失败，已以新后台进程补跑未开始的神德，已完成的数据未改写。</p><table><tr><th>条目</th><th>完整帧数</th><th>总位移：旧 → 新</th><th>碰撞 / 余量违例 / 反应不足 / 非法移动</th></tr>{policy_rows}</table><img src="policy-comparison.png" alt="六张移植版条目的新旧自机位置随时间对比">
<p><b>回归通过不等于人类难度排序已校准。</b>神德、红色幻想乡、墨染与阿波罗的绕行减少；荷取与无双的总位移没有改善，不据此宣称所有走法已和真人一致。原版录像有真实射击与击破时间，移植版此项采用无射击的完整时限；出生点、随机种子与碰撞模型也不同，不把两者时间轴或位置硬套。此处没有给荷取降分，也没有按卡名写特例。</p>
<details><summary>全部 {count} 个符卡段及时间范围</summary><p><a href="spell-index.csv">完整索引 CSV</a> · <a href="manifest.json">版本与覆盖清单</a> · <a href="motion-audit.json">运动增量核对</a> · <a href="render-comparison.json">加速与绘制对照</a></p><table><tr><th>录像</th><th>关卡 / 原版编号</th><th>原版名称</th><th>原版帧范围</th><th>秒</th><th>最长停留帧数</th></tr>{spells}</table></details>
<p>坐标与动作数据完整归档；只在可正常绘制的采集中采用原版截图，省略主绘制实验的残留画面不作为弹场证据。本报告的轨迹图不虚构逐帧子弹场。</p></html>'''
    (out / 'report.html').write_text(content)
    print(json.dumps(dict(output=str(out), frames=total, spell_segments=count, unique_spells=unique), ensure_ascii=False))


if __name__ == '__main__':
    main()
