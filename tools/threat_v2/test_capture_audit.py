import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import gzip
import numpy as np
import capture_audit
import capture_complete


class CaptureAuditTests(unittest.TestCase):
    def make_fixture(self, folder):
        geometry = np.array([[0, 1, 0, 0, 0, 10, 2, 2, 0, 1, 0, 1, 0, -1, 0, 0, 0, 0, 0, 10],
                             [1, 1, 0, 0, 0, 8, 2, 2, 0, 1, 0, 1, 0, -1, 0, 0, 0, 0, 0, 8]], dtype='<f4')
        frames = np.zeros((2, 12), dtype='<f4'); frames[:, 0] = [0, 1]; frames[:, 11] = [0, 1]
        frames[:, 1] = 1; frames[:, 2] = [1, 2]
        for name, data in [('geometry.f32', geometry.tobytes()), ('frames.f32', frames.tobytes()),
                           ('objects.jsonl', b'{"id":1,"native_uid":123}\n')]:
            with gzip.open(folder / ('1.' + name + '.gz'), 'wb') as stream:
                stream.write(data)
        return {'spec': {'key': 1}, 'schema': 4, 'fingerprint': 'test', 'records': 2, 'objects': 1,
                'active': 2, 'shapes': {'0': 2}, 'issues': {}, 'sampled_frames': 2,
                'last_frame': 1, 'ended': 'card_end', 'lifecycle_complete': True}

    def test_reads_files_instead_of_trusting_complete_flag(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp); meta = self.make_fixture(folder)
            self.assertTrue(capture_audit.audit(folder, meta, 'test')['integrity_passed'])
            meta['records'] = 3; meta['complete'] = True
            self.assertFalse(capture_audit.audit(folder, meta, 'test')['integrity_passed'])

    def test_missing_frames_and_probe_are_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp); meta = self.make_fixture(folder)
            with gzip.open(folder / '1.frames.f32.gz', 'wb') as stream:
                frames = np.zeros((2, 12), dtype='<f4'); frames[:, 0] = [0, 2]
                stream.write(frames.tobytes())
            self.assertFalse(capture_audit.audit(folder, meta, 'test')['integrity_passed'])
            meta['lifecycle_complete'] = False
            self.assertIn('未自然完成当前条目的生命周期', capture_audit.audit(folder, meta, 'test')['errors'])

    def test_full_run_gate_cannot_use_stale_or_partial_acceptance(self):
        with tempfile.TemporaryDirectory() as tmp:
            matrix = Path(tmp) / 'matrix.json'
            data = {'fingerprint': 'test', 'rows': [{'key': i, 'acceptance': 'passed'} for i in range(47)]}
            with patch.object(capture_audit, 'MATRIX', matrix):
                matrix.write_text(json.dumps(data)); capture_audit.full_run_gate('test')
                with self.assertRaises(RuntimeError): capture_audit.full_run_gate('changed')
                data['rows'][3]['acceptance'] = 'pending'; matrix.write_text(json.dumps(data))
                with self.assertRaises(RuntimeError): capture_audit.full_run_gate('test')
                data['rows'][3]['acceptance'] = 'passed'
                data['additional_rows'] = [{'key': 2900104, 'acceptance': 'pending'}]; matrix.write_text(json.dumps(data))
                with self.assertRaises(RuntimeError): capture_audit.full_run_gate('test')

    def test_timer_reset_must_not_create_a_second_bullet(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp); meta = self.make_fixture(folder); meta['objects'] = 2
            with gzip.open(folder / '1.objects.jsonl.gz', 'wb') as stream:
                stream.write(b'{"id":1,"native_uid":123}\n{"id":2,"native_uid":123}\n')
            result = capture_audit.audit(folder, meta, 'test')
            self.assertFalse(result['integrity_passed'])
            self.assertTrue(any('拆成了多颗' in error for error in result['errors']))

    def test_targeted_directory_cannot_be_reused_for_full_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); (root / 'tools/threat_v2').mkdir(parents=True)
            (root / 'tools/threat_v2/all_cards_20261207.json').write_text(json.dumps({'rows': [{'key': 2900001}, {'key': 2900002}]}))
            plan = {'cards': [{'key': 2900001, 'level': 29}], 'probe_frames': False}
            with patch.object(capture_complete, 'ROOT', root):
                capture_complete.require_selection(plan, [2900001], None)
                with self.assertRaises(RuntimeError): capture_complete.require_selection(plan, None, None)
                with self.assertRaises(RuntimeError): capture_complete.require_selection(plan, [2900001], 100)

    def test_geometry_gap_stops_batch_before_scoring(self):
        row = {'spec': {'key': 2900104}, 'complete': True, 'geometry_complete': True, 'lifecycle_complete': True}
        capture_complete.require_completed(row)
        for field in ('complete', 'geometry_complete', 'lifecycle_complete'):
            bad = dict(row); bad[field] = False
            with self.assertRaises(RuntimeError): capture_complete.require_completed(bad)

    def test_handwritten_geometry_must_be_counted_in_frame_state(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp); meta = self.make_fixture(folder)
            with gzip.open(folder / '1.frames.f32.gz', 'wb') as stream:
                frames = np.zeros((2, 12), dtype='<f4'); frames[:, 0] = [0, 1]; frames[:, 11] = [0, 1]
                stream.write(frames.tobytes())
            result = capture_audit.audit(folder, meta, 'test')
            self.assertTrue(any('漏记' in error for error in result['errors']))


if __name__ == '__main__':
    unittest.main()
