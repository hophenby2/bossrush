#!/usr/bin/env python3
"""兼容旧入口：在原版记录弹场上检查当前速度、a=0的控制器。

不再将记录的未来轨迹注入预测。后续自机狙仍来自原录像，
因此此入口仅作固定弹场诊断，真正闭环检查使用native_replay/live_refuge.py。
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/native_replay'))
from align_refuge import configure,run_case
from safety_horizons import SEGMENTS,load_scene


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--capture',required=True,type=Path)
    p.add_argument('--reference',type=Path,help='经核对的完整原版轨迹；省略时仅自校验选段')
    p.add_argument('--out',required=True,type=Path)
    a=p.parse_args();a.out.mkdir(parents=True,exist_ok=True)
    source=ROOT/'tools/threat_v2/refuge_kernel.cpp';library=a.out/'librefuge.dylib'
    subprocess.run(['clang++','-O3','-std=c++17','-ffp-contract=off','-DREFUGE_LIBRARY','-dynamiclib',str(source),'-lz','-o',str(library)],check=True)
    lib,ptr=configure(library)
    frames,audit=load_scene(a.capture,a.reference,10,ranges=list(SEGMENTS.values()))
    results=[]
    for key,(stage,lo,hi) in SEGMENTS.items():
        spec=dict(key=key,stage=stage,first=lo,last=hi,game=10,scene=str(a.capture))
        result=run_case(lib,ptr,frames,spec,a.out,1.)
        results.append(result)
        print(key,'实际接触',result['control']['collision_frames'],'反应不足',result['control']['late_notices'],flush=True)
    data=dict(kind='recorded_native_field_current_observation_a0_control_comparison',future_trajectory_input=False,
              acceleration_assumed=0,kernel_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),audit=audit,rows=results,
              caveat='固定原录像的后续发弹没有随新走法重新瞄准；不能视为原版闭环通关。')
    (a.out/'audit.json').write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':main()
