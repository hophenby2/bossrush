#!/usr/bin/env python3
"""把神德与红色幻想乡的同版新运行另存为本地独立HTML，不会部署站点。"""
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
    p.add_argument('--stylesheet', type=Path, required=True)
    a = p.parse_args()
    view = json.loads((a.mac_view/'view-summary.json').read_text())
    native = json.loads((a.native_run/'live-result.json').read_text())
    assert native['case']['key'] == 'shintoku', '此入口用于神德与红色幻想乡两张对照'
    assert {r['key'] for r in view['rows']} == {3000005}, '移植宿主须为红色幻想乡'
    kernel = view['base_kernel_sha256']
    assert native['kernel_sha256'] == kernel, '新记录须使用同一内核'
    assert native['native_input_mismatches'] == native['native_dead_frames'] == 0
    check = json.loads((a.native_run/'solver.refuge.json').read_text())
    assert not any(check[k] for k in ['collision_frames', 'margin_violation_frames', 'late_notices', 'illegal_motion_frames'])
    out = a.gallery/'versions'/kernel[:16]
    out.mkdir(parents=True, exist_ok=True)
    fragments = out/'fragments'
    subprocess.run([sys.executable, str(ROOT/'tools/threat_v2/build_route_collection.py'),
                    '--run-dir', str(a.mac_view), '--out-dir', str(fragments), '--frame', '1168'], check=True)
    subprocess.run([sys.executable, str(Path(__file__).with_name('build_live_view.py')),
                    str(a.native_run), '--frame', '1391', '--out', str(fragments/'shintoku-native.html')], check=True)
    style = a.stylesheet.read_text()
    rows = []
    for name, title in [('scarlet-mac', '红色幻想乡 · 移植宿主完整时限'),
                        ('shintoku-native', '神德 · 原版闭环' if native['attack_finished'] else '神德 · 原版选段诊断，尚未击破')]:
        f = out/(name+'.html')
        f.write_text(document((fragments/(name+'.html')).read_text(), title, style))
        rows.append(dict(file=f.name, title=title, bytes=f.stat().st_size,
                         sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
    manifest = dict(kernel_sha256=kernel, delivery='local_standalone_html',
                    room_penalty='max(20 / width - 1, 0)^4', width='连通截面总净宽，游戏坐标',
                    source_mac=str(a.mac_view), source_native=str(a.native_run),
                    native_attack_finished=native['attack_finished'], native_frames=native['frames'], rows=rows)
    (out/'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n')
    links=''.join('<li><a href="'+r['file']+'">'+escape(r['title'])+'</a></li>' for r in rows)
    page='<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>非线性空间惩罚走位核查</title><style>'+style+STYLE+'</style></head><body><main><h1>非线性空间惩罚 · 实际走位</h1><p>20像素起空间惩罚为0；保持路径、停留与输出代价的原有比较顺序。</p><ul>'+links+'</ul><p><a href="manifest.json">本轮运行清单</a> · <a href="../../index.html">旧版七张对照</a></p><p class="meta">物理约束通过不代表真人走法已对齐；保留实际弹场供逐帧核查。</p></main></body></html>'
    (out/'index.html').write_text(page)
    root = a.gallery/'index.html'
    text = root.read_text()
    text = re.sub(r'<section id="local-updates">.*?</section>', '', text, flags=re.S)
    notice='<section id="local-updates"><h2>本轮非线性空间惩罚</h2><p><a href="versions/'+kernel[:16]+'/index.html">查看新一轮神德、红色幻想乡</a></p><p class="meta">以下七张是旧版对照，仍保留已指出的窄缝问题。</p></section>'
    root.write_text(text.replace('<main>', '<main>'+notice, 1))
    print(out/'index.html')


if __name__ == '__main__':
    main()
