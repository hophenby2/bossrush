"""Local, version-locked game logic reference for Le01 1.20a. No game process or data archive."""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
from pathlib import Path
from zipfile import ZipFile

from unicorn import (
    UC_ARCH_X86,
    UC_HOOK_CODE,
    UC_MODE_32,
    UC_PROT_EXEC,
    UC_PROT_READ,
    UC_PROT_WRITE,
    Uc,
)
from unicorn.x86_const import (
    UC_X86_REG_EAX,
    UC_X86_REG_ECX,
    UC_X86_REG_EIP,
    UC_X86_REG_ESP,
    UC_X86_REG_FPCW,
    UC_X86_REG_MXCSR,
)

DIGEST = "598752993abdd13a25ac9d0e3a1a5f581f6a1e4d455e418efc3ca0ff2944cf36"
MANAGER = 0x2000000
STACK = 0x21FF000
END = 0x400100


def read_game(path: Path) -> bytes:
    if path.suffix.lower() == ".zip":
        with ZipFile(path) as game:
            (exe,) = [
                f for f in game.namelist() if f.split("/")[-1].lower() == "le01.exe"
            ]
            data = game.read(exe)
    else:
        data = path.read_bytes()
    return data


class Reference:
    """Only the numeric routines of this specific build. All addresses are guest addresses."""

    digest = DIGEST
    stages = 7
    table_offsets = (0x38A0, 0x174, 0x624, 0xAD4, 0xF84)
    sections = (
        (0x401000, 0x400, 0x3B516A),
        (0x7B7000, 0x3B5600, 0x9ACF6),
        (0x852000, 0x450400, 0x199C00),
    )
    memset = 0x6C9B80
    assign, init, end_init = 0x432EB0, 0x42CE40, 0x42EA0A

    def __init__(self, exe: bytes):
        if hashlib.sha256(exe).hexdigest() != self.digest:
            raise ValueError("Unsupported executable. Expected SHA-256 " + self.digest)
        vm = self.vm = Uc(UC_ARCH_X86, UC_MODE_32)
        rw = UC_PROT_READ | UC_PROT_WRITE
        vm.mem_map(0, 0x1000, rw)  # x86 exception list
        const, data = self.sections[1][0], self.sections[2][0]
        vm.mem_map(0x400000, const - 0x400000, UC_PROT_READ | UC_PROT_EXEC)
        vm.mem_map(const, data - const, UC_PROT_READ)
        vm.mem_map(data, 0xF60000 - data, rw)
        vm.mem_map(MANAGER, 0x200000, rw)
        for base, offset, size in self.sections:
            vm.mem_write(base, exe[offset : offset + size])
        vm.reg_write(UC_X86_REG_FPCW, 0x37F)
        vm.reg_write(UC_X86_REG_MXCSR, 0x1F80)
        vm.hook_add(UC_HOOK_CODE, self._fill, begin=self.memset, end=self.memset)

    def put(self, addr, fmt, *args):
        self.vm.mem_write(addr, struct.pack("<" + fmt, *args))

    def get(self, addr, fmt="i"):
        return struct.unpack(
            "<" + fmt, self.vm.mem_read(addr, struct.calcsize("<" + fmt))
        )

    def _fill(self, vm, address, size, data):
        sp = vm.reg_read(UC_X86_REG_ESP)
        ret, dest, val, count = self.get(sp, "4I")
        if count > 0x1000 or not STACK - 0x2000 <= dest <= STACK - count:
            raise ValueError("Unexpected table initialization")
        vm.mem_write(dest, bytes([val]) * count)
        vm.reg_write(UC_X86_REG_EAX, dest)
        vm.reg_write(UC_X86_REG_ESP, sp + 4)
        vm.reg_write(UC_X86_REG_EIP, ret)

    def call(self, address, receiver=MANAGER, end=END, args=()):
        vm = self.vm
        vm.reg_write(UC_X86_REG_ECX, receiver)
        vm.reg_write(UC_X86_REG_ESP, STACK)
        self.put(STACK, "I" * (1 + len(args)), END, *args)
        try:
            vm.emu_start(address, end, timeout=2_000_000)
        except Exception as exc:
            raise RuntimeError(
                f"Le01 {address:#x} stopped at {vm.reg_read(UC_X86_REG_EIP):#x}"
            ) from exc
        if vm.reg_read(UC_X86_REG_EIP) != end:
            raise RuntimeError(f"Le01 {address:#x} timed out")

    def table(self, character, difficulty):
        self.vm.mem_write(MANAGER, bytes(0x4000))
        self.put(MANAGER + 0x2C, "2i", character, difficulty)
        self.call(self.assign)
        # Stop before the first DxLib file call, after all numeric tables were assigned.
        self.call(self.init, end=self.end_init)
        for stage in range(1, self.stages + 1):
            for slot in range(30):
                index = stage * 30 + slot
                fn, hp, limit, value, effect = (
                    self.get(MANAGER + base + 4 * index)[0]
                    for base in self.table_offsets
                )
                if fn:
                    yield stage, slot, hex(fn), hp, limit, value, effect

    def enemy_tables(self):
        tables = {}
        for name, fn, offset in (
            ("enemy_move", 0x493710, 0x244),
            ("enemy_fire", 0x49C8A0, 0x3D4),
            ("bullet_move", 0x49B070, 0x564),
        ):
            self.vm.mem_write(MANAGER, bytes(0x4000))
            self.call(fn)
            entries = self.get(MANAGER + offset, "100I")
            tables[name] = {i: hex(addr) for i, addr in enumerate(entries) if addr}
        return tables


