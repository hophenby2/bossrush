"""压缩缓存按内容和编码策略复用；迁移原有带路径的缓存，不重复编码。"""
from pathlib import Path
import hashlib
import json
import os
import tempfile

PROJECT_ROOT = Path(__file__).resolve().parent.parent


def content_key(raw, policy):
    return hashlib.sha256(raw + policy.encode()).hexdigest()


def write_cache(path, data):
    # 相同内容可能由多个资源同时请求；先写完整临时文件，再发布给其他编码线程。
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix=path.name+'.', delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write(data)
            output.close()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def reuse_path_cache(cache, key, source, raw, policy, game_root=None):
    metadata = cache / (key + '.json')
    if metadata.exists():
        return
    sources = [source]
    if game_root is not None:
        canonical = PROJECT_ROOT / source.relative_to(game_root)
        if canonical != source:
            sources.append(canonical)
    for previous in sources:
        legacy = hashlib.sha256(str(previous).encode() + raw + policy.encode()).hexdigest()
        old_metadata = cache / (legacy + '.json')
        if not old_metadata.exists():
            continue
        record = json.loads(old_metadata.read_text())
        extension = record.get('format', 'ogg')
        old_target = cache / (legacy + '.' + extension)
        if record['converted']:
            if not old_target.exists():
                continue
            write_cache(cache / (key + '.' + extension), old_target.read_bytes())
        write_cache(metadata, (json.dumps(record, ensure_ascii=False) + '\n').encode())
        return
