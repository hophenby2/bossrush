#!/usr/bin/env python3
"""保存走位集合的原始证据；同卷优先写时复制，避免原目录被改写时损坏归档。"""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys

ROOT=Path(__file__).resolve().parents[2]


def digest(path):
    d=hashlib.sha256()
    with path.open('rb') as f:
        for data in iter(lambda:f.read(1024*1024),b''):d.update(data)
    return d.hexdigest()


def preserve(src,dst):
    dst.parent.mkdir(parents=True,exist_ok=True)
    if dst.exists():assert digest(src)==digest(dst),f'归档冲突：{dst}';return
    cloned=False
    if sys.platform=='darwin' and src.stat().st_size>=1024*1024 and src.stat().st_dev==dst.parent.stat().st_dev:
        libc=ctypes.CDLL(None,use_errno=True)
        if hasattr(libc,'clonefile'):
            libc.clonefile.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_int]
            cloned=libc.clonefile(os.fsencode(src),os.fsencode(dst),0)==0
    if not cloned:shutil.copy2(src,dst)
    assert digest(src)==digest(dst),dst


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--mac-run',type=Path,required=True)
    p.add_argument('--mac-view',type=Path,required=True);p.add_argument('--native-run',action='append',type=Path,default=[])
    p.add_argument('--out-dir',type=Path,required=True);a=p.parse_args();a.out_dir.mkdir(parents=True,exist_ok=True)
    plan=json.loads((a.mac_run/'plan.json').read_text());view=json.loads((a.mac_view/'view-summary.json').read_text())
    assert view['base_fingerprint']==plan['fingerprint']
    assert {r['key'] for r in view['rows']}=={r['key'] for r in plan['cards']}
    for row in view['rows']:
        assert row['geometry_route_valid'] and row['recording_route_equal_to_base'] and row['recording_commands_equal_to_base']
        key=row['key'];src=a.mac_run/str(row['level'])/'bossrush/User';dst=a.out_dir/'mac'/str(key)
        for f in src.glob(f'{key}.*'):preserve(f,dst/f.name)
        preserve(Path(row['scene_path']),dst/'scene.f64.gz')
    for f in [a.mac_run/'plan.json',a.mac_run/'results.json',a.mac_view/'view-summary.json',a.mac_view/'view_kernel.cpp']:
        preserve(f,a.out_dir/'mac'/f.name)
    for run in a.native_run:
        r=json.loads((run/'live-result.json').read_text());key=r['case']['key']
        assert r['kernel_sha256']==view['base_kernel_sha256'] and r['attack_finished']
        assert r['native_dead_frames']==r['native_input_mismatches']==0
        dst=a.out_dir/'native'/key
        for f in run.iterdir():
            if f.suffix in ['.json','.tsv','.cpp'] or f.name.endswith('.gz'):preserve(f,dst/f.name)
        for name in ['native-run.json','native-range-complete.json','native-initial-condition.json','native-control.tsv','native-replay.tsv','native-scene-frames.tsv','native-scene.f64.gz']:
            f=run/'native'/name
            if f.exists():preserve(f,dst/'native'/name)
        assert (dst/'native/native-scene.f64.gz').exists(),'先关闭并压缩原版弹场，再归档'
    for name in ['tools/threat_v2/refuge_kernel.cpp','tools/threat_v2/build_route_collection.py','tools/native_replay/actual_route_view.template.html','tools/native_replay/build_live_view.py','tools/native_replay/export_route_gallery.py','tools/native_replay/update_local_gallery.py','tools/native_replay/archive_route_gallery.py']:
        preserve(ROOT/name,a.out_dir/'sources'/name)
    files=[dict(path=str(p.relative_to(a.out_dir)),bytes=p.stat().st_size,sha256=digest(p)) for p in sorted(a.out_dir.rglob('*')) if p.is_file() and p.name!='manifest.json']
    manifest=dict(schema=1,kernel_sha256=view['base_kernel_sha256'],files=files,total_bytes=sum(p['bytes'] for p in files),
      storage='完成记录按内容校验；APFS同卷大文件优先写时复制，归档有独立文件身份，不依赖临时目录目录项。')
    (a.out_dir/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
    print('已归档',len(files),'个文件',manifest['total_bytes'],'字节')


if __name__=='__main__':main()
