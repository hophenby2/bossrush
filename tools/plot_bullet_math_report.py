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
from PIL import Image, ImageChops, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/bullet-math'
DATA = OUT / 'runtime-points.json.gz'
SOURCES = [
    'mod/GAME/th31.lua', 'mod/GAME/th32.lua', 'mod/GAME/th34.lua', 'mod/GAME/th35.lua',
    'mod/GAME/ports/theis/EISlib/stage/stage6/s6_boss_lunatic.lua',
    'mod/GAME/ports/theis/EISlib/bullet/bullet2.lua',
    'THlib/bullet/bullet.lua', 'THlib/bullet/visual_match.lua',
    'THlib/anm/original.lua', 'mod/GAME/th41.lua',
    'mod/GAME/ports/theis/EISlib/bullet/bullet_define_normal.lua',
    'macos/lua/math_report_export.lua',
]
BLUE, ORANGE, GREEN, GREY, PINK = '#557aff', '#efae20', '#1dcf90', '#b8b8b8', '#b52c6b'
IMAGE_CATALOG=[]
CONFIG = {
    'alice': ('春之京人偶 · 两个相邻拍次的平移圆', (790, 920), [(BLUE, '同拍同分支 A'), (ORANGE, '下一拍同分支 B')]),
    'hina': ('键山雏关底二非 · 移动发射源如何构建疏密区', (280,300), [(BLUE, '子机B的三颗慢弹'), (ORANGE, '子机A的快慢弹')]),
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
    merged, base, images, image_keys = {}, None, [], {}
    for path in paths:
        data = read(path)
        assert data['schema'] == 'bullet-math-runtime-v2'
        if base is None:
            base = data
        assert data['seed'] == base['seed'] and data['columns'] == base['columns']
        remap={}
        for i,image in enumerate(data['images'],1):
            key=(image['path'],*image['rect'])
            if key not in image_keys:
                images.append(image);image_keys[key]=len(images)
            remap[i]=image_keys[key]
        for case in data['cases']:
            for snap in case['snapshots']:
                for v in snap['visuals'].values():
                    if v:v[0]=remap[v[0]]
            merged[case['key']]=case
    assert set(merged) == set(CONFIG), f'缺少案例：{set(CONFIG) - set(merged)}'
    base['cases'] = [merged[k] for k in CONFIG]
    base['images']=images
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


@lru_cache(maxsize=256)
def original_cell(image_id):
    entry=IMAGE_CATALOG[image_id-1]
    x,y,w,h=entry['rect']
    with Image.open(ROOT/entry['path']) as atlas:
        assert x>=0 and y>=0 and x+w<=atlas.width and y+h<=atlas.height,entry
        return atlas.convert('RGBA').crop((x,y,x+w,y+h))


@lru_cache(maxsize=4096)
def original_sprite(image_id,ppu,sx,sy,degrees,opacity,tint,mark):
    source=original_cell(image_id)
    rgba=np.array(source).astype(float)
    rgba[:,:,:3]*=np.array(tint)/255
    if mark:
        # 仅调整有色部分的色相；保留原亮度、饱和度、白芯和透明轮廓。
        high=rgba[:,:,:3].max(axis=2,keepdims=True);low=rgba[:,:,:3].min(axis=2,keepdims=True)
        rgb=np.array(matplotlib.colors.to_rgb(mark));rgb=(rgb-rgb.min())/(rgb.max()-rgb.min())
        rgba[:,:,:3]=low+(high-low)*rgb
    else:
        luminance=rgba[:,:,:3]@np.array([.299,.587,.114])
        rgba[:,:,:3]=luminance[:,:,None]
    rgba[:,:,3]*=opacity/255
    sprite=Image.fromarray(np.uint8(np.clip(rgba,0,255)))
    if sx<0:sprite=ImageOps.mirror(sprite)
    if sy<0:sprite=ImageOps.flip(sprite)
    size=(max(1,round(source.width*abs(sx)*ppu)),max(1,round(source.height*abs(sy)*ppu)))
    sprite=sprite.resize(size,Image.Resampling.BILINEAR)
    return sprite.rotate(degrees,resample=Image.Resampling.BICUBIC,expand=True)


def draw_originals(ax, points, visuals, selected, window, close):
    # 原始ANM/源工程贴图、逐帧缩放及转角；不以速度方向替代原作的显示角。
    ppu=8 if close else 4
    left,right,bottom,top=window
    canvas=Image.new('RGBA',(round((right-left)*ppu),round((top-bottom)*ppu)),(25,28,34,255))
    visible=[p for p in points if in_field(p) and left-64<=p[2]<=right+64 and bottom-64<=p[3]<=top+64 and visuals.get(str(p[0]))]
    visible.sort(key=lambda p:visuals[str(p[0])][10] if len(visuals[str(p[0])])>10 else 0)
    for p in visible:
        v=visuals[str(p[0])]
        important=p[0] in selected
        opacity=max(0,min(255,round(v[6]*(1 if important else .65)*(1 if p[10] else .3))))
        if not opacity:continue
        sprite=original_sprite(v[0],ppu,v[4],v[5],round(v[3]%360,6),opacity,tuple(v[7:10]),selected.get(p[0]))
        x=round((v[1]-left)*ppu-sprite.width/2)
        y=round((top-v[2])*ppu-sprite.height/2)
        if v[11]=='mul+add':
            # 与运行时相同的src-alpha加法；先裁到场景，避免贴图出界。
            x0,y0,x1,y1=max(0,x),max(0,y),min(canvas.width,x+sprite.width),min(canvas.height,y+sprite.height)
            if x0<x1 and y0<y1:
                src=sprite.crop((x0-x,y0-y,x1-x,y1-y))
                premultiplied=ImageChops.multiply(src.convert('RGB'),Image.merge('RGB',(src.getchannel('A'),)*3))
                dst=canvas.crop((x0,y0,x1,y1)).convert('RGB')
                canvas.paste(ImageChops.add(dst,premultiplied),(x0,y0))
        else:
            assert v[11]=='',v[11]
            canvas.alpha_composite(sprite,(x,y))
    ax.imshow(canvas,extent=(left,right,bottom,top),origin='upper',interpolation='bilinear',zorder=2)


def draw_cloud(ax, case, snap, birth, groups, close=False):
    key = case['key']
    window = bounds(case['station']) if close else (-192, 192, -224, 224)
    field_axes(ax, window)
    points = [p for p in snap['points'] if included(key, p)]
    palette = (BLUE,ORANGE,GREEN)
    selected = {i:palette[n] for n,g in enumerate(groups) for i in g['ids']}
    draw_originals(ax,points,snap['visuals'],selected,window,close)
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
             '各弹型使用其原作实际贴图、逐帧缩放与转角；只给关键弹组着色，其他弹去色。\n'
             '坐标与弹数取自运行时。粉色虚线圆半径32，方框对应88×88近景；出场弹降低透明度。',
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
        detail.suptitle(f'{label} · T={t}\n保留各弹型原贴图，粉色为自机',fontsize=14,y=.97)
        detail.text(.5,.035,'彩色标记对应同一组ID；灰色保留周围实际弹幕。\n贴图、缩放与转角取自实际运行时。',ha='center',fontsize=10)
        detail.savefig(OUT/'figures'/f'{key}-detail.png',dpi=170)
        plt.close(detail)
    return {'key':key, 'title':title, 'station':case['station'], 'snapshots':results, 'measurements':measured,
            'metric_scope':{'alice':'第三段', 'hina':'两侧子机弹', 'vampire':'所有小玉（含待激活但已有判定的小玉）',
                            'apollo':'内圈', 'rising':'本体三条枪', 'water':'环弹及锥形粒弹'}[key]}


def hina_groups(case):
    """由源、出生拍、终速与七向分支选点；不按当前画面距离重新挑组。"""
    targets=[('B1','6:',182,2.75,-4*math.pi/7),('B2','6:',197,2.75,-2*math.pi/7),
             ('B3','6:',212,2.75,0),('A1','2:',182,2.75,4*math.pi/7),
             ('A2','2:',202,4,6*math.pi/7)]
    rows=[]
    for label,source,t,v,beta in targets:
        matches=[]
        for i,e in case['emissions'].items():
            a=math.atan2(e['vy'],e['vx'])
            delta=math.atan2(math.sin(a-e['phase']-beta),math.cos(a-e['phase']-beta))
            if e['emitter'].startswith(source) and e['t']==t and abs(math.hypot(e['vx'],e['vy'])-v)<1e-5 and abs(delta)<1e-5:
                matches.append((i,e,a))
        assert len(matches)==1,(label,matches)
        i,e,a=matches[0]
        rows.append(dict(label=label,id=int(i),speed=v,beta_degrees=math.degrees(beta),
                         direction_degrees=math.degrees(a),**e))
    return rows


def draw_hina_density(case):
    snapshots={s['t']:s for s in case['snapshots']}
    birth={b[0]:b for b in case['births']}
    groups=hina_groups(case)
    selected={g['id']:BLUE if g['label'][0]=='B' else ORANGE for g in groups}
    t=280;snap=snapshots[t]
    byid={p[0]:p for p in snap['points']}
    active=[p for p in snap['points'] if in_field(p) and p[10] and primary('hina',p,birth)]
    centers={'D':(-12,-176),'G':(24,-176)};radius=18
    counts={name:sum(math.dist(p[2:4],c)<=radius for p in active) for name,c in centers.items()}
    assert counts=={'D':5,'G':0},counts
    assert {p[0] for p in active if math.dist(p[2:4],centers['D'])<=radius}==set(selected)
    errors=[]
    for g in groups:
        p=byid[g['id']]
        unit=np.array([g['vx'],g['vy']])/g['speed']
        predicted=np.array([g['x'],g['y']])+(42.5+g['speed']*(t-g['t']-6))*unit
        errors.append(float(np.linalg.norm(predicted-p[2:4])))
        g['position_t280']=p[2:4]
    assert max(errors)<.005,errors
    pairs=[]
    for first,second in zip(groups[:2],groups[1:3]):
        u1=np.array([first['vx'],first['vy']])/first['speed']
        u2=np.array([second['vx'],second['vy']])/second['speed']
        de=np.array([second['x']-first['x'],second['y']-first['y']])
        turn=(42.5+first['speed']*(t-first['t']-6))*(u2-u1)
        age=-(second['t']-first['t'])*np.array([second['vx'],second['vy']])
        measured=np.array(second['position_t280'])-first['position_t280']
        assert np.linalg.norm(de+turn+age-measured)<.005
        pairs.append(dict(pair=first['label']+'→'+second['label'],source_delta=de.tolist(),
                          turn_delta=turn.tolist(),age_delta=age.tolist(),position_delta=measured.tolist(),
                          direction_delta=second['direction_degrees']-first['direction_degrees']))

    def station(ax):
        ax.scatter(*case['station'],marker='D',s=42,c=PINK,edgecolors='white',linewidths=.8,zorder=8)

    def labels(ax,snapshot):
        rows={p[0]:p for p in snapshot['points']}
        offsets={'B1':(-4,-7),'B2':(3,-8),'B3':(3,7),'A1':(3,6),'A2':(-5,8)}
        for g in groups:
            if g['id'] not in rows:continue
            p=rows[g['id']]
            if not in_field(p):continue
            dx,dy=offsets[g['label']]
            ax.text(p[2]+dx,p[3]+dy,g['label'],color=selected[g['id']],fontsize=10,
                    ha='right' if dx<0 else 'left',va='center',zorder=8)

    fig=plt.figure(figsize=(12,12.8))
    grid=fig.add_gridspec(2,2,height_ratios=(1.07,1),left=.075,right=.965,bottom=.115,top=.88,
                          hspace=.32,wspace=.29)
    fig.suptitle('键山雏关底二非 · 疏密区从哪里来',fontsize=20,y=.98)
    handles=[Line2D([],[],marker='s',lw=0,color=c,label=l,markersize=6)
             for c,l in CONFIG['hina'][2]]
    handles += [Line2D([],[],marker='s',lw=0,color=GREY,label='其余原版方弹',markersize=6),
                Line2D([],[],marker='D',lw=0,color=PINK,label='自机参考位置',markersize=5)]
    fig.legend(handles=handles,loc='upper center',bbox_to_anchor=(.5,.952),ncol=4,frameon=False,fontsize=10)

    ax=fig.add_subplot(grid[0,0]);window=(-192,192,-224,224)
    field_axes(ax,window)
    draw_originals(ax,snap['points'],snap['visuals'],selected,window,False)
    station(ax)
    ax.scatter(0,112,marker='*',s=65,c='white',zorder=5)
    ax.add_patch(Rectangle((-48,-224),96,96,fill=False,edgecolor=PINK,lw=1.1,zorder=5))
    ax.set_title('① T280：同一时刻的完整方弹排布',fontsize=12,pad=10)

    ax=fig.add_subplot(grid[0,1]);field_axes(ax,(-88,88,20,204))
    # 只画与选中子弹直接对应的源点历史，避免满屏轨迹线。
    for prefix,c in [('2:',ORANGE),('6:',BLUE)]:
        path=[e for f in case['emitters'] if 182<=f['t']<=212 for e in f['points'] if e['id'].startswith(prefix)]
        ax.plot([e['x'] for e in path],[e['y'] for e in path],c=c,lw=1.2,alpha=.65)
    ax.scatter(0,112,marker='*',s=65,c='white',zorder=6)
    ax.text(4,116,'公转中心',color='#d4d8df',fontsize=9)
    offsets={'B1':(-5,12),'B2':(9,9),'B3':(9,-8),'A1':(-3,-12),'A2':(-4,11)}
    for g in groups:
        c=selected[g['id']];x,y=g['x'],g['y']
        ax.scatter(x,y,s=28,facecolors='#191c22',edgecolors=c,linewidths=1.3,zorder=5)
        u=np.array([g['vx'],g['vy']])/g['speed']
        ax.annotate('',xy=np.array([x,y])+u*23,xytext=(x,y),
                    arrowprops=dict(arrowstyle='->',color=c,lw=1.2),zorder=4)
        dx,dy=offsets[g['label']]
        ax.text(x+dx,y+dy,f'{g["label"]} · T{g["t"]}',color=c,fontsize=9,
                ha='right' if dx<0 else 'left',zorder=6)
    ax.set_title('② 五颗弹的源点：圆弧是子机运动\n短箭头为发弹方向',fontsize=12,pad=10)
    ax.text(.5,.97,'B每隔15帧转−45°；换一条七向分支+51.43°\n三颗出射方向最终仅相差+6.43°',
            transform=ax.transAxes,ha='center',va='top',fontsize=9,color='#e2e4e8',linespacing=1.6)

    ax=fig.add_subplot(grid[1,0]);window=(-48,48,-224,-128)
    field_axes(ax,window);draw_originals(ax,snap['points'],snap['visuals'],selected,window,True)
    labels(ax,snap);station(ax)
    for name,center in centers.items():
        ax.add_patch(Circle(center,radius,fill=False,edgecolor='#d9dde3',lw=.9,ls='--',zorder=4))
        ax.text(center[0],center[1]-25,f'{name}：{counts[name]}颗',ha='center',color='white',fontsize=10,zorder=8)
    ax.set_xticks([-48,-24,0,24,48]);ax.set_yticks([-224,-200,-176,-152,-128])
    ax.set_title('③ T280近景：等大邻域，一边挤入5颗，一边为0\n两圆半径均为18，计子机弹心',fontsize=12,pad=10)

    ax=fig.add_subplot(grid[1,1]);profiles=[]
    for tt,color,style in [(280,'#273140','-'),(300,'#9ca5b0','--')]:
        points=[p for p in snapshots[tt]['points'] if in_field(p) and p[10] and primary('hina',p,birth)]
        xs=list(range(-80,81));ns=[sum(math.dist(p[2:4],(x,-176))<=radius for p in points) for x in xs]
        profiles.append(dict(t=tt,x=xs,n18=ns))
        ax.plot(xs,ns,c=color,ls=style,lw=1.3,label=f'T{tt}')
    for name,(x,y) in centers.items():
        ax.scatter(x,counts[name],color='#273140',s=30,zorder=5)
        ax.annotate(name,(x,counts[name]),xytext=(0,8),textcoords='offset points',ha='center',fontsize=11)
    ax.axvline(0,c=PINK,lw=.9,ls=':',label='自机x=0')
    ax.set(xlim=(-80,80),ylim=(-.4,7.3),xlabel='采样圆心x（固定y=−176）',ylabel='N₁₈：半径18内的子机弹心数')
    ax.set_title('④ 沿板底横向扫描：密带和空隙交替\n20帧后分布改变，当前空隙不等于固定安定点',fontsize=12,pad=10)
    ax.set_yticks(range(8));ax.grid(color='#e1e5ea',lw=.6)
    ax.legend(loc='upper left',frameon=False,fontsize=9)
    fig.text(.5,.035,'所有子弹保留实际square原贴图、尺寸与ANM转角；只给五颗关键弹着色。\n'
             '①③是同一时刻；②回溯同五颗弹的出生点。源点移动、方向差与弹龄差共同决定疏密。',
             ha='center',fontsize=10,color='#4b5563',linespacing=1.8)
    (OUT/'figures').mkdir(parents=True,exist_ok=True)
    fig.savefig(OUT/'figures/hina.png',dpi=170);plt.close(fig)

    fig,axes=plt.subplots(1,3,figsize=(13.2,7.9))
    fig.subplots_adjust(left=.065,right=.985,bottom=.17,top=.84,wspace=.25)
    fig.suptitle('同五颗方弹的抵达过程 · 分组全程不变',fontsize=19,y=.97)
    fig.legend(handles=handles,loc='upper center',bbox_to_anchor=(.5,.93),ncol=4,frameon=False,fontsize=10)
    for ax,tt in zip(axes,(260,280,300)):
        window=(-64,64,-224,-64);field_axes(ax,window)
        draw_originals(ax,snapshots[tt]['points'],snapshots[tt]['visuals'],selected,window,True)
        labels(ax,snapshots[tt]);station(ax)
        ax.set_title(f'T{tt} · {tt/60:.2f}s',fontsize=13,pad=10)
        ax.set_xticks([-64,-32,0,32,64]);ax.set_yticks([-224,-184,-144,-104,-64])
    fig.text(.5,.045,'B1—B3：不同出生点、相隔三拍、近似同向；A2虽晚出生20帧，但速度4.0，进入A1（2.75）的邻域。\n'
             'T280五颗同时到达板底附近，T300部分已经出屏。灰色仍是各时刻周围真实的方弹。',
             ha='center',fontsize=11,color='#4b5563',linespacing=1.7)
    fig.savefig(OUT/'figures/hina-motion.png',dpi=170);plt.close(fig)
    return dict(key='hina',title=CONFIG['hina'][0],station=case['station'],
                snapshots=[dict(t=tt,**stats(case,snapshots[tt],birth)) for tt in (260,280,300)],
                metric_scope='已开启判定的两侧子机方弹；D/G及剖面计半径18内弹心',
                measurements=dict(groups=groups,density_disks={k:dict(center=v,radius=radius,count=counts[k]) for k,v in centers.items()},
                                  pair_differences=pairs,mature_model_max_error=max(errors),profiles=profiles))


def validate(data):
    assert data['schema']=='bullet-math-runtime-v2'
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
                visual=snap['visuals'][str(p[0])]
                if visual:
                    assert len(visual)==12 and 1<=visual[0]<=len(data['images'])
                    assert all(math.isfinite(v) for v in visual[:11])
                    original_cell(visual[0])


def main():
    global IMAGE_CATALOG
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--import-native', nargs='+', type=Path)
    args = parser.parse_args()
    data = import_native(args.import_native) if args.import_native else read(DATA)
    IMAGE_CATALOG=data['images']
    validate(data);configure_font()
    summaries = [draw_hina_density(case) if case['key']=='hina' else draw_case(case) for case in data['cases']]
    (OUT / 'figure-metrics.json').write_text(json.dumps(summaries, ensure_ascii=False, indent=2)+'\n')
    (OUT / 'sprite-source.json').write_text(json.dumps({'policy':'各弹型实际原作贴图，运行时ANM缩放、角度、图层；仅关键弹调色，其余去色',
        'images':IMAGE_CATALOG,'atlas_sha256':{p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in sorted({i['path'] for i in IMAGE_CATALOG})}},ensure_ascii=False,indent=2)+'\n')
    for row in summaries:
        print(row['key'], row['snapshots'])


if __name__ == '__main__':
    main()
