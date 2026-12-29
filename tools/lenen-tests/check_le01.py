"""Headless comparison of Le01 numeric updates against the port, without running the game."""

from __future__ import annotations

import argparse
import struct
import subprocess
from pathlib import Path

from le01_source import MANAGER, Reference, read_game
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EIP, UC_X86_REG_ESP

BOSS = MANAGER + 0x5000
POS = BOSS + 0x200
PLAYER = POS + 0x10
POOL = BOSS + 0x400
BOUNDS = POOL + 0x100
SLOTS = POOL + 0x200
OBJECTS = MANAGER + 0x10000
CAPACITY = 2000  # 42eb40 -> 4c8a00
STRIDE = 0x100
CORE = 0x30
VECTORS = MANAGER + 0x100000


class Game(Reference):
    allocate, release, effect = 0x6C91CF, 0x6C88C9, 0x404AB0
    rand_return = 0x4DA565
    effects_ready, sound_ready = 0xEE7774, 0xEE5E20

    def __init__(self, exe):
        super().__init__(exe)
        # Model CRT vector storage and the unrelated visual effect sink only.
        for fn in (self.allocate, self.release, self.effect):
            self.vm.hook_add(UC_HOOK_CODE, self.external, begin=fn, end=fn)
        self.vm.hook_add(
            UC_HOOK_CODE, self.rand, begin=self.rand_return, end=self.rand_return
        )
        self.put(self.effects_ready, "i", 1)
        self.put(self.sound_ready, "i", 1)
        self.random = []
        self.next_vec = VECTORS
        self.free = []
        self.put(MANAGER, "I", BOSS)
        self.put(MANAGER + 12, "II", POOL, PLAYER)
        self.put(MANAGER + 0x1C, "f", 384)
        self.put(BOSS, "I", POS)
        self.put(BOSS + 0xB4, "I", BOSS + 0x100)
        self.put(
            POOL,
            "9I",
            0x8448A0,
            SLOTS,
            SLOTS + CAPACITY * 4,
            SLOTS + CAPACITY * 4,
            0,
            BOUNDS,
            0,
            CAPACITY,
            0,
        )
        self.put(BOUNDS, "4f", -50, -50, 434, 498)  # 4be920 + 4c8a00
        for i in range(CAPACITY):
            obj = OBJECTS + i * STRIDE
            self.put(SLOTS + i * 4, "I", obj)
            self.put(obj, "I", obj + CORE)

    def external(self, vm, address, size, data):
        sp = vm.reg_read(UC_X86_REG_ESP)
        ret, arg = self.get(sp, "II")
        if address == self.allocate:
            if arg != 8:
                raise ValueError(f"Unexpected allocation of {arg} bytes")
            if not self.free:
                if self.next_vec >= MANAGER + 0x180000:
                    raise MemoryError("Reference exceeded vector storage")
                self.free.append(self.next_vec)
                self.next_vec += 8
            vm.reg_write(UC_X86_REG_EAX, self.free.pop())
        elif address == self.release and arg:
            self.free.append(arg)
        vm.reg_write(UC_X86_REG_ESP, sp + 4 + (28 if address == self.effect else 0))
        vm.reg_write(UC_X86_REG_EIP, ret)

    def rand(self, vm, address, size, data):
        maximum = self.get(vm.reg_read(UC_X86_REG_ESP) + 8)[0]
        self.random.append((maximum, vm.reg_read(UC_X86_REG_EAX)))

    def setup(self, difficulty, seed):
        self.put(MANAGER + 0x30, "i", difficulty)
        self.put(POS, "ff", 192, 112)
        self.call(0x5F4070, args=(seed,))

    def tick(self, routine, tick):
        self.random.clear()
        self.put(PLAYER, "ff", 32 + abs(tick % 640 - 320), 400 - abs(tick % 160 - 80))
        if self.get(BOSS + 0x100)[0]:
            self.call(0x42F470, args=(BOSS,))
        self.put(BOSS + 0x6C, "i", tick)
        self.call(routine)
        self.call(0x4C8EA0, POOL)

    def shots(self):
        count = self.get(POOL + 32)[0] + 1
        if not 0 <= count <= CAPACITY:
            raise ValueError(f"Invalid high-water mark {count}")
        data = self.vm.mem_read(OBJECTS, count * STRIDE)
        xy = self.vm.mem_read(VECTORS, self.next_vec - VECTORS)
        for i in range(count):
            base = i * STRIDE + CORE
            if data[base + 8]:
                addr, age, scale, angle, speed, color, kind, flag, phase = (
                    SOURCE.unpack_from(data, base)
                )
                x, y = struct.unpack_from("<ff", xy, addr - VECTORS)
                yield (angle, x, y, speed, age, color, kind, phase, i, scale, flag)


SOURCE = struct.Struct("<I8xIf4xd8xf16xi4xI4xB7xI")
SHOT = struct.Struct("<dfffiiiiifi")
HEADER = struct.Struct("<ffii")
HERE = Path(__file__).resolve().parent


def check(exe, slot, difficulty, seed, frames):
    game = Game(exe)
    game.setup(difficulty, seed)
    routine = (0x433390, 0x434190, 0x434BF0, 0x435CD0, 0x436DD0, 0x437340)[slot]
    cmd = [
        "luajit",
        str(HERE / "le01_trace.lua"),
        str(slot),
        str(difficulty),
        str(seed),
        str(frames),
    ]
    total = peak = draws = 0
    with subprocess.Popen(cmd, cwd=HERE.parents[1], stdout=subprocess.PIPE) as process:
        try:
            for t in range(frames):
                game.tick(routine, t)
                x, y, count, calls = HEADER.unpack(process.stdout.read(HEADER.size))
                if (x, y, calls) != (*game.get(POS, "ff"), len(game.random)):
                    raise AssertionError(
                        f"tick {t}: Lua {(x, y, calls)} vs source {game.get(POS, 'ff'), len(game.random)}"
                    )
                if not 0 <= count <= CAPACITY:
                    raise ValueError(f"tick {t}: invalid trace length {count}")
                for maximum, drawn in game.random:
                    if (maximum, drawn) != struct.unpack("<II", process.stdout.read(8)):
                        raise AssertionError(f"tick {t}: RNG result mismatch")
                states = SHOT.iter_unpack(process.stdout.read(count * SHOT.size))
                for expected, actual in zip(game.shots(), states, strict=True):
                    if (
                        expected[1:] != actual[1:]
                        or not abs(expected[0] - actual[0]) <= 1e-12
                    ):
                        raise AssertionError(
                            f"tick {t}: source {expected} vs Lua {actual}"
                        )
                total += count
                peak = max(peak, count)
                draws += calls
            if process.stdout.read() or process.wait():
                raise RuntimeError("Unexpected Lua trace termination")
        finally:
            if process.poll() is None:
                process.kill()
    print(
        f"slot={slot} difficulty={difficulty} ticks={frames} samples={total} peak={peak} rng={draws}",
        flush=True,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--ticks", type=int, default=3600)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--slot", type=int, choices=range(6))
    parser.add_argument("--difficulty", type=int, choices=range(4))
    args = parser.parse_args()
    if not 1 <= args.ticks <= 3600 or not 0 <= args.seed < 2**32:
        parser.error("ticks must be 1..3600 and seed must be unsigned 32-bit")
    source = read_game(args.source)
    for attack in range(6) if args.slot is None else [args.slot]:
        for level in range(4) if args.difficulty is None else [args.difficulty]:
            check(source, attack, level, args.seed, args.ticks)
