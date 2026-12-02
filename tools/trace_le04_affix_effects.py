#!/usr/bin/env python3
"""只读执行Le04的援护射击与延迟结界，导出时序、矩形轨迹和相交基准。依赖unicorn。"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ESP, UC_X86_REG_EIP, UC_X86_REG_ECX, UC_X86_REG_EAX, UC_X86_REG_XMM0

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exe', type=Path, required=True)
    parser.add_argument('--output', type=Path, default=ROOT/'tools/le04_effects/native_reference.json')
    args = parser.parse_args()
    data = args.exe.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    assert digest == json.loads((ROOT/'Resources/UI/le04_tags/sources.json').read_text())['exe_sha256']
    header = struct.unpack_from('<I', data, 0x3c)[0]
    opt = header+24
    size = struct.unpack_from('<I', data, opt+56)[0]
    count = struct.unpack_from('<H', data, header+6)[0]
    optional = struct.unpack_from('<H', data, header+20)[0]
    u = Uc(UC_ARCH_X86, UC_MODE_32)
    u.mem_map(0x400000, (size+4095)//4096*4096)
    for i in range(count):
        _, va, length, offset = struct.unpack_from('<IIII', data, opt+optional+i*40+8)
        u.mem_write(0x400000+va, data[offset:offset+length])
    root, enemy, manager, vector, beam, position, rect, circle = [0x10000000+i*0x10000 for i in range(8)]
    u.mem_map(root, 0x80000)
    stack, stop = 0x20000000, 0x30000000
    u.mem_map(stack, 0x10000)
    u.mem_map(0, 0x1000)  # MSVC异常链FS:[0]，不涉及系统调用。
    u.mem_map(stop, 0x1000)

    def word(a, v): u.mem_write(a, struct.pack('<I', v & 0xffffffff))
    def floating(a, v): u.mem_write(a, struct.pack('<f', v))
    def readword(a): return struct.unpack('<I', u.mem_read(a, 4))[0]
    def readfloat(a): return struct.unpack('<f', u.mem_read(a, 4))[0]
    def returning(arguments=0):
        sp = u.reg_read(UC_X86_REG_ESP)
        u.reg_write(UC_X86_REG_EIP, readword(sp))
        u.reg_write(UC_X86_REG_ESP, sp+4+arguments)

    state = {'schedule': False, 'age': 0, 'shots': [], 'random': [], 'deleted': False}

    def hook(cpu, address, size, userdata):
        if address in (0x8680f0, 0x8682b0):
            value = struct.unpack('<d', struct.pack('<Q', u.reg_read(UC_X86_REG_XMM0) & ((1 << 64)-1)))[0]
            value = math.cos(value) if address == 0x8680f0 else math.sin(value)
            u.reg_write(UC_X86_REG_XMM0, struct.unpack('<Q', struct.pack('<d', value))[0])
            returning()
        elif address == 0x6a1e50:
            u.reg_write(UC_X86_REG_EAX, state['random'].pop(0))
            returning()
        elif address == 0x5a1690:
            # 只替换通用对象池分配；援护专用初始化及帧逻辑仍执行原程序。
            u.reg_write(UC_X86_REG_EAX, 0)
            returning()
        elif address == 0x44fc10:
            state['deleted'] = True
            returning(4)
        elif address == 0x63ad40 and state['schedule']:
            state['shots'].append(state['age'])
            returning()

    u.hook_add(UC_HOOK_CODE, hook)

    def call(address, context, *arguments):
        sp = stack+0xff00
        word(sp, stop)
        for i, value in enumerate(arguments): word(sp+4+i*4, value)
        u.reg_write(UC_X86_REG_ESP, sp)
        u.reg_write(UC_X86_REG_ECX, context)
        u.emu_start(address, stop, count=20000)
        assert u.reg_read(UC_X86_REG_EIP) == stop, hex(address)

    word(root+4, enemy)
    word(enemy+0x10, manager)
    word(manager+0xc, vector)
    word(manager+0x10, vector+4)
    word(vector, beam)
    word(beam, position)
    floating(enemy+0x20, 400)
    floating(enemy+0x24, 460)
    word(0x10896b0, 1)
    word(0x2fb0250, 1)
    schedules = {}
    state['schedule'] = True
    for difficulty in range(6):
        word(root+0x34, difficulty)
        for slot in range(4): word(root+0x7b20+slot*4, 5 if slot == 0 else -1)
        state['shots'] = []
        for age in range(361):
            state['age'] = age
            word(root+0x7a0c, age)
            call(0x6422f0, root)
        schedules[str(difficulty)] = state['shots']
    state['schedule'] = False
    state['random'] = [1250, 8750, 7500]
    call(0x63ad40, enemy)
    spawn = {'x': readfloat(position), 'y': readfloat(position+4),
             'angle': struct.unpack('<d', u.mem_read(beam+0x18, 8))[0],
             'length': readfloat(beam+0x70), 'width': readfloat(beam+0x6c),
             'collision_scale': readfloat(beam+0x60), 'damage': readword(beam+0xb4),
             'sound_volume': readword(0x1089748)}
    frames = []
    for age in range(121):
        word(beam+0xc, age)
        call(0x59f9b0, enemy, 0)
        frames.append([readfloat(beam+0x6c), bool(u.mem_read(beam+0x64, 1)[0]), state['deleted']])

    for slot in range(4): word(root+0x7b20+slot*4, 29 if slot == 0 else -1)
    word(root+0x7c08, rect)
    floating(root+0x28, 400)
    floating(root+0x2c, 460)
    rectangles = []
    for age in range(1201):
        word(root+0x7a18, age)
        call(0x643890, root)
        rectangles.append([readfloat(rect+i*4) for i in range(4)])
    intersections = []
    for i, value in enumerate([100, 120, 300, 340]): floating(rect+i*4, value)
    word(circle, position)
    for x, y, radius in [(99, 200, 0), (99, 200, 2), (98, 118, 2), (99, 119, 2),
                         (200, 119, 2), (200, 200, 0), (200, 340, 0), (200, 341, 2)]:
        floating(position, x); floating(position+4, y); floating(circle+4, radius)
        call(0x6548f0, rect, circle)
        intersections.append([x, y, radius, bool(u.reg_read(UC_X86_REG_EAX) & 255)])
    result = {'source_exe_sha256': digest,
              'functions': {'schedule': '0x64266c', 'spawn': '0x63ad40', 'laser_frame': '0x59f9b0',
                            'barrier_rect': '0x643890', 'barrier_intersection': '0x6548f0'},
              'support_schedules': schedules, 'support_spawn': spawn, 'support_frames': frames,
              'barrier_rectangles': rectangles, 'barrier_intersections': intersections,
              'fire_sound_volume': readword(0x1089758), 'field': [400, 460],
              'notes': '原目录只读；只替换通用分配、随机整数、声音单例构造和删除；原作计算与分支在x86中执行。'}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':'))+'\n')
    print('Le04原程序基准已导出：'+str(args.output))


if __name__ == '__main__': main()
