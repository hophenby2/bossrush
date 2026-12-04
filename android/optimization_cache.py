"""压缩缓存按内容和编码策略复用；迁移原有带路径的缓存，不重复编码。"""
from pathlib import Path
import hashlib
import json
import os
import tempfile
import threading

PROJECT_ROOT = Path(__file__).resolve().parent.parent
_locks = {}
_locks_guard = threading.Lock()


def cache_entry(cache, key):
    # 锁住同一音频的迁移/编码/元数据整笔发布；Vorbis容器序号可能使等价输出字节不同。
    name = os.path.normcase(os.path.abspath(cache / key))
    with _locks_guard:
        return _locks.setdefault(name, threading.Lock())


def content_key(raw, policy):
    return hashlib.sha256(raw + policy.encode()).hexdigest()


def write_cache(path, data):
    # 内容键相同的并发请求无需覆盖同一文件；Windows读者可能尚未释放删除共享锁。
    try:
        if path.read_bytes() == data:
            return
    except FileNotFoundError:
        pass
    # 相同内容可能由多个资源同时请求；先写完整临时文件，再发布给其他编码线程。
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix=path.name+'.', delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write(data)
            output.close()
            try:
                os.replace(temporary, path)
            except PermissionError:
                # 另一线程已发布完全相同的内容时，本次写入已达成；其他权限错误仍向上报告。
                if not path.is_file() or path.read_bytes() != data:
                    raise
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
        try:
            text = old_metadata.read_text(encoding='utf-8')
        except UnicodeDecodeError:
            # 旧Windows构建曾按系统GBK写缓存；迁移时转成现行UTF-8，素材字节保持不变。
            text = old_metadata.read_text(encoding='gb18030')
        record = json.loads(text)
        extension = record.get('format', 'ogg')
        old_target = cache / (legacy + '.' + extension)
        if record['converted']:
            if not old_target.exists():
                continue
            write_cache(cache / (key + '.' + extension), old_target.read_bytes())
        write_cache(metadata, (json.dumps(record, ensure_ascii=False) + '\n').encode())
        return
