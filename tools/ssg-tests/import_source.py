#!/usr/bin/env python3
"""只读导入秋霜玉逻辑及绘制源码，记录上游和本机改动的逐文件哈希。"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def main():
    p = argparse.ArgumentParser()
    p.add_argument('source', type=Path)
    a = p.parse_args()
    source = a.source.resolve()
    out = ROOT / 'native/ssg/upstream'
    files = [source / 'LICENSE', source / 'README.md', source / 'ECLC/Eclcdef.h']
    for part in ('ssg', 'GIAN07', 'hatoyama/logic', 'hatoyama/api', 'hatoyama/engine', 'hatoyama/app', 'strings'):
        files += [f for f in (source / part).rglob('*') if f.is_file() and f.suffix.lower() in ('.h', '.hpp', '.cpp')]
    files += [source / 'tools/extract_enemy_dat.py']
    records = []
    for f in sorted(files):
        rel = f.relative_to(source)
        raw = f.read_bytes()
        dest = out / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(raw)
        records.append({'path': rel.as_posix(), 'sha256': hashlib.sha256(raw).hexdigest()})
    info = {'repository': 'https://github.com/nmlgc/ssg',
            'commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=source, text=True).strip(),
            'local_changes': subprocess.check_output(['git', 'status', '--short'], cwd=source, text=True).splitlines(),
            'files': records}
    (out.parent / 'source_manifest.json').write_text(json.dumps(info, ensure_ascii=False, indent=2) + '\n')
    print(f'导入 {len(records)} 个源码文件；原目录保持只读')

if __name__ == '__main__':
    main()
