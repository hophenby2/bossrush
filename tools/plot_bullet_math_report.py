#!/usr/bin/env python3
"""从原生诊断点集生成报告图；不重新模拟发弹或运动。"""
from __future__ import annotations

import argparse
from functools import lru_cache
import gzip
import hashlib
import json
import math
from pathlib import Path
import subprocess

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.lines import Line2D
from matplotlib.patches import Circle, Rectangle
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/bullet-math'
DATA = OUT / 'runtime-points.json.gz'
SOURCES = [
    'mod/GAME/th31.lua', 'mod/GAME/th32.lua', 'mod/GAME/th34.lua', 'mod/GAME/th35.lua',
    'mod/GAME/ports/theis/EISlib/stage/stage6/s6_boss_lunatic.lua',
    'mod/GAME/ports/theis/EISlib/bullet/bullet2.lua',
    'THlib/bullet/bullet.lua', 'THlib/bullet/visual_match.lua',
]
BLUE, ORANGE, GREEN, GREY, PINK = '#2020e0', '#efae20', '#1dcf90', '#b8b8b8', '#b52c6b'
GRAIN_ATLAS = 'THlib/bullet/img/v3_10/bullet2.png'
GRAIN_SLOTS = {BLUE:5, ORANGE:14, GREEN:9, GREY:15}
GRAIN_SOURCE = {
    'atlas': GRAIN_ATLAS,
    'registration': 'THlib/bullet/bulletStyle.lua:200',
    'name': 'grain_a', 'first_cell_xywh':[160,0,16,16],
    'row_step':16, 'color_slots':{'blue':5,'orange':14,'green':9,'gray':15},
    'game_units_per_texel':1, 'center':[8,8],
    'rotation':'atan2(dy,dx)，贴图原长轴沿+x；两端对称，不另加指向标记',
}
CONFIG = {
    'alice': ('春之京人偶 · 两个相邻拍次的平移圆', (790, 920), [(BLUE, '同拍同分支 A'), (ORANGE, '下一拍同分支 B')]),
    'hina': ('键山雏关底二非 · 同一子机的连续三拍', (280, 400), [(BLUE, '选中三拍：4.0'), (ORANGE, '选中三拍：2.75')]),
    'vampire': ('吸血鬼幻想 · 一列小玉怎样折成墙', (350, 540), [(BLUE, '首波同一初始弹列'), (ORANGE, '自机32范围内的小玉')]),
    'apollo': ('阿波罗13 · 两对近似平行的内圈弹', (560, 590), [(BLUE, '左侧一对'), (ORANGE, '右侧一对')]),
    'rising': ('Rising Game · 仅本体三条枪', (670, 840), [(BLUE, '邻近的一拍大玉'), (ORANGE, '邻近的一拍中玉'), (GREEN, '邻近的一拍粒弹')]),
    'water': ('大水魔法 · 一列环弹与一簇七颗锥形弹', (450, 650), [(BLUE, '同拍四档速度'), (ORANGE, '同拍同锥七颗')]),
}
SCOPE = {'alice':'第三段', 'hina':'子机弹', 'vampire':'小玉',
         'apollo':'内圈', 'rising':'本体弹', 'water':'环弹和粒弹'}


def read(path):
    opener = gzip.open if path.suffix == '.gz' else open
    with opener(path, 'rt', encoding='utf-8') as f:
        return json.load(f)