def spell_filename(stage, character, ordinal, difficulty):
    # 42ea40..42ea94. Stage 3 uses the character even when two scripts are identical.
    if stage == 3:
        return f"spell_3_{character}_{ordinal}_{difficulty}.txt"
    return f"spell_{stage}_{ordinal}_{0 if stage == 7 else difficulty}.txt"


def catalogue(path: Path):
    ref = Reference(read_game(path))
    with ZipFile(path) as archive:
        names = {
            f.split("/")[-1]: archive.read(f).decode("utf-16").strip()
            for f in archive.namelist()
            if "/text_dat/spell_name/spell_" in "/" + f and f.endswith(".txt")
        }
    rows, used = [], set()
    # 47ff1f selects 4 normal levels or 2/3 Extra choices. 480b60 adds 4 on Extra.
    # Enumerate parameter combinations, including locked choices, without using a save.
    for character in range(3):
        for difficulty in range(7):
            ordinal = [0] * 8
            for stage, slot, routine, hp, limit, value, effect in ref.table(
                character, difficulty
            ):
                if (difficulty >= 4) != (stage == 7):
                    continue
                middle, final, _ = ref.get(MANAGER + 0x1434 + stage * 12, "3i")
                row = {
                    "character": character,
                    "difficulty": difficulty,
                    "stage": stage,
                    "slot": slot,
                    "routine": routine,
                    "hp": hp,
                    "timer": limit,
                    "value": value,
                    "spell_effect": effect,
                }
                if slot > final:
                    row["section"] = "after_end"
                else:
                    row["section"] = "midboss" if slot <= middle else "boss"
                    # 42f5c0 advances the spell name cursor only for positive effect IDs.
                    if effect > 0:
                        file = spell_filename(
                            stage, character, ordinal[stage], difficulty
                        )
                        row["source_name"] = file
                        row["name"] = names[file]
                        ordinal[stage] += 1
                        used.add(file)
                rows.append(row)
    if len(used) != 185 or used != names.keys():
        raise ValueError(f"Unexpected spell names: {sorted(used ^ names.keys())}")
    return {
        "source": "Le01.exe 1.20a",
        "sha256": DIGEST,
        "boss": rows,
        "dispatch": ref.enemy_tables(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path)
    parser.add_argument("--output", type=Path, help="Create a new local JSON catalogue")
    args = parser.parse_args()
    result = catalogue(args.zip)
    rows = result["boss"]
    active = [r for r in rows if r["section"] != "after_end"]
    print(
        f"{len(rows)} parameter rows, {len(active)} through boss end markers, "
        f"{len({r['routine'] for r in active})} routines, "
        f"{len({r['source_name'] for r in active if 'name' in r})} name files"
    )
    for name, entries in result["dispatch"].items():
        unique = set(entries.values()) - {"0x49afd0"}  # empty return
        print(
            f"{name}: {len(entries)} slots, {len(unique)} distinct non-empty routines"
        )
    if args.output:
        with args.output.open("x", encoding="utf-8") as target:
            json.dump(result, target, ensure_ascii=False, indent=2)
            target.write("\n")


if __name__ == "__main__":
    main()
