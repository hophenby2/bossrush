#!/usr/bin/env python3
"""把同版样例与原版闭环另存为本地独立HTML，不部署站点。"""
import argparse
import hashlib
from html import escape
import json
from pathlib import Path
import re
import subprocess
import sys

from export_route_gallery import document, STYLE

ROOT = Path(__file__).resolve().parents[2]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--gallery', type=Path, required=True)
    p.add_argument('--mac-view', type=Path, required=True)
    p.add_argument('--native-run', type=Path, required=True)
    p.add_argument('--native-extra',type=Path,action='append',default=[])
    p.add_argument('--stylesheet', type=Path, required=True)
    p.add_argument('--mac-frame',type=int,help='移植宿主页初始显示帧，不改变实际路线')
    a = p.parse_args()
    view = json.loads((a.mac_view/'view-summary.json').read_text())
    native = json.loads((a.native_run/'live-result.json').read_text())
    assert native['case']['key'] == 'shintoku', '此入口用于神德与红色幻想乡两张对照'
    assert 3000005 in {r['key'] for r in view['rows']}, '移植宿主须包含红色幻想乡'
    kernel = view['base_kernel_sha256']
    angles={r.get('direction_error_degrees',0) for r in view['rows']}
    formulas={r.get('region_area_penalty','max(400/max(A,1)-1,0)^2') for r in view['rows']}
    assert len(formulas)==1,'不能混用不同面积代价公式'
    formula=formulas.pop()
    weights={r.get('region_space_weight',3) for r in view['rows']}
    powers={r.get('region_area_power',2) for r in view['rows']}
    measures={r.get('region_area_measure','local_connected_flood_v1') for r in view['rows']}
    assert len(angles)==len(weights)==len(powers)==len(measures)==1,'不能混用不同空间或方向误差参数'
    angle=angles.pop();space_weight=weights.pop();area_power=powers.pop();area_measure=measures.pop()
    assert native['kernel_sha256'] == kernel, '新记录须使用同一内核'
    assert native['native_input_mismatches'] == native['native_dead_frames'] == 0
    check = json.loads((a.native_run/'solver.refuge.json').read_text())
    assert not any(check[k] for k in ['collision_frames', 'margin_violation_frames', 'late_notices', 'illegal_motion_frames'])
    assert check.get('direction_error_degrees',0)==angle and check.get('region_space_weight',3)==space_weight
    assert check.get('region_area_power',2)==area_power
    assert check.get('region_area_penalty','max(400/max(A,1)-1,0)^2')==formula
    assert check.get('region_area_measure','local_connected_flood_v1')==area_measure
    identity=hashlib.sha256((a.mac_view/'view-summary.json').read_bytes()+(a.native_run/'live-result.json').read_bytes())
    for folder in a.native_extra:
        identity.update((folder/'live-result.json').read_bytes())
    delivery_hash=identity.hexdigest()
    out = a.gallery/'versions'/kernel[:16]
    if (out/'manifest.json').exists() and json.loads((out/'manifest.json').read_text()).get('delivery_sha256')!=delivery_hash:
        out=out.with_name(kernel[:16]+'-'+delivery_hash[:8])
    if (out/'manifest.json').exists():
        assert json.loads((out/'manifest.json').read_text())['delivery_sha256']==delivery_hash,'不能覆盖另一轮实际运行'
    out.mkdir(parents=True, exist_ok=True)
    fragments = out/'fragments'
    build=[sys.executable, str(ROOT/'tools/threat_v2/build_route_collection.py'),
           '--run-dir', str(a.mac_view), '--out-dir', str(fragments)]
    if a.mac_frame is not None:build+=['--frame',str(a.mac_frame)]
    subprocess.run(build,check=True)
    subprocess.run([sys.executable, str(Path(__file__).with_name('build_live_view.py')),
                    str(a.native_run), '--frame', '2130', '--out', str(fragments/'shintoku-native.html')], check=True)
    style = a.stylesheet.read_text()
    rows = []
    mac=json.loads((fragments/'mac-manifest.json').read_text())
    entries=[(r['slug']+'-mac',r['name']+' · 移植宿主完整时限') for r in mac['rows']]
    entries.append(('shintoku-native', '神德 · 原版闭环' if native['attack_finished'] else '神德 · 原版选段诊断，尚未击破'))
    extra_runs=[]
    for folder in a.native_extra:
        run=json.loads((folder/'live-result.json').read_text());key=run['case']['key']
        assert key in ['musou','nitori'] and run['kernel_sha256']==kernel and run['attack_finished']
        assert run['native_input_mismatches']==run['native_dead_frames']==0
        checked=json.loads((folder/'solver.refuge.json').read_text())
        assert not any(checked[k] for k in ['collision_frames','margin_violation_frames','late_notices','illegal_motion_frames'])
        assert checked.get('direction_error_degrees',0)==angle and checked.get('region_space_weight',3)==space_weight
        assert checked.get('region_area_power',2)==area_power
        assert checked.get('region_area_penalty','max(400/max(A,1)-1,0)^2')==formula
        assert checked.get('region_area_measure','local_connected_flood_v1')==area_measure
        name=key+'-native';title={'musou':'无双风神','nitori':'荷取一非'}[key]+' · 原版闭环'
        subprocess.run([sys.executable,str(Path(__file__).with_name('build_live_view.py')),str(folder),'--out',str(fragments/(name+'.html'))],check=True)
        entries.append((name,title));extra_runs.append(dict(key=key,source=str(folder),frames=run['frames'],initial_position=run.get('initial_position')))
    for name, title in entries:
        f = out/(name+'.html')
        f.write_text(document((fragments/(name+'.html')).read_text(), title, style))
        rows.append(dict(file=f.name, title=title, bytes=f.stat().st_size,
                         sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
    manifest = dict(kernel_sha256=kernel, delivery_sha256=delivery_hash,delivery='local_standalone_html',
                    selection='weighted_2d_safety_regions', area_penalty=formula,
                    area_units='游戏坐标平方；400对应20×20', prediction='已见弹体当前速度与方向；a=0',
                    direction_error_degrees=angle,region_space_weight=space_weight,
                    region_area_power=area_power,region_area_measure=area_measure,
                    source_mac=str(a.mac_view), source_native=str(a.native_run),
                    native_attack_finished=native['attack_finished'], native_frames=native['frames'], rows=rows)
    manifest['additional_native_runs']=extra_runs
    manifest['scores']=sorted(mac['rows'],key=lambda r:r['score'],reverse=True)
    (out/'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n')
    links=''.join('<li><a href="'+r['file']+'">'+escape(r['title'])+'</a></li>' for r in rows)
    score_rows=[]
    for row in manifest['scores']:
        peaks=row['operation_peaks']
        one=peaks['60']
        two=peaks['120']
        score_rows.append('<tr><td><a href="'+escape(row['slug'])+'-mac.html">'+escape(row['name'])+'</a></td><td>'+format(one['score'],'.2f')+'</td><td>'+format(two['score'],'.2f')+'</td><td>'+str(row['confirmed_switches'])+'</td></tr>')
    scores='<h2>七张完整时限评分</h2><p>主评分使用峰值2秒窗口；原版闭环选段用于核对走法，不混入这张完整时限排名。</p><table><thead><tr><th>卡片</th><th>峰值1秒</th><th>峰值2秒</th><th>必要操作</th></tr></thead><tbody>'+''.join(score_rows)+'</tbody></table>'
    page='<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>候选安全区综合代价</title><style>'+style+STYLE+'</style></head><body><main><h1>候选安全区 · 综合代价</h1><p>候选为二维连通区域。面积、修正空间、换位路径、路程、运动帧数、操作次数、停留与输出一起加权；没有逐级优先比较。黄、绿、蓝分别为15、60、120帧预测自由区，来自同次运行。</p><ul>'+links+'</ul>'+scores+'<p><a href="manifest.json">本轮运行清单</a> · <a href="../../index.html">全部记录入口</a></p></main></body></html>'
    (out/'index.html').write_text(page)
    root = a.gallery/'index.html'
    text = root.read_text()
    text = re.sub(r'<section id="local-updates">.*?</section>', '', text, flags=re.S)
    for name,_ in entries:
        text=re.sub(r'href="(?:versions/[^/]+/)?'+name+r'\.html"', 'href="versions/'+out.name+'/'+name+'.html"', text)
    notice='<section id="local-updates"><h2>候选安全区综合代价</h2><p><a href="versions/'+out.name+'/index.html">本轮全部记录与分级安全区</a></p><p class="meta">本轮索引内均为同版数据；下表的其他原版对照仍保留旧内核，旧记录未冒充本轮重跑。</p></section>'
    root.write_text(text.replace('<main>', '<main>'+notice, 1))
    print(out/'index.html')


if __name__ == '__main__':
    main()
