"""Smoke-test one source configuration per distinct Le01 boss function. No host game code."""

from __future__ import annotations

import argparse
import math
from pathlib import Path

from check_le01 import BOSS, BOUNDS, MANAGER, PLAYER, POOL, Game
from le01_source import catalogue, read_game
from unicorn import UC_HOOK_CODE, UC_PROT_READ, UC_PROT_WRITE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EIP, UC_X86_REG_ESP

OTHER = MANAGER + 0x7800
LASER = MANAGER + 0x8000
LASER_OBJECTS = MANAGER + 0x200000
LASER_LIMIT = 4096
FIELD = BOUNDS + 0x20


class Scene(Game):
    def __init__(self, exe, row):
        super().__init__(exe)
        self.setup(row["difficulty"], 42)
        self.put(0xEE5E1C, "I", 1)  # SCREEN_IMPACT singleton already initialized
        self.put(MANAGER + 4, "II", OTHER, FIELD)
        self.put(MANAGER + 0x14, "II", PLAYER + 8, LASER)
        self.put(PLAYER + 8, "I", PLAYER + 16)
        self.put(MANAGER + 0x20, "f", 448)
        self.put(MANAGER + 0x28, "ii", row["stage"], row["character"])
        self.call(0x432EB0)
        self.put(MANAGER + 0x387C, "I", MANAGER + 0x4000)
        self.call(0x42CDC0, MANAGER + 0x4000)
        self.put(FIELD, "4f", 32, 16, 416, 464)
        self.put(POOL + 0x10, "I", FIELD)
        self.put(BOSS + 8, "i", 1)
        self.put(BOSS + 0x44, "i", row["slot"])
        self.put(BOSS + 0x38, "f", 25)
        self.put(BOSS + 0x54, "5i", 1, row["hp"], row["hp"], 0, row["timer"])
        self.put(OTHER, "I", OTHER + 0x200)
        self.put(OTHER + 0xB4, "I", OTHER + 0x100)
        self.put(OTHER + 0x200, "ff", 192, 112)
        self.put(LASER, "I", FIELD)
        self.vm.mem_map(
            LASER_OBJECTS, LASER_LIMIT * 0x120, UC_PROT_READ | UC_PROT_WRITE
        )
        end = LASER + 0x100 + LASER_LIMIT * 4
        self.put(LASER + 4, "IIIi", LASER + 0x100, end, end, -1)
        for i in range(LASER_LIMIT):
            obj = LASER_OBJECTS + i * 0x120
            self.put(LASER + 0x100 + i * 4, "I", obj)
            self.put(obj, "II", obj + 0xB8, obj + 0xC0)
            self.put(obj + 0x58, "II", obj + 0xC8, obj + 0xE8)
        self.put(0xEE77BC, "I", 1)
        for fn in (0x486060, 0x40A770):
            self.vm.hook_add(UC_HOOK_CODE, self.skip_effect, begin=fn, end=fn)
        self.math_ticks = set()
        for fn in (0x402000, 0x6CCC4E):
            self.vm.hook_add(UC_HOOK_CODE, self.storage, begin=fn, end=fn)

    # 42c9e0 still executes the real removal. Item and screen effect output are not consumed.
    def skip_effect(self, vm, address, size, data):
        sp = vm.reg_read(UC_X86_REG_ESP)
        vm.reg_write(UC_X86_REG_ESP, sp + 12)
        vm.reg_write(UC_X86_REG_EIP, self.get(sp)[0])

    # The settings byte written by 477fe0 and the CRT's thread-local errno both need storage.
    # Keep the source math result, including any infinity or NaN, and report it to the caller.
    def storage(self, vm, address, size, data):
        sp = vm.reg_read(UC_X86_REG_ESP)
        if address == 0x6CCC4E:
            self.math_ticks.add(self.current_tick)
            vm.reg_write(UC_X86_REG_EAX, MANAGER + 0x190000)
        else:
            vm.reg_write(UC_X86_REG_EAX, MANAGER + 0x180000)
        vm.reg_write(UC_X86_REG_ESP, sp + 4)
        vm.reg_write(UC_X86_REG_EIP, self.get(sp)[0])

    def update(self, tick, limit):
        self.current_tick = tick
        self.random.clear()
        self.put(BOSS + 0xC, "i", tick)
        self.put(BOSS + 0x64, "i", limit - tick)
        self.put(PLAYER, "ff", 32 + abs(tick % 640 - 320), 400 - abs(tick % 160 - 80))
        if self.get(BOSS + 0x100)[0]:
            self.call(0x42F470, args=(BOSS,))
        self.call(0x42F8B0)
        if self.get(BOSS + 0x6C)[0] != tick + 1:
            raise AssertionError("Boss clock diverged")


def probe(source, row):
    scene = Scene(source, row)
    first_bad = None
    prefix = f"{row['stage']}/{row['slot']} {row['routine']} ticks={row['timer']}"
    for tick in range(row["timer"]):
        try:
            scene.update(tick, row["timer"])
        except (RuntimeError, AssertionError) as exc:
            raise RuntimeError(f"{prefix} failed at tick {tick}") from exc
        if scene.math_ticks and first_bad is None:
            invalid = sum(not all(map(math.isfinite, shot)) for shot in scene.shots())
            if invalid:
                first_bad = (tick, invalid)
    if scene.math_ticks:
        print(
            f"WARN {prefix} errno_ticks={len(scene.math_ticks)} first_nonfinite={first_bad}",
            flush=True,
        )
        return False
    print(f"OK {prefix}", flush=True)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path)
    parser.add_argument("--stage", type=int, choices=range(1, 8))
    parser.add_argument("--slot", type=int)
    args = parser.parse_args()
    if args.slot is not None and args.stage is None:
        parser.error("--slot requires --stage")
    source = read_game(args.zip)
    distinct = {}
    for row in catalogue(args.zip)["boss"]:
        if row["section"] == "after_end" or row["difficulty"] not in (1, 4):
            continue
        if args.stage is not None and args.stage != row["stage"]:
            continue
        if args.slot is not None and args.slot != row["slot"]:
            continue
        distinct.setdefault(row["routine"], row)
    if not distinct:
        parser.error("No matching attack")
    passed = sum(probe(source, row) for row in distinct.values())
    print(f"Completed {len(distinct)} routines, {passed} without CRT math warnings.")
    if passed != len(distinct):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
