#!/usr/bin/env python3
"""只读提取动画/预制体的实际贴图引用，登记加载合同及输入哈希。"""
from pathlib import Path
import argparse,hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--trace',type=Path,help='用关闭图集时采集的原生运行记录更新邻接权重')
args=parser.parse_args()
d=json.loads(subprocess.check_output(['luajit',str(ROOT/'tools/atlas_usage.lua')],cwd=ROOT))
d['sources']+=['tools/atlas_usage.lua','tools/generate_atlas_usage.py']
d['sources']={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in d['sources']}
d['generator']='tools/atlas_usage.lua'
(ROOT/'android/atlas_usage.json').write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n')
print('已提取',len(d['images']),'张贴图的实际使用关系，',len(d['sources']),'个证据来源')
if args.trace:
    trace=json.loads(args.trace.read_text())
    known={row['path'] for row in d['images']}
    observed={'version':1,'platform':'macOS Metal，跨作品实战路线，固定种子27319',
              'source_hashes':d['sources'],'frames':trace['frames'],
              'scenes':[row['key'] for row in trace['scenes']],
              'textures':[row for row in trace['textures'] if row['path'] in known and (row['draws']>0 or row['unsafe'])],
              'pairs':[row for row in trace['pairs'] if row[0] in known and row[1] in known and row[2]>=2]}
    (ROOT/'android/atlas_observations.json').write_text(json.dumps(observed,ensure_ascii=False,indent=2)+'\n')
    print('已记录',len(observed['textures']),'张已审核纹理的运行证据，',len(observed['pairs']),'对绘制邻接')
