"""Lua 5.1 数据序列化；控制字符使用十进制字节转义，不能写 JSON 的 \u005cuXXXX。"""
import math


def lua(value):
    if value is None: return 'nil'
    if isinstance(value, bool): return 'true' if value else 'false'
    if isinstance(value, str):
        out = []
        for c in value:
            if c in ('"', '\\'): out.append('\\' + c)
            elif ord(c) < 32 or ord(c) == 127: out.append('\\' + f'{ord(c):03d}')
            else: out.append(c)
        return '"' + ''.join(out) + '"'
    if isinstance(value, (int, float)):
        if not math.isfinite(value): raise ValueError('Lua导出不接受未编码的非有限浮点数')
        return repr(value)
    if isinstance(value, (list, tuple)): return '{' + ','.join(map(lua, value)) + '}'
    if isinstance(value, dict): return '{' + ','.join('[' + lua(k) + ']=' + lua(v) for k, v in value.items()) + '}'
    raise TypeError(type(value))
