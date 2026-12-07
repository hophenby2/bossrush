"""有限版本复用：保持原采样指纹；源码与原始文件逐字节核对后才认可兼容证明。"""
import hashlib
import json
from pathlib import Path
from capture_audit import ROOT, source_fingerprint

SUFFIXES = ('capture.json', 'geometry.f32.gz', 'frames.f32.gz', 'objects.jsonl.gz')


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def load_certificate(path, current):
    certificate = json.loads(Path(path).read_text())
    assert certificate['current_fingerprint'] == current == source_fingerprint()
    assert certificate['reason'] == 'theis_unmarked_bent_laser_only'
    paths = []
    for folder in ['mod', 'THlib', 'android/lua', 'macos/lua', 'android/native', 'macos/native']:
        paths.extend(p for p in (ROOT / folder).rglob('*') if p.suffix in {'.lua', '.inc'})
    paths.extend(ROOT / p for p in ['tools/threat_v2/capture_complete.py', 'tools/threat_v2/capture_audit.py',
                                   'tools/threat_v2/validate_handwritten_capture.py',
                                   'android/patch_engine.py', 'macos/patch_engine.py', 'android/engine.lock.json'])
    old_geometry = ROOT / 'tools/threat_v2/compatibility/5e334c6f_geometry.lua'
    assert digest(old_geometry) == certificate['old_geometry_sha256']
    assert digest(ROOT / 'macos/lua/threat_capture_geometry.lua') == certificate['new_geometry_sha256']
    previous = hashlib.sha256()
    for p in sorted(set(paths)):
        relative = str(p.relative_to(ROOT))
        raw = old_geometry.read_bytes() if relative == 'macos/lua/threat_capture_geometry.lua' else p.read_bytes()
        previous.update(relative.encode()); previous.update(b'\0'); previous.update(raw); previous.update(b'\0')
    assert previous.hexdigest() == certificate['previous_fingerprint'], '除已审查分支外的源码发生变化'
    return certificate


def approved_fingerprint(folder, meta, current, certificate=None):
    original = meta['fingerprint']
    if original == current:
        return original
    assert certificate and original == certificate['previous_fingerprint'], '缺少采样版本兼容证明'
    key = str(meta['spec']['key'])
    proof = certificate['records'][key]
    assert proof['integrity_passed'] and proof['no_theis_bent_callback']
    for suffix in SUFFIXES:
        assert digest(Path(folder) / f'{key}.{suffix}') == proof['sha256'][suffix], '被复用的原始文件发生变化'
    return original