def import_native(paths):
    """可用后续同种子单案例导出来替换该案例；保留原生数值，不拟合轨迹。"""
    merged, base = {}, None
    for path in paths:
        data = read(path)
        assert data['schema'] == 'bullet-math-runtime-v1'
        if base is None:
            base = data
        assert data['seed'] == base['seed'] and data['columns'] == base['columns']
        merged.update({c['key']: c for c in data['cases']})
    assert set(merged) == set(CONFIG), f'缺少案例：{set(CONFIG) - set(merged)}'
    base['cases'] = [merged[k] for k in CONFIG]
    base['provenance'] = {
        'game_commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip(),
        'captured_on': '2026-12-07',
        'source_sha256': {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in SOURCES},
    }
    OUT.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(base, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode()
    DATA.write_bytes(gzip.compress(payload, mtime=0))
    return base


def primary(key, p, birth):
    kind, color = birth[p[0]][4:6]
    if key == 'alice':
        return color == 12
    if key == 'hina':
        return kind == 6 and color in (3, 7)
    if key == 'vampire':
        return kind == 3
    if key == 'apollo':
        return color == 6
    if key == 'rising':
        return kind in (10, 7, 17)
    return True


def included(key, p):
    return key != 'rising' or p[11] in (10, 7, 17)


def angle(p):
    return math.atan2(p[5], p[4])


def distance(p, station):
    return math.dist(p[2:4], station)


def relation_groups(case):
    """标出有具体共同来源的少量点；其余全部淡灰。返回每个关键帧的点ID分组。"""
    key = case['key'];birth = {b[0]:b for b in case['births']}
    snaps = {s['t']:s for s in case['snapshots']}
    times = CONFIG[key][1]
    all_rows = {p[0]:p for s in case['snapshots'] for p in s['points'] if p[4] is not False}
    fixed = None
    if key == 'alice':
        last = snaps[times[1]]['points']
        p = min((p for p in last if primary(key, p, birth)), key=lambda p:distance(p,case['station']))
        # 最接近自机的第三段圆，与晚7帧、角差18度的下一圆；同一分支随角度连续变化。
        fixed = []
        for dt in (0,7):
            members = [q[0] for q in all_rows.values() if q[1] == p[1]+dt and
                       abs(math.atan2(math.sin(angle(q)-angle(p)),math.cos(angle(q)-angle(p)))) < .4]
            fixed.append({'ids':members,'birth':p[1]+dt})
    elif key == 'apollo':
        ps = [p for p in snaps[times[0]]['points'] if primary(key,p,birth) and p[5] is not False and p[5]<-1]
        pairs = []
        for i,p in enumerate(ps):
            for q in ps[i+1:]:
                delta = abs(math.degrees(angle(p)-angle(q)))
                mean = math.degrees((angle(p)+angle(q))/2)
                if abs(delta-5.625)>.002 or abs(mean+90)>12:
                    continue
                cross = [r[2]+(-185-r[3])*r[4]/r[5] for r in (p,q)]
                width,mid = abs(cross[0]-cross[1]),sum(cross)/2
                if 3<width<20 and case['station'][0]-50<mid<case['station'][0]+50:
                    pairs.append({'ids':[p[0],q[0]],'delta_degrees':delta,'mean_degrees':mean,
                                  'section_y':-185,'section_width':width,'section_mid_x':mid})
        left = max((r for r in pairs if r['section_mid_x']<case['station'][0]-10),key=lambda r:r['section_mid_x'])
        right = min((r for r in pairs if r['section_mid_x']>case['station'][0] and not set(r['ids'])&set(left['ids'])),
                    key=lambda r:r['section_mid_x'])
        fixed = [left,right]
    results = {}
    for t in times:
        rows = [p for p in snaps[t]['points'] if included(key,p) and in_field(p)]
        if fixed:
            groups = fixed
        elif key == 'hina':
            pods = [p for p in rows if primary(key,p,birth) and p[10] and p[4] is not False]
            p = min((p for p in pods if abs(math.hypot(p[4],p[5])-4)<.02),key=lambda p:distance(p,case['station']))
            packet = [q for q in pods if q[1] in (p[1]-5,p[1],p[1]+5) and birth[q[0]][5]==birth[p[0]][5]]
            groups = [{'ids':[q[0] for q in packet if math.hypot(q[4],q[5])>3.3]},
                      {'ids':[q[0] for q in packet if math.hypot(q[4],q[5])<=3.3]}]
        elif key == 'vampire':
            # 开幕Boss固定(0,116)。先用出生点的共线关系选定最左侧母弹留下的一列。
            column = []
            for b in case['births']:
                if b[4]!=3 or b[1]>196 or math.hypot(b[2],b[3]-116)<1:
                    continue
                a = math.degrees(math.atan2(b[3]-116,b[2]))%180
                if abs(a-27)<.01:
                    column.append(b[0])
            groups = [{'ids':column,'original_ray_degrees':-153},
                      {'ids':[p[0] for p in rows if p[11]==3 and p[10] and distance(p,case['station'])<=32 and p[0] not in column]}]
        elif key == 'rising':
            groups = []
            for kind in (10,7,17):
                family = [p for p in rows if p[11]==kind and p[10]]
                nearest = min(family,key=lambda p:distance(p,case['station']))
                groups.append({'ids':[p[0] for p in rows if p[11]==kind and p[1]==nearest[1]],'birth':nearest[1],'kind':kind})
        else:  # 水魔法：按同拍与方向分组，一组四档速度，一组七颗锥形弹。
            candidates = {4:[],7:[]}
            for kind,size in (('ball_mid_c',4),('grain_b',7)):
                packets = {}
                for p in rows:
                    if p[11]==kind and p[10] and p[4] is not False and math.hypot(p[4],p[5])>.01:
                        packets.setdefault(p[1],[]).append(p)
                for born,packet in packets.items():
                    packet.sort(key=lambda p:angle(p)%(2*math.pi))
                    clusters = [[]]
                    for p in packet:
                        if clusters[-1] and math.degrees((angle(p)-angle(clusters[-1][-1]))%(2*math.pi)) > (15 if size==7 else .02):
                            clusters.append([])
                        clusters[-1].append(p)
                    if len(clusters)>1 and math.degrees((angle(clusters[0][0])-angle(clusters[-1][-1]))%(2*math.pi)) < (15 if size==7 else .02):
                        clusters[0] = clusters.pop()+clusters[0]
                    for group in clusters:
                        if len(group)==size:
                            candidates[size].append((math.dist(np.mean([p[2:4] for p in group],axis=0),case['station']),group,born))
            groups = []
            for size in (4,7):
                _,group,born = min(candidates[size],key=lambda r:r[0])
                groups.append({'ids':[p[0] for p in group],'birth':born})
        results[t] = groups
    return results


def stats(case, snap, birth):
    station = np.array(case['station'])
    all_points = [p for p in snap['points'] if included(case['key'], p) and in_field(p)]
    all_active = [p for p in all_points if p[10]]
    active = [p for p in all_active if primary(case['key'], p, birth)]
    distances = [np.linalg.norm(np.array(p[2:4]) - station) for p in active]
    all_distances = [np.linalg.norm(np.array(p[2:4]) - station) for p in all_active]
    near = sum(int(d <= 32) for d in distances)
    all_near = sum(int(d <= 32) for d in all_distances)
    return dict(field=len(all_points), focused_active=len(active), n32=near,
                density=near / (math.pi * 32**2) * 1000,
                nearest=float(min(distances)) if distances else None,
                all_n32=all_near, all_density=all_near / (math.pi * 32**2) * 1000,
                all_nearest=float(min(all_distances)) if all_distances else None)


def in_field(p):
    return -192 <= p[2] <= 192 and -224 <= p[3] <= 224


def bounds(station):
    x = max(-192, min(station[0] - 44, 192 - 88))
    y = max(-224, min(station[1] - 44, 224 - 88))
    return x, x + 88, y, y + 88


def configure_font():
    available = {f.name for f in font_manager.fontManager.ttflist}
    fonts = [f for f in ('PingFang SC', 'Arial Unicode MS', 'Hiragino Sans GB', 'Heiti TC') if f in available]
    plt.rcParams.update({'font.family': fonts + ['DejaVu Sans'], 'font.size': 10,
                         'axes.unicode_minus': False, 'axes.spines.top': False,
                         'axes.spines.right': False, 'savefig.facecolor': '#fff',
                         'axes.titleweight': 'medium'})


def field_axes(ax, window):
    ax.set(xlim=window[:2], ylim=window[2:], aspect='equal', xlabel='游戏 x', ylabel='游戏 y')
    ax.set_facecolor('#191c22')
    ax.grid(color='#30353e', linewidth=.6, zorder=0)
    if window == (-192, 192, -224, 224):
        ax.set_xticks([-192, -96, 0, 96, 192])
        ax.set_yticks([-224, -112, 0, 112, 224])


@lru_cache(maxsize=16)
def grain_cell(slot):
    # 与LoadImageGroup('grain_a', ..., 160,0,16,16,1,16,...)完全相同的裁切。
    # 直接读取原RGBA像素和原调色行，不重绘轮廓或替换亮芯。
    with Image.open(ROOT/GRAIN_ATLAS) as atlas:
        y=16*(slot-1)
        return atlas.convert('RGBA').crop((160,y,176,y+16))


@lru_cache(maxsize=4096)
def rotated_grain(slot, pixels_per_unit, degrees, opacity):
    side=16*pixels_per_unit
    sprite=grain_cell(slot).resize((side,side),Image.Resampling.BILINEAR)
    sprite=sprite.rotate(degrees,resample=Image.Resampling.BICUBIC,expand=True)
    if opacity<255:
        sprite.putalpha(sprite.getchannel('A').point(lambda a:round(a*opacity/255)))
    return sprite


def draw_grains(ax, points, selected, window, close):
    # 在坐标画布上按原16×16尺寸放置贴图；旋转使用实测位移，与游戏Render角度一致。
    ppu=8 if close else 4
    left,right,bottom,top=window
    canvas=Image.new('RGBA',(round((right-left)*ppu),round((top-bottom)*ppu)),(0,0,0,0))
    # 只将关键弹提到标注层；没有轨迹、箭头或判定框。
    visible=[p for p in points if in_field(p) and left-16<=p[2]<=right+16 and bottom-16<=p[3]<=top+16]
    visible.sort(key=lambda p:(p[0] in selected,bool(p[10])))
    for p in visible:
        moving=p[4] is not False and math.hypot(p[4],p[5])>.001
        degrees=math.degrees(angle(p)) if moving else p[8]
        important=p[0] in selected
        opacity=(255 if important else 110) if p[10] and moving else (100 if important else 55)
        slot=GRAIN_SLOTS[selected.get(p[0],GREY)]
        sprite=rotated_grain(slot,ppu,round(degrees%360,6),opacity)
        x=round((p[2]-left)*ppu-sprite.width/2)
        y=round((top-p[3])*ppu-sprite.height/2)
        canvas.alpha_composite(sprite,(x,y))
    ax.imshow(canvas,extent=(left,right,bottom,top),origin='upper',interpolation='bilinear',zorder=2)


def draw_cloud(ax, case, snap, birth, groups, close=False):
    key = case['key']
    window = bounds(case['station']) if close else (-192, 192, -224, 224)
    field_axes(ax, window)
    points = [p for p in snap['points'] if included(key, p)]
    palette = (BLUE,ORANGE,GREEN)
    selected = {i:palette[n] for n,g in enumerate(groups) for i in g['ids']}
    draw_grains(ax,points,selected,window,close)
    sx, sy = case['station']
    ax.add_patch(Circle((sx, sy), 32, fill=False, edgecolor=PINK, ls=(0, (4, 3)), lw=.9, alpha=.65, zorder=4))
    ax.scatter([sx], [sy], marker='D', s=55 if close else 34, c=PINK, edgecolors='white', linewidths=.8, zorder=6)
    if not close:
        left, right, bottom, top = bounds(case['station'])
        ax.add_patch(Rectangle((left, bottom), right-left, top-bottom, fill=False, edgecolor=PINK, lw=1, zorder=5))
        if snap['boss']:
            ax.scatter(*snap['boss'], marker='*', s=65, c='#e0e3e8', zorder=4)
        # 同拍同分支14颗：直接在实测点集上验证平移圆，不重建理想弹幕。
        if key == 'alice':
          for n,g in enumerate(groups):
            packet = [p for p in points if p[0] in g['ids']]
            if len(packet)==14:
                xy = np.array([p[2:4] for p in packet]);center = xy.mean(axis=0)
                radius = np.linalg.norm(xy-center, axis=1)
                ax.add_patch(Circle(center,radius.mean(),fill=False,color=palette[n],ls='--',lw=.7,zorder=1))
                ax.text(center[0],center[1]+58,f'{"AB"[n]}：14颗 · R=48',ha='center',color='#8888ff' if n==0 else palette[n],fontsize=9)
    if close and key=='apollo':
        for n,g in enumerate(groups):
            byid={p[0]:p for p in points}
            for m,i in enumerate(g['ids']):
                if i not in byid:continue
                p=byid[i]
                if window[0]<p[2]<window[1] and window[2]<p[3]<window[3]:
                    ax.text(p[2]+2,p[3]+5,f'{"左右"[n]}{m+1}',color='#8888ff' if n==0 else palette[n],fontsize=9,zorder=6)
    return stats(case, snap, birth)


def draw_case(case):
    key = case['key'];title, times, legend = CONFIG[key]
    birth = {b[0]: b for b in case['births']}
    snapshots = {s['t']: s for s in case['snapshots']}
    relations = relation_groups(case)
    assert set(times) <= set(snapshots), f'{key} 缺少关键帧'
    fig = plt.figure(figsize=(12, 13.6))
    grid = fig.add_gridspec(3, 2, height_ratios=(4.45, 2.8, .95), hspace=.4, wspace=.26,
                           left=.08, right=.96, top=.9, bottom=.095)
    fig.suptitle(title, fontsize=19, y=.978)
    handles = [Line2D([], [], marker='o', color=c, lw=0, label=l, markersize=5) for c, l in legend]
    handles += [Line2D([], [], marker='o', color=GREY, lw=0, label='其他弹', markersize=5),
                Line2D([], [], marker='D', color=PINK, lw=0, label='自机参考位置', markersize=5)]
    fig.legend(handles=handles, loc='upper center', bbox_to_anchor=(.5, .955), ncol=len(handles), frameon=False, fontsize=9)
    results = []
    for col, t in enumerate(times):
        snap = snapshots[t]
        ax = fig.add_subplot(grid[0, col])
        st = draw_cloud(ax, case, snap, birth, relations[t])
        ax.set_title(f'T={t} 帧（{t/60:.2f} s） · 场内 {st["field"]} 颗', pad=10, fontsize=12)
        ax = fig.add_subplot(grid[1, col])
        draw_cloud(ax, case, snap, birth, relations[t], close=True)
        distance = f'{st["all_nearest"]:.2f}' if st['all_nearest'] is not None else '—'
        ax.set_title(f'自机附近 88×88：总 N₃₂={st["all_n32"]}（{SCOPE[key]} {st["n32"]}）\n'
                     f'密度 {st["all_density"]:.2f}/千平方单位；最近弹心 {distance}', fontsize=10, pad=9)
        results.append({'t':t, 'highlight_groups':relations[t], **st})
    ax = fig.add_subplot(grid[2, :])
    samples = [(s['t'], stats(case, s, birth)) for s in case['snapshots']]
    if any(s['n32'] != s['all_n32'] for _, s in samples):
        ax.plot([t for t, _ in samples], [s['all_n32'] for _, s in samples], color='#9099a3', linewidth=1.1, label='图中全部')
    ax.plot([t for t, _ in samples], [s['n32'] for _, s in samples], color=BLUE, linewidth=1.3, label=SCOPE[key])
    for t, color in zip(times, (PINK, ORANGE)):
        n = stats(case, snapshots[t], birth)['n32']
        ax.scatter([t], [n], color=color, zorder=3)
        ax.axvline(t, color=color, lw=.8, ls='--', alpha=.6)
    ax.set(xlabel='T：自卡 init 起的宿主逻辑帧（60帧/秒）', ylabel='N₃₂', ylim=(-.4, max(s['all_n32'] for _, s in samples)+1.2))
    ax.legend(loc='upper left', frameon=False, ncol=2, fontsize=9)
    ax.grid(color='#e1e5ea', lw=.6)
    fig.text(.5, .028,
             '直接使用项目 grain_a 原贴图及原色号，长轴沿实测速度方向；静止或判定未开启的弹降低透明度。\n'
             '坐标与弹数取自运行时，贴图按16×16游戏坐标绘制。粉色虚线圆半径32，方框对应88×88近景。',
             ha='center', va='bottom', fontsize=9, color='#4b5563', linespacing=1.7)
    path = OUT / 'figures' / f'{key}.png'
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path, dpi=170)
    plt.close(fig)
    measured = {}
    if key=='alice':
        measured['circles']=[]
        for g in relations[times[0]]:
            packet=[p for p in snapshots[times[0]]['points'] if p[0] in g['ids']]
            assert len(packet)==14
            xy=np.array([p[2:4] for p in packet]);center=xy.mean(0);radius=np.linalg.norm(xy-center,axis=1)
            error=float(np.max(abs(radius-48)))
            assert error<.001
            measured['circles'].append({'center':center.tolist(),'radius_mean':float(radius.mean()),'max_radius_error':error})
    if key=='apollo':
        measured['normal_gaps']=[]
        for g in relations[times[0]]:
            a=math.radians(g['mean_degrees']);normal=np.array([-math.sin(a),math.cos(a)])
            gaps=[]
            for t in times:
                byid={p[0]:p for p in snapshots[t]['points']};p,q=[byid[i] for i in g['ids']]
                gaps.append(float(normal@(np.array(q[2:4])-p[2:4])))
            measured['normal_gaps'].append(gaps)
    if key=='water':
        a,b=[relations[t][1]['ids'] for t in times]
        assert a==b and len(a)==7
        xy=[]
        for t in times:
            byid={p[0]:p for p in snapshots[t]['points']}
            points=np.array([byid[i][2:4] for i in a]);xy.append(points-points.mean(0))
        scale=float(np.sum(xy[0]*xy[1])/np.sum(xy[0]**2))
        residual=float(np.max(np.linalg.norm(xy[1]-scale*xy[0],axis=1)))
        assert residual<.01
        measured['seven_point_scale']=scale;measured['seven_point_max_residual']=residual
    if key in ('apollo','water'):
        t=times[1]
        detail,ax=plt.subplots(figsize=(7,6.9))
        detail.subplots_adjust(left=.14,right=.95,bottom=.15,top=.88)
        draw_cloud(ax,case,snapshots[t],birth,relations[t],close=True)
        label='两对近似平行弹' if key=='apollo' else '同一簇七颗粒弹'
        detail.suptitle(f'{label} · T={t}\ngrain_a 原贴图按速度方向旋转，粉色为自机',fontsize=14,y=.97)
        detail.text(.5,.035,'彩色标记对应同一组ID；灰色保留周围实际弹幕。\n直接裁切项目 grain_a 贴图，原比例、原色号。',ha='center',fontsize=10)
        detail.savefig(OUT/'figures'/f'{key}-detail.png',dpi=170)
        plt.close(detail)
    return {'key':key, 'title':title, 'station':case['station'], 'snapshots':results, 'measurements':measured,
            'metric_scope':{'alice':'第三段', 'hina':'两侧子机弹', 'vampire':'所有小玉（含待激活但已有判定的小玉）',
                            'apollo':'内圈', 'rising':'本体三条枪', 'water':'环弹及锥形粒弹'}[key]}


