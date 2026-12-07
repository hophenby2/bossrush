#!/usr/bin/env python3
"""只重算合分参数；若配置改变压力场或路线参数，拒绝复用旧分量。"""
from copy import deepcopy
from pathlib import Path
import argparse
import csv
import hashlib
import json


def apply(source, config):
    assert config.get('status') != 'withdrawn_pending_complete_capture', '采样尚未补齐，禁止采用已撤回的参数'
    before, after = source['parameters'], config['parameters']
    changed = {k for k in before if before[k] != after[k]}
    assert set(before) == set(after)
    assert changed <= {'reading_span', 'kinetic_weight'}, '压力场/规划参数已改变，必须重跑measure'
    result = deepcopy(source)
    for row in result['rows']:
        if not row.get('policies'):
            continue
        old_reading = 1 + min(row['scatter'] / before['reading_span'], 3)
        new_reading = 1 + min(row['scatter'] / after['reading_span'], 3)
        for metric in row['policies'].values():
            expected = 100 * (old_reading * metric['base_pressure'] + before['kinetic_weight'] * metric['cadence'])
            assert abs(metric['score'] - expected) < 1e-8, '输入不是声明的旧参数结果'
            metric['score'] = 100 * (new_reading * metric['base_pressure'] + after['kinetic_weight'] * metric['cadence'])
        row['reading_factor'] = new_reading
    result['method'] = 'V2.1；复用原生轨迹、压力场和路线，只按冻结配置重新合分；未重新采样'
    result['parameters'] = after
    result['calibration'] = config
    result['policy_metrics_sha256'] = hashlib.sha256(json.dumps(
        {str(r['key']): r.get('policies') for r in result['rows']}, sort_keys=True).encode()).hexdigest()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', required=True, type=Path)
    parser.add_argument('--parameters', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    assert args.output.resolve() != args.input.resolve(), '保留旧基准，不能覆盖'
    source = json.loads(args.input.read_text())
    result = apply(source, json.loads(args.parameters.read_text()))
    result['baseline_json_sha256'] = hashlib.sha256(args.input.read_bytes()).hexdigest()
    result['parameters_json_sha256'] = hashlib.sha256(args.parameters.read_bytes()).hexdigest()
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
    lookup = {r['key']: r for r in result['rows']}
    with args.input.with_suffix('.csv').open(encoding='utf-8-sig', newline='') as src:
        reader = csv.DictReader(src)
        columns = reader.fieldnames
        rows = list(reader)
    for row in rows:
        measured = lookup[int(row['key'])]
        for name, metric in measured.get('policies', {}).items():
            row[name + '.score'] = metric['score']
    for path, selected in [(args.output.with_suffix('.csv'), rows),
                           (args.output.with_name('reference_cards_v21_20261207.csv'),
                            [r for r in rows if r['level'] != '100'])]:
        with path.open('w', encoding='utf-8-sig', newline='') as stream:
            writer = csv.DictWriter(stream, fieldnames=columns)
            writer.writeheader(); writer.writerows(selected)
    print('已重新合分', len(result['rows']), '条；旧JSON/CSV保持原样')


if __name__ == '__main__':
    main()
