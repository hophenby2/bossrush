"""Reproduce the HP unit used by the local Len'en project-player bridge."""

from __future__ import annotations

import argparse
from pathlib import Path

from check_le01 import BOSS, CORE, MANAGER, OBJECTS, POOL, POS, STRIDE, Game
from import_game import Le02, Le03, read_source


class Second(Game, Le02):
    allocate, release, effect = 0x6BE85F, 0x6BDF59, 0x404AA0
    rand_return = 0x4CFAE5
    effects_ready, sound_ready = 0xEDDFDC, 0xEDC6E0


class Third(Game, Le03):
    allocate, release, effect = 0x6EB0CF, 0x6EA7C8, 0x405830
    rand_return = 0x4FB5C8
    effects_ready, sound_ready = 0xF09594, 0xF07A30


def measure(path):
    number, exe, _ = read_source(path)
    game = {1: Game, 2: Second, 3: Third}[number](exe)
    # Player fire uses the pool at manager+8. A hit consumes the shot's core+0x5c damage.
    # All spawned shots count as hits. This excludes bombs and movement/aim losses.
    game.put(MANAGER + 8, "I", POOL)
    if number == 3:
        game.put(POOL, "I", 0x8673C4)
    game.put(BOSS + 0x7C, "i", 500)
    game.put(POS, "ff", 192, 380)
    count = damage = 0
    for tick in range(600):
        game.put(BOSS + 12, "i", tick)
        # Focus branches selected by 48993f, 47ae10 and 48c96b.
        game.call({1: 0x48A510, 2: 0x47BAF0, 3: 0x48D8D0}[number])
        for slot in range(game.get(POOL + 32)[0] + 1):
            core = OBJECTS + STRIDE * slot + CORE
            if game.get(core + 8)[0] == 1:
                count += 1
                damage += game.get(core + 0x5C)[0]
                game.put(core + 8, "I", 0)
    print(
        f"Le0{number} ticks=600 shots={count} damage={damage} modeled_dps={damage / 10}"
    )
    if (count, damage) != (3400, 100200 if number == 3 else 93000):
        raise AssertionError(
            "Review project health conversion in mod/GAME/ports/lenen/work.lua"
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, nargs="+")
    for archive in parser.parse_args().archive:
        measure(archive)
