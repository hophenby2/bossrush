#!/usr/bin/env python3
"""核对全目录采样覆盖与原始文件；不生成威胁分或补默认尺寸。"""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from capture_audit import ROOT, audit, source_fingerprint
from capture_reuse import SUFFIXES, approved_fingerprint, digest, load_certificate


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--compatibility-file', type=Path, help='仅认可明确限定变更与逐文件哈希的旧版本记录')
    parser.add_argument('--workers', type=int, default=6)
    parser.add_argument('--audit-cache', type=Path, help='只复用原始文件哈希完全相同的独立审计结果')
    args = parser.parse_args()
    expected_data = json.loads((ROOT / 'tools/threat_v2/all_cards_20261207.json').read_text())
    expected = {r['key']: r for r in expected_data['rows']}
    fp = source_fingerprint()
    certificate = load_certificate(args.compatibility_file, fp) if args.compatibility_file else None
    cache = {}
    if args.audit_cache and args.audit_cache.exists():
        saved = json.loads(args.audit_cache.read_text())
        if saved['fingerprint'] == fp:
            cache = saved['records']
    verified = {}
    def inspect(p):
        meta = json.loads(p.read_text())
        original = approved_fingerprint(p.parent, meta, fp, certificate)
        key = str(meta['spec']['key'])
        signatures = (certificate['records'][key]['sha256'] if original != fp else
                      {s: digest(p.parent / f'{key}.{s}') for s in SUFFIXES})
        previous = cache.get(key)
        row = (previous['row'] if previous and previous['sha256'] == signatures and
               previous['row']['capture_fingerprint'] == original and previous['row']['integrity_passed']
               else audit(p.parent, meta, original))
        row['capture_fingerprint'] = original
        row['spec'] = meta['spec']; row['objects'] = meta['objects']; row['shapes'] = meta['shapes']
        row['issues'] = meta['issues']; row['ended'] = meta['ended']
        row['host_frames'] = meta['host_frames']; row['source_ticks'] = meta['sourceTicks']
        verified[key] = {'sha256': signatures, 'row': row}
        return row
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        rows = list(pool.map(inspect, sorted(args.run_dir.glob('*/bossrush/User/*.capture.json'))))
    actual = {r['key'] for r in rows}
    missing = sorted(expected.keys() - actual); extra = sorted(actual - expected.keys())
    failed = [r['key'] for r in rows if not r['integrity_passed']]
    no_attack = [r['key'] for r in rows if r['first_active_bullet'] is None]
    result = {'fingerprint': fp, 'expected': len(expected), 'captured': len(rows),
              'missing': missing, 'unexpected': extra, 'failed_integrity': failed,
              'no_active_attack': no_attack, 'score_ready': False, 'rows': rows}
    if args.audit_cache:
        temporary = args.audit_cache.with_suffix('.tmp')
        temporary.write_text(json.dumps({'fingerprint': fp, 'records': verified}, ensure_ascii=False, indent=2) + '\n')
        temporary.replace(args.audit_cache)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print('目录', len(rows), '/', len(expected), '缺项', len(missing), '不完整', len(failed),
          '无激活攻击', len(no_attack), '（不计为零分）')
    if missing or extra or failed:
        raise SystemExit(2)


if __name__ == '__main__':
    main()
