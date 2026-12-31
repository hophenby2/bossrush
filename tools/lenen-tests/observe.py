"""Measure live gameplay properties at the first enemy update of each supported scene.

Only the stock game opens its own game data. No archive parser. The debugger
observes the numeric enemy instances the game constructs for a test scene.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
import time
from pathlib import Path

from build_mac import prepare
from import_game import GAMES, ROOT

TOOLS = Path(__file__).resolve().parent
SCENE = {1: (0x492450, 0x492E60), 2: (0x486150, 0x486B50), 3: (0x49B180, 0x49BCE0)}


def scenes(n):
    for rank in (1, 0, 2, 3):
        for stage in range(1, 7):
            yield (n, stage, rank, 0)
    for route in range(2 if n == 1 else 1):
        yield (n, 7, 4, route)
    if n == 3:
        yield (n, 8, 4, 0)


def fields(i):
    # Position, speed, collision radius, type, index and flag, activation
    # frame, shot delay, HP, motion/attack IDs and their numerical arguments.
    base = f"(*(unsigned int*)(*(unsigned int*)$ecx+{i * 4}))"
    yield f"x/2x *(unsigned int*){base}"
    for count, off in [(1, 0x28), (1, 0x38), (3, 0x44), (8, 0x58), (8, 0x7C)]:
        yield f"x/{count}x {base}+{off:#x}"


def integers(lines):
    for line in lines.splitlines():
        line = line.replace("Wine-dbg>", "")
        if re.fullmatch(r"(?:0x[0-9a-fA-F]+:)?(?: +[0-9a-fA-F]{8})+\s*", line):
            yield from (int(w, 16) for w in line.split(":")[-1].split())


def decode(values, count, game=1):
    if len(values) != count * 23:
        raise RuntimeError(f"incomplete observation: {len(values)}, {count}")
    rows = []
    for i in range(count):
        v = values[i * 23 : i * 23 + 23]
        x, y, speed, radius = struct.unpack("<4f", struct.pack("<4I", *v[:4]))
        kind, idx, flag = v[4:7]
        tick, delay, hp, maximum, move, fire, a, b = v[7:15]
        fire = fire if fire < 0x80000000 else fire - 0x100000000
        if (
            i != idx
            or hp != maximum
            or move >= (150 if game == 3 else 100)
            or not -1 <= fire < (100 if game == 3 else 81)
            or tick > 100000
            or radius <= 0
        ):
            raise ValueError((i, idx, tick, delay, hp, maximum, move, fire, kind))
        params = struct.unpack("<f7i", struct.pack("<8I", *v[15:23]))
        rows.append(
            {
                "index": i,
                "time": tick,
                "x": x,
                "y": y,
                "speed": speed,
                "radius": radius,
                "kind": kind,
                "solid": flag & 255,
                "delay": delay,
                "hp": hp,
                "move": move,
                "fire": fire,
                "args": [a, b, *params],
            }
        )
    return rows


def observe(root, wine, key):
    n, stage, rank, route = key
    label = "-".join(map(str, key))
    work = root / label
    work.mkdir(parents=True, exist_ok=True)
    source = root / f"le{n}"
    for p in source.iterdir():
        if p.name == "save_dat":
            continue
        dst = work / p.name
        if not dst.exists():
            if p.is_file():
                os.link(p, dst)
            else:
                shutil.copytree(p, dst)
    (work / "save_dat").mkdir(exist_ok=True)
    program = f"Le0{n}.exe"
    if hashlib.sha256((work / program).read_bytes()).hexdigest() != GAMES[n][0].digest:
        raise ValueError("Wrong game version")
    init, frame = SCENE[n]
    out = work / "observations.log"
    pid = None
    helper = None
    with out.open("wb") as trace, (work / "window.log").open("wb") as ui:
        proc = subprocess.Popen(
            [*wine, "winedbg", program],
            cwd=work,
            stdin=subprocess.PIPE,
            stdout=trace,
            stderr=trace,
        )
        try:

            def send(lines):
                proc.stdin.write(("\n".join(lines) + "\n").encode())
                proc.stdin.flush()

            def wait(pattern):
                limit = time.monotonic() + 130
                while time.monotonic() < limit:
                    output = out.read_text(errors="replace")
                    m = re.search(pattern, output)
                    if m:
                        return m
                    if "has terminated" in output or proc.poll() is not None:
                        break
                    time.sleep(0.1)
                raise RuntimeError((label, output[-330:]))

            pid = wait(r"WineDbg starting on pid ([0-9a-f]+)").group(1)
            helper = subprocess.Popen(
                [*wine, "../ui.exe", "--scene-test", pid],
                cwd=work,
                stdout=ui,
                stderr=ui,
            )
            # Select just the test stage, rank and route, leaving saves alone.
            send([f"break *{init:#x}", "cont"])
            wait(r"Stopped on breakpoint 1 at 0x0*" + format(init, "x"))
            send(
                [
                    f"set *(unsigned int*)($esp+8) = {stage}",
                    f"set *(unsigned int*)($esp+12) = {rank}",
                    f"set *(unsigned int*)($esp+16) = {route}",
                    f"break *{frame:#x}",
                    "cont",
                ]
            )
            wait(r"Stopped on breakpoint 2 at 0x0*" + format(frame, "x"))
            send(["x/2x $ecx", "x/2x $ecx+0x2a4" if n == 3 else "x/2x $ecx+0x23c"])
            wait(
                r"(?s)Stopped on breakpoint 2.*?0x[0-9a-f]+: +[0-9a-f]{8} [0-9a-f]{8}.*?0x[0-9a-f]+: +[0-9a-f]{8} [0-9a-f]{8}"
            )
            begin, end, gotrank, gotstage = list(
                integers(out.read_text().split("Stopped on breakpoint 2")[-1])
            )
            # 1.21a has a 250-tick introduction and no mobs in the hidden Extra.
            if (
                n == 3
                and stage == 8
                and begin == end
                and (gotrank, gotstage) == (rank, stage)
            ):
                send(["quit"])
                proc.wait(timeout=15)
                return []
            if (
                not 0 < end - begin <= 4 * 4096
                or (end - begin) % 4
                or (gotrank, gotstage) != (rank, stage)
            ):
                raise RuntimeError(
                    (label, "unexpected stage frame", gotrank, gotstage, end - begin)
                )
            count = (end - begin) // 4
            send([command for i in range(count) for command in fields(i)] + ["quit"])
            proc.wait(timeout=80)
            values = list(
                integers(out.read_text().split("Stopped on breakpoint 2")[-1])
            )[4:]
            return decode(values, count, n)
        finally:
            if proc.poll() is None:
                try:
                    proc.stdin.write(b"quit\n")
                    proc.stdin.flush()
                except BrokenPipeError:
                    pass
            if pid:
                subprocess.run(
                    [*wine, "taskkill", "/F", "/PID", str(int(pid, 16))],
                    cwd=work,
                    stdout=ui,
                    stderr=ui,
                    timeout=15,
                    check=False,
                )
            if proc.poll() is None:
                proc.wait(timeout=10)
            if helper:
                try:
                    helper.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    helper.terminate()


def sandbox(root):
    os.environ.update(
        WINEPREFIX=str(root / "wine"),
        WINEDEBUG="-all",
        MVK_CONFIG_LOG_LEVEL="0",
        WINEDLLOVERRIDES="mscoree,mshtml,winecoreaudio.drv=",
    )
    return [
        "/usr/bin/sandbox-exec",
        "-D",
        f"USER_HOME={Path.home()}",
        "-D",
        f"DATA_ROOT={root}",
        "-D",
        f"RESOURCES={root}",
        "-D",
        f"PREFERENCES={Path.home()}/Library/Preferences",
        "-D",
        f"TEMP_ROOT={Path(tempfile.gettempdir()).resolve()}",
        "-D",
        f"WINE_SERVER=/private/tmp/.wine-{os.getuid()}",
        "-f",
        str(TOOLS / "game.sb"),
        shutil.which("wine"),
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, nargs="+")
    ap = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="br-lenen-scenes-") as td:
        root = Path(td).resolve()
        subprocess.run(
            [
                "x86_64-w64-mingw32-g++",
                "-std=c++17",
                "-municode",
                "-static",
                "-O2",
                TOOLS / "window.cpp",
                "-o",
                root / "ui.exe",
            ],
            check=True,
        )
        wine = sandbox(root)
        for archive in ap.archives:
            app, code = prepare(archive, root)
            n = int(code[-1])
            (app / "Contents/Resources/game").rename(root / f"le{n}")
            dst = ROOT / f".cache/lenen/{code}/observed"
            dst.mkdir(parents=True, exist_ok=True)
            for key in scenes(n):
                dest = dst / ("scene-" + "-".join(map(str, key)) + ".json")
                if dest.exists():
                    continue
                rows = observe(root, wine, key)
                temp = dest.with_suffix(".tmp")
                temp.write_text(json.dumps(rows, allow_nan=False))
                temp.replace(dest)
                print(key, len(rows), flush=True)
                shutil.rmtree(root / ("-".join(map(str, key))))


if __name__ == "__main__":
    main()
