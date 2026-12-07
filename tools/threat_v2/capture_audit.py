"""采样完整性与全量运行门槛；不计算威胁分。"""
from pathlib import Path
import gzip
import hashlib
import json
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = 4
MATRIX = ROOT / 'tools/threat_v2/capture_repairs_20261207.json'


def source_fingerprint(root=ROOT):
    paths = []
    for folder in ['mod', 'THlib', 'android/lua', 'macos/lua', 'android/native', 'macos/native']:
        paths.extend(p for p in (root / folder).rglob('*') if p.suffix in {'.lua', '.inc'})
    paths.extend(root / p for p in ['tools/threat_v2/capture_complete.py', 'tools/threat_v2/capture_audit.py',
                                   'tools/threat_v2/validate_handwritten_capture.py',
                                   'android/patch_engine.py', 'macos/patch_engine.py', 'android/engine.lock.json'])
    digest = hashlib.sha256()
    for p in sorted(set(paths)):
        digest.update(str(p.relative_to(root)).encode()); digest.update(b'\0')
        digest.update(p.read_bytes()); digest.update(b'\0')
    return digest.hexdigest()


def full_run_gate(fingerprint):
    matrix = json.loads(MATRIX.read_text())
    unresolved = [r['key'] for r in matrix['rows'] + matrix.get('additional_rows', []) if r.get('acceptance') != 'passed']
    if len(matrix['rows']) != 47 or unresolved or matrix.get('fingerprint') != fingerprint:
        raise RuntimeError(f'禁止全量采样：47 项专项验收尚未完成或源码已变化；待验收 {len(unresolved)} 项。')


def verify_app():
    """正式打包产物必须与本轮修复一致，防止给旧程序贴新源码指纹。"""
    app = ROOT / 'macos/dist/Boss Rush HD.app/Contents'
    for relative in ['macos/lua/threat_capture.lua', 'macos/lua/threat_capture_geometry.lua',
                     'mod/GAME/th37/runtime.lua', 'mod/GAME/th38/runtime.lua', 'mod/GAME/th43/runtime.lua', 'mod/GAME/th43/combat.lua',
                     'mod/GAME/th31_native.lua', 'mod/GAME/th34_visual.lua', 'mod/GAME/th41.lua',
                     'mod/GAME/ports/owned_objects.lua',
                     'mod/GAME/th38/force_field.lua', 'THlib/ext/ext_other.lua']:
        packaged = relative.replace('macos/lua/', 'macos/')
        # 正式资源管线统一换行并剥离UTF-8 BOM；比较规范化后的Lua文本。
        if (app / 'Resources/game' / packaged).read_text(encoding='utf-8-sig') != (ROOT / relative).read_text(encoding='utf-8-sig'):
            raise RuntimeError(f'应用内文件尚未更新：{relative}')
    native_files = [ROOT / 'android/engine.lock.json', ROOT / 'android/patch_engine.py',
                    *sorted((ROOT / 'android/native').glob('*'))]
    shared = hashlib.sha256(b''.join(p.read_bytes() for p in native_files)).hexdigest()
    files = [ROOT / 'macos/patch_engine.py', *sorted((ROOT / 'macos/native').glob('*'))]
    expected = hashlib.sha256(shared.encode() + b''.join(p.read_bytes() for p in files if p.is_file())).hexdigest()
    marker = ROOT / 'macos/build/native/compiled-patches.sha256'
    if not marker.exists() or marker.read_text() != expected:
        raise RuntimeError('原生兼容补丁尚未完成编译，不能采样')


def _open(path):
    return gzip.open(path, 'rb') if path.suffix == '.gz' else path.open('rb')


