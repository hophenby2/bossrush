import tempfile
import unittest
from pathlib import Path
from capture_reuse import SUFFIXES, approved_fingerprint, digest


class ReuseTest(unittest.TestCase):
    def test_old_version_requires_unchanged_files_and_explicit_proof(self):
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            for suffix in SUFFIXES:
                (folder / f'1.{suffix}').write_bytes(suffix.encode())
            meta = {'spec': {'key': 1}, 'fingerprint': 'previous'}
            certificate = {'previous_fingerprint': 'previous', 'records': {'1': {
                'integrity_passed': True, 'no_theis_bent_callback': True,
                'sha256': {s: digest(folder / f'1.{s}') for s in SUFFIXES}}}}
            self.assertEqual(approved_fingerprint(folder, meta, 'current', certificate), 'previous')
            (folder / '1.geometry.f32.gz').write_bytes(b'changed')
            with self.assertRaises(AssertionError):
                approved_fingerprint(folder, meta, 'current', certificate)

    def test_missing_or_affected_record_is_rejected(self):
        meta = {'spec': {'key': 1}, 'fingerprint': 'previous'}
        with self.assertRaises(AssertionError):
            approved_fingerprint(Path('/nonexistent'), meta, 'current')
        certificate = {'previous_fingerprint': 'previous', 'records': {'1': {
            'integrity_passed': True, 'no_theis_bent_callback': False}}}
        with self.assertRaises(AssertionError):
            approved_fingerprint(Path('/nonexistent'), meta, 'current', certificate)
