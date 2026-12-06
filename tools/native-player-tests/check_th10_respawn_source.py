"""只读核对TH10原版无敌计时：在Unicorn中执行原作设置及递减机器码片段。"""
from pathlib import Path
import argparse
import hashlib
import json
import struct

import pefile
from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import (
    UC_X86_REG_ESP, UC_X86_REG_EBP, UC_X86_REG_ESI,
    UC_X86_REG_EDI, UC_X86_REG_FPCW,
)

SOURCE_SHA256 = '2f14760b6fbbf57549541583283badb9a19a4222b90f0a146d5aa17f01dc9040'


def verify(source):
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    assert digest == SOURCE_SHA256, '原作exe版本不匹配，不能套用当前地址'
    pe = pefile.PE(str(source))
    base = pe.OPTIONAL_HEADER.ImageBase
    mapped = pe.get_memory_mapped_image()
    machine = Uc(UC_ARCH_X86, UC_MODE_32)
    machine.mem_map(base, (len(mapped) + 4095) // 4096 * 4096)
    machine.mem_write(base, mapped)
    player, stack = 0x1000000, 0x1800000
    machine.mem_map(player, 0x10000)
    machine.mem_map(stack, 0x10000)
    for register, value in (
        (UC_X86_REG_ESP, stack + 0x8000), (UC_X86_REG_EBP, player),
        (UC_X86_REG_ESI, player + 0x3c0), (UC_X86_REG_EDI, 0),
        (UC_X86_REG_FPCW, 0x037f),
    ):
        machine.reg_write(register, value)
    machine.mem_write(0x476f78, struct.pack('<f', 1.0))
    # 包含原Timer赋值函数0x405410；不改写或替换原机器码。
    machine.emu_start(0x425ceb, 0x425d17, count=1000)
    initial = struct.unpack('<i', machine.mem_read(player + 0x4310, 4))[0]
    assert initial == 280, initial
    samples = {}
    for tick in range(280):
        machine.emu_start(0x425e46, 0x425eb5, count=1000)
        value = struct.unpack('<i', machine.mem_read(player + 0x4310, 4))[0]
        assert value == 279 - tick, (tick, value)
        if tick in (0, 1, 30, 59, 60, 61, 278, 279):
            samples[tick] = value
    return {
        'exe_sha256': digest, 'source': str(source.resolve()),
        'scope': '原作机器码片段模拟，不是原作整局实测',
        'set_block': '0x425CEB..0x425D17',
        'decrement_block': '0x425E46..0x425EB5',
        'initial': initial, 'samples': samples, 'passed': True,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exe', type=Path, required=True, help='只读原作th10.exe')
    parser.add_argument('--output', type=Path, help='可选的验证记录')
    args = parser.parse_args()
    report = verify(args.exe)
    text = json.dumps(report, ensure_ascii=False, indent=2) + '\n'
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(text.encode('utf-8'))
    print(text, end='')


if __name__ == '__main__':
    main()