def validate(data):
    for case in data['cases']:
        ids = {b[0] for b in case['births']}
        assert ids and len(ids) == len(case['births'])
        for snap in case['snapshots']:
            seen = set()
            for p in snap['points']:
                assert len(p) == len(data['columns']) and p[0] in ids and p[0] not in seen
                seen.add(p[0])
                assert p[1] <= snap['t'] and all(math.isfinite(p[i]) for i in (2, 3, 6, 7, 8))
                assert p[4] is False or all(math.isfinite(p[i]) for i in (4, 5))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--import-native', nargs='+', type=Path)
    args = parser.parse_args()
    data = import_native(args.import_native) if args.import_native else read(DATA)
    validate(data);configure_font()
    summaries = [draw_case(case) for case in data['cases']]
    (OUT / 'figure-metrics.json').write_text(json.dumps(summaries, ensure_ascii=False, indent=2)+'\n')
    (OUT / 'sprite-source.json').write_text(json.dumps({**GRAIN_SOURCE,
        'atlas_sha256':hashlib.sha256((ROOT/GRAIN_ATLAS).read_bytes()).hexdigest()},ensure_ascii=False,indent=2)+'\n')
    for row in summaries:
        print(row['key'], row['snapshots'])


if __name__ == '__main__':
    main()