def audit(folder, meta, fingerprint):
    """核对文件本体，不能只看 complete 布尔值。仍不等于通过逐项来源验收。"""
    errors = []
    key = meta['spec']['key']
    if meta.get('schema') != SCHEMA or meta.get('fingerprint') != fingerprint:
        errors.append('采样版本或源码指纹不匹配')
    if not meta.get('lifecycle_complete') or meta.get('ended') != 'card_end':
        errors.append('未自然完成当前条目的生命周期')
    if meta.get('issues'):
        errors.append('仍有未适配的碰撞形状')
    frames_path = folder / f'{key}.frames.f32.gz'
    with _open(frames_path) as stream:
        raw = stream.read()
    if len(raw) % 48:
        errors.append('帧状态文件被截断')
        frames = np.empty((0, 12))
    else:
        frames = np.frombuffer(raw, dtype='<f4').reshape(-1, 12)
    if len(frames) != meta.get('sampled_frames') or not len(frames):
        errors.append('逐帧状态计数不匹配')
    elif not np.isfinite(frames).all() or np.any(np.diff(frames[:, 0]) != 1):
        errors.append('逐帧状态存在跳帧或非法数值')
    elif frames[0, 0] not in (0, 1):
        errors.append('卡片开头的帧未被记录')
    elif frames[-1, 0] != meta['last_frame']:
        errors.append('最后一帧不匹配')
    if len(frames) and np.any(np.diff(frames[:, 11]) <= 0):
        errors.append('宿主时钟没有保留缓速后的实际时间顺序')
    if len(frames) and np.any(frames[:, 10] != 0):
        errors.append('观测期间自机进入受击状态')
    total = active = 0
    shapes = {}
    active_roles = {}
    first_bullet = last_bullet = None
    with _open(folder / f'{key}.geometry.f32.gz') as stream:
        while data := stream.read(80 * 16384):
            if len(data) % 80:
                errors.append('几何文件被截断'); break
            rows = np.frombuffer(data, dtype='<f4').reshape(-1, 20)
            if not np.isfinite(rows).all():
                errors.append('几何数据含非有限值'); break
            if np.any((rows[:, 0] < 0) | (rows[:, 0] > meta['last_frame'])):
                errors.append('几何记录超出实际帧窗口'); break
            if np.any((rows[:, 3] < 0) | (rows[:, 3] > 14)):
                errors.append('未知的形状编号'); break
            if np.any((rows[:, 11] != 0) & (rows[:, 11] != 1)):
                errors.append('激活标志不是布尔值'); break
            if np.any((rows[:, 1] < 1) | (rows[:, 1] > meta['objects'])):
                errors.append('几何记录引用了不存在的对象'); break
            total += len(rows); active += int(np.count_nonzero(rows[:, 11]))
            for shape, count in zip(*np.unique(rows[:, 3], return_counts=True)):
                name = str(int(shape)); shapes[name] = shapes.get(name, 0) + int(count)
            live = rows[rows[:, 11] == 1]
            for role, count in zip(*np.unique(live[:, 12], return_counts=True)):
                name = str(int(role)); active_roles[name] = active_roles.get(name, 0) + int(count)
            bullets = live[live[:, 12] < 2]
            if len(bullets):
                first = int(bullets[:, 0].min()); last = int(bullets[:, 0].max())
                first_bullet = first if first_bullet is None else min(first_bullet, first)
                last_bullet = last if last_bullet is None else max(last_bullet, last)
    if total != meta['records'] or active != meta['active'] or shapes != meta['shapes']:
        errors.append('几何文件与结束元数据的计数不匹配')
    # 每帧增量小于2^24，使用float64求和仍能逐条核对；累计列按其f32存储精度比较。
    if len(frames) and (int(frames[:, 1].sum(dtype=np.float64)) != total
                        or frames[-1, 2] != np.float32(active)):
        errors.append('帧状态漏记了源tick或手写判定产生的几何')
    with _open(folder / f'{key}.objects.jsonl.gz') as stream:
        objects = [json.loads(line) for line in stream if line.strip()]
        ids = [o['id'] for o in objects]
    if ids != list(range(1, meta['objects'] + 1)):
        errors.append('对象身份清单缺项或重复')
    uids = [o.get('native_uid') for o in objects]
    if any(v is None for v in uids) or len(set(uids)) != len(uids):
        errors.append('同一引擎对象被拆成了多颗子弹，或缺少分配代号')
    return {'key': key, 'integrity_passed': not errors, 'errors': errors,
            'records': total, 'active_records': active, 'active_roles': active_roles,
            'first_active_bullet': first_bullet, 'last_active_bullet': last_bullet,
            'frames': len(frames), 'last_frame': meta.get('last_frame')}
