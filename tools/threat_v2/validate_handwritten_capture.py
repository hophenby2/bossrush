#!/usr/bin/env python3
"""手写判定专项：核对真实来源窗口、几何和节点，不以complete标志代替已采到攻击。"""
import argparse
import gzip
import json
from pathlib import Path
import numpy as np
from capture_audit import audit, source_fingerprint

KEYS = [2900011, 2900013, 2900104, 2900106, 3200001, 3200059, 3200081, 3500001,
        3600041, 3600047, 3900071, 4100144, 4100221]


def validate(base, key, fingerprint):
    folder = base / str(key // 100000) / 'bossrush/User'
    meta = json.loads((folder / f'{key}.capture.json').read_text())
    integrity = audit(folder, meta, fingerprint)
    assert integrity['integrity_passed'], integrity['errors']
    selected = []; zero_type_records = 0
    shape = 11 if key in (2900011, 2900104, 2900106) else 6 if key == 3500001 else 13 if key in (3600041, 3600047) else 14 if key == 3900071 else 12 if key in (4100144, 4100221) else 2
    with gzip.open(folder / f'{key}.geometry.f32.gz', 'rb') as stream:
        while raw := stream.read(80 * 16384):
            rows = np.frombuffer(raw, dtype='<f4').reshape(-1, 20)
            if key == 3500001:
                zero = rows[(rows[:, 3] == 6) & (rows[:, 15] <= 0)]
                assert np.all(zero[:, 11] == 0), '春雪type≤0母弹不应有判定'
                zero_type_records += len(zero)
            live = (rows[:, 3] == shape) & (rows[:, 11] == 1)
            if key == 2900013:
                live &= rows[:, 9] == 0  # GHOST斩击，普通引擎组扫描不会发现。
            elif key in (3200001, 3200059):
                live &= (rows[:, 2] >= 1) & (rows[:, 12] == 2)
            elif key == 3200081:
                live &= (rows[:, 12] == 2) & (rows[:, 6] == 8) & (rows[:, 7] == 8)
            if np.any(live): selected.append(rows[live].copy())
    assert selected, f'{key}: 未采到本专项要求的真实攻击几何'
    rows = np.concatenate(selected)
    detail = {'key': key, 'integrity_passed': True, 'acceptance': 'passed',
              'shape': shape, 'records': len(rows), 'objects': len(np.unique(rows[:, 1])),
              'first_frame': int(rows[:, 0].min()), 'last_frame': int(rows[:, 0].max())}
    if shape == 11:
        low, high, half_width, inner = {2900011: (59, 178, 144, 224), 2900104: (120, 309, 80, 128), 2900106: (120, 239, 120, 192)}[key]
        assert np.all((rows[:, 13] >= low) & (rows[:, 13] <= high))
        assert np.all(rows[:, 6] == 295) and np.all(rows[:, 7] == half_width) and np.all(rows[:, 14] == inner)
        for ident in np.unique(rows[:, 1]):
            assert np.all(np.diff(rows[rows[:, 1] == ident, 13]) == 1), '火花回调漏帧或重复'
        detail['callback_timer'] = [low, high]; detail['half_width'] = half_width
    elif key == 2900013:
        dims = np.unique(rows[:, 6:8], axis=0)
        assert len(dims) == 2 and np.allclose(dims, [[16 / 3, 1024 / 3], [8, 1 / 3]])
        detail['half_sizes'] = dims.tolist()
    elif key in (3200001, 3200059):
        assert set(rows[:, 2]) == {1, 2, 8, 14}, '源代码规定的拖尾历史节点缺失'
        detail['parts'] = [1, 2, 8, 14]
    elif shape == 13:
        assert np.allclose(rows[:, 14], 6.4)
        assert np.all(rows[:, 13] >= 0)
        # 同一对象两个源tick可能处于同一宿主帧，不能只留下第二tick。
        assert any(len(np.unique(v[:, 13])) > 1 for _, v in _group_by_frame(rows)), '120Hz力场漏掉了半帧'
    elif key == 3500001:
        assert zero_type_records > 0, '专项没有覆盖触发旧查表错误的type0弹体'
        detail['inactive_type0_records'] = zero_type_records
    elif shape == 14:
        assert np.allclose(rows[:, 7] - rows[:, 6], 15), '原激光圈内外半径应相差15'
    elif shape == 12:
        assert np.any(rows[:, 15] > 0) and np.any(rows[:, 16] > 0), '激光两档宽度缺失'
        assert np.any(rows[:, 9] == 0), 'GHOST组实际激光漏采'
    return detail


def _group_by_frame(rows):
    # 只检查前300帧的源记录即可证明两半帧都存在，避免以整卡排序制造无关开销。
    sample = rows[rows[:, 0] < rows[:, 0].min() + 300]
    for frame in np.unique(sample[:, 0]):
        yield frame, sample[sample[:, 0] == frame]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', type=Path, required=True)
    parser.add_argument('--keys', default=','.join(map(str, KEYS)))
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args(); fingerprint = source_fingerprint()
    rows = [validate(args.run_dir, int(key), fingerprint) for key in args.keys.split(',')]
    args.output.write_text(json.dumps({'fingerprint': fingerprint, 'score_ready': False, 'rows': rows}, ensure_ascii=False, indent=2) + '\n')
    print('手写判定专项', len(rows), '项：来源窗口与实际攻击几何均通过')


if __name__ == '__main__':
    main()
