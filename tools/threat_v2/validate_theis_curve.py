"""复核祈华梦未标记曲线：真实源对象、全部节点与原始文件，不能以不报错代替采到几何。"""
import argparse
import gzip
import json
from pathlib import Path
import numpy as np
from capture_audit import audit, source_fingerprint


def validate(folder):
    meta = json.loads((folder / '3900074.capture.json').read_text())
    result = audit(folder, meta, source_fingerprint())
    assert result['integrity_passed'], result['errors']
    with gzip.open(folder / '3900074.objects.jsonl.gz', 'rt') as stream:
        sources = [json.loads(line) for line in stream]
    curves = {o['id']: o for o in sources if 'ports/theis/THlib/laser/bentlaser.lua' in str(o.get('callbacks', {}))}
    assert curves
    for o in curves.values():
        initial = o['zero_geometry']
        assert initial['IsLaser'] and not initial.get('IsBentLaser')
        assert initial['l'] == 32 and initial['w'] == 16 and initial['sample'] == 4
    count = active = 0; parts = set(); ids = set()
    with gzip.open(folder / '3900074.geometry.f32.gz', 'rb') as stream:
        while raw := stream.read(80 * 16384):
            rows = np.frombuffer(raw, dtype='<f4').reshape(-1, 20)
            rows = rows[rows[:, 3] == 5]
            if not len(rows):
                continue
            # EISlib/bullet/laser.lua样式4实际包络为(0,.5,.8,4)，不是默认等宽圆。
            assert np.all(rows[:, 14] == 16)
            assert np.allclose(rows[:, 16:20], [0, .5, .8, 4])
            radius = 4 * (1 - 1.6 * (rows[:, 15] - .5) ** 4)
            assert np.allclose(rows[:, 6], radius, rtol=0, atol=1e-6)
            assert np.all(rows[:, 6] == rows[:, 7])
            ids.update(map(int, rows[:, 1])); parts.update(map(int, rows[:, 2]))
            count += len(rows); active += int(np.count_nonzero(rows[:, 11]))
    assert ids == set(curves) and parts == set(range(1, 33))
    result.update(acceptance='passed', curve_objects=len(curves), curve_records=count,
                  active_curve_records=active, parts=sorted(parts), source_constructor_test='test_capture_geometry.lua',
                  note='节点激活取原frame读取的self.colli与alpha；不把原引擎a=b=0当作无曲线，也不以_colli代替真实开关。')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    row = validate(args.run_dir / '39/bossrush/User')
    args.output.write_text(json.dumps({'fingerprint': source_fingerprint(), 'score_ready': False, 'rows': [row]}, ensure_ascii=False, indent=2) + '\n')
    print('祈华梦曲线专项通过：', row['curve_objects'], '个原对象，', row['curve_records'], '条节点记录，1～32节点齐全')
