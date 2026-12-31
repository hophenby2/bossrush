"""Import the verified render surfaces and short sound effects of Le01/02 1.20a and Le03 1.21a.
Only the stock executable loads its game archive. Captures stay local.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
import wave
from pathlib import Path

from build_mac import prepare
from import_game import GAMES, ROOT
from observe import SCENE, TOOLS, sandbox

SOURCES = json.loads((TOOLS / "media_sources.json").read_text())
HUD = json.loads((TOOLS / "hud_sources.json").read_text())
# Ranks select the small nameplate. Le01 selects the frame by pilot as well.
HUD_ROUTES = ("10", "12", "11", "10", "70", "70", "70")
STAR_SHA256 = "f5d1b1901a511682925651d76ac6296d7d366ba9e21e4a14ce0400caa871537c"
TRACER = {
    "bin/apitrace.exe": "9d4975242b584ec3c360fb897107aead54cb9d8a166feed47c86170f4dad5b24",
    "lib/wrappers/d3d9.dll": "66594e8d80a29bb04566240244b496bb652f75ef4aad6e567b0c216f17f5c508",
}
# Call to SetUseASyncLoadFlag at boot, end of menu, test route, first update.
SITES = {
    1: (0x4BDE27, 0x4BEE87, 0x4BF025, SCENE[1][1]),
    2: (0x4B1B27, 0x4B2B97, 0x4B2D35, SCENE[2][1]),
    3: (0x4D7CD7, 0x4D8D59, 0x4D8F33, SCENE[3][1]),
}
# Include both third-stage bosses and every selectable shooter.
ROUTES = {
    1: ("10", "21", "30", "31", "41", "52", "60", "70"),
    2: ("11", "12", "20", "30", "33", "41", "50", "61", "70"),
    3: ("10", "21", "32", "43", "40", "41", "42", "50", "60", "70", "80"),
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def setup(root, api):
    for name, expected in TRACER.items():
        if sha(api / name) != expected:
            raise ValueError("Use the unmodified apitrace win32 15.0.1 release")
    subprocess.run(
        [
            "x86_64-w64-mingw32-g++",
            "-static",
            "-std=c++17",
            "-O2",
            "-municode",
            TOOLS / "window.cpp",
            "-o",
            root / "ui.exe",
        ],
        check=True,
    )
    symbols = root / "device.def"
    symbols.write_text(
        "EXPORTS\nDirectSoundEnumerateW=DirectSoundEnumerateW@8\nDllGetClassObject=DllGetClassObject@12\n"
    )
    subprocess.run(
        [
            "i686-w64-mingw32-g++",
            "-static",
            "-std=c++17",
            "-O2",
            "-shared",
            TOOLS / "sound_output.cpp",
            symbols,
            "-ldxguid",
            "-luuid",
            "-o",
            root / "output.dll",
        ],
        check=True,
    )
    wine = sandbox(root)
    prefix = root / "wine"
    if prefix.exists() or Path(os.environ["WINEPREFIX"]) != prefix:
        raise ValueError("An empty private Wine prefix is required")
    subprocess.run([*wine, "wineboot", "-i"], cwd=root, check=True, timeout=180)
    # Install the test endpoint only inside the newly created disposable prefix.
    device = prefix / "drive_c/windows/syswow64/dsound.dll"
    if not device.parent.resolve().is_relative_to(root):
        raise ValueError("Unexpected output location")
    os.replace(root / "output.dll", device)
    # The sandbox can read its temporary directory, not an arbitrary tool cache.
    (root / "bin").mkdir()
    shutil.copy2(api / "bin/apitrace.exe", root / "bin/apitrace.exe")
    return wine


def capture(wine, folder, n, route, rank=None):
    boot = route == "00"
    start, menu, select, first = SITES[n]
    sites = (start, menu) if boot else (select, first)
    env = dict(
        os.environ,
        TRACE_FILE="game.trace",
        BR_LE_OUTPUT="3" if n == 3 else "1",
        WINEDLLOVERRIDES=(
            "mscoree,mshtml,winecoreaudio.drv,xaudio2_8,xaudio2_7=;d3d9=n,b;dsound="
            + ("n" if boot else "b")
        ),
    )
    log = folder / "observe.log"
    pid = driver = None
    with log.open("wb") as trace, (folder / "ui.log").open("wb") as ui:
        proc = subprocess.Popen(
            [*wine, "winedbg", f"Le0{n}.exe"],
            cwd=folder,
            env=env,
            stdin=subprocess.PIPE,
            stdout=trace,
            stderr=trace,
        )
        try:

            def send(*lines):
                proc.stdin.write(("\n".join(lines) + "\n").encode())
                proc.stdin.flush()

            def wait(pattern):
                end = time.monotonic() + 150
                while time.monotonic() < end:
                    text = log.read_text(errors="replace")
                    m = re.search(pattern, text)
                    if m:
                        return m
                    if proc.poll() is not None or "Unhandled exception" in text:
                        break
                    time.sleep(0.1)
                raise RuntimeError((n, route, pattern, text[-360:]))

            pid = wait(r"WineDbg starting on pid ([0-9a-f]+)").group(1)
            driver = subprocess.Popen(
                [*wine, "../ui.exe", "--scene-test", pid],
                cwd=folder,
                env=env,
                stdout=ui,
                stderr=ui,
            )
            send(*(f"break *{a:#x}" for a in sites), "cont")
            wait(f"Stopped on breakpoint 1 at 0x0*{sites[0]:x}")
            if boot:
                # One synchronous menu load for a stable order of the short SE requests.
                send("set *(unsigned int*)($esp+0) = 0", "cont")
            else:
                stage, pilot = map(int, route)
                if rank is None:
                    rank = 4 if stage >= 7 else 0
                send(
                    f"set *(unsigned int*)($edi+0x30) = {stage}",
                    f"set *(unsigned int*)($edi+0x34) = {rank}",
                    f"set *(unsigned int*)($edi+0x38) = {pilot}",
                    "cont",
                )
            wait(f"Stopped on breakpoint 2 at 0x0*{sites[1]:x}")
            if not boot:
                send("x/2x $ecx+0x2a4" if n == 3 else "x/2x $ecx+0x23c")
                wait(rf"0x[0-9a-f]+: +0000000{rank} 0000000{stage}")
                send("detach")
            send("quit")
            proc.wait(timeout=15)
            if not boot:
                time.sleep(2)
        finally:
            if proc.poll() is None:
                try:
                    send("quit")
                except BrokenPipeError:
                    pass
            if pid:
                subprocess.run(
                    [*wine, "taskkill", "/F", "/PID", str(int(pid, 16))],
                    cwd=folder,
                    stdout=ui,
                    stderr=ui,
                    timeout=15,
                    check=False,
                )
            if proc.poll() is None:
                proc.wait(timeout=15)
            if driver:
                try:
                    driver.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    driver.terminate()


def surfaces(wine, api, folder, star=None):
    # Trace files can end mid-frame when the isolated session stops. Only accept
    # complete level-zero BGRA uploads matching both the pitch and content digest.
    def dump(path, *args):
        with path.open("wb") as out:
            subprocess.run(
                [
                    *wine,
                    api / "bin/apitrace.exe",
                    "dump",
                    "--color=never",
                    *args,
                    "game.trace",
                ],
                cwd=folder,
                stdout=out,
                check=True,
                timeout=180,
            )

    calls = folder / "surfaces.txt"
    dump(calls, "--grep=::(LockRect|UnlockRect)")
    if star is not None and not star.exists():
        # DxLib uploads the star as a 13x13 glyph in a 64x64 A1R5G5B5 tile.
        # The glyph's cache slot varies between routes, so match only its mask.
        candidates = []
        for line in calls.read_text().splitlines():
            tile = re.match(
                r"(\d+) IDirect3DSurface9::LockRect.*?Pitch = 1024,.*?left = (\d+), top = (\d+), right = (\d+), bottom = (\d+)",
                line,
            )
            if tile:
                number, x, y, right, bottom = map(int, tile.groups())
                if right - x == 64 and bottom - y == 64:
                    candidates.append(str(number + 1))
        if candidates:
            dump(folder / "tiles.txt", "--blobs", "--calls=" + ",".join(candidates))
        for number in candidates:
            tile = folder / f"blob_call{number}.bin"
            if not tile.is_file() or tile.stat().st_size != 63 * 1024 + 128:
                continue
            raw = tile.read_bytes()
            mask = bytes(
                255 if raw[1024 * y + 2 * x + 1] & 128 else 0
                for y in range(1, 14)
                for x in range(1, 14)
            )
            if hashlib.sha256(mask).hexdigest() == STAR_SHA256:
                rgba = b"".join(bytes((255, 255, 255, pixel)) for pixel in mask)
                subprocess.run(
                    [
                        "magick",
                        "-size",
                        "13x13",
                        "-depth",
                        "8",
                        "rgba:-",
                        "-strip",
                        "PNG32:" + str(star),
                    ],
                    input=rgba,
                    check=True,
                )
                break
    locks = {}
    transfers = {}
    for line in calls.read_text().splitlines():
        m = re.match(
            r"\d+ IDirect3DTexture9::LockRect\(this = (\w+), Level = 0,.*?Pitch = (\d+),.*?left = 0, top = 0, right = (\d+), bottom = (\d+)",
            line,
        )
        if m:
            locks[m[1]] = tuple(map(int, m.groups()[1:]))
        u = re.match(
            r"(\d+) IDirect3DTexture9::UnlockRect\(this = (\w+), Level = 0", line
        )
        if u and u[2] in locks:
            pitch, w, h = locks.pop(u[2])
            if pitch >= w * 4:
                transfers[int(u[1]) - 1] = (pitch, w, h)
    if not transfers:
        raise ValueError("No complete texture uploads")
    dump(folder / "transfer.txt", "--blobs", "--calls=" + ",".join(map(str, transfers)))
    for call, (pitch, w, h) in transfers.items():
        blob = folder / f"blob_call{call}.bin"
        if blob.is_file() and blob.stat().st_size == pitch * h:
            yield blob, w, h, pitch


def graphics(output, missing, uploads):
    for blob, w, h, pitch in uploads:
        digest = sha(blob)
        names = [name for name, expected in missing.items() if digest == expected]
        for name in names:
            subprocess.run(
                [
                    "magick",
                    "-size",
                    f"{pitch // 4}x{h}",
                    "-depth",
                    "8",
                    "bgra:" + str(blob),
                    "-crop",
                    f"{w}x{h}+0+0",
                    "+repage",
                    "-strip",
                    "PNG32:" + str(output / f"{name}.png"),
                ],
                check=True,
            )
            missing.pop(name)


def effects(output, folder, n):
    info = {}
    for line in (folder / "audio.txt").read_text().splitlines():
        if line.startswith("effect "):
            slot, size, channels, hz, bits, cap = map(int, line.split()[1:])
            if size == cap and bits in (16, 24):
                info[slot] = (channels, hz, bits)
    for i, (effect, name, digest) in enumerate(SOURCES[str(n)]["effects"]):
        slot = 5 + i * 3
        channels, hz, bits = info[slot]
        # DxLib creates three independent buffers for overlapping instances.
        for k in range(slot, slot + 3):
            if (
                info[k] != (channels, hz, bits)
                or sha(folder / f"effect{k}.pcm") != digest
            ):
                raise ValueError(f"{name} did not match original slot {k}")
        with wave.open(str(output / f"se{effect}.wav"), "wb") as out:
            out.setparams((channels, 2, hz, 0, "NONE", "not compressed"))
            data = (folder / f"effect{slot}.pcm").read_bytes()
            if bits == 24:
                # The third shot effect uses little-endian 24-bit PCM.
                pcm = bytearray(len(data) // 3 * 2)
                pcm[::2], pcm[1::2] = data[1::3], data[2::3]
                data = pcm
            out.writeframes(data)


def publish(output, game, missing):
    if missing:
        raise ValueError(f"Le0{game} missing original images {sorted(missing)}")
    dest = ROOT / f"Resources/LenEn/Le0{game}"
    if not (dest / "catalog.lua").is_file():
        raise ValueError("Run import_game.py first")
    target = dest / "media"
    target.mkdir(exist_ok=True)
    for f in output.iterdir():
        if f.is_file():
            shutil.copyfile(f, target / f.name)
    (target / "ready.lua").write_text("return 1\n")
    print(
        f"Le0{game}",
        len(SOURCES[str(game)]["graphics"]),
        "textures,",
        len(SOURCES[str(game)]["effects"]),
        "effect slots",
    )


def install(api, archive, hud_only=False):
    with tempfile.TemporaryDirectory(prefix="br-lenen-media-") as td:
        root = Path(td).resolve()
        app, code = prepare(archive, root)
        n = int(code[-1])
        original = app / "Contents/Resources/game"
        if sha(original / f"{code}.exe") != GAMES[n][0].digest:
            version = "1.21a" if n == 3 else "1.20a"
            raise ValueError(f"Expected the original {code} {version} package")
        wine = setup(root, api)
        output = root / "media"
        output.mkdir()
        missing = {} if hud_only else SOURCES[str(n)]["graphics"].copy()
        hud = root / "hud"
        hud.mkdir()
        remaining = HUD[str(n)].copy()
        star = hud / "star.png"
        routes = [] if hud_only else [(None, r) for r in ("00", *ROUTES[n])]
        routes.extend(
            enumerate(
                ("10", "21", "32", "43", "70", "80", "72") if n == 3 else HUD_ROUTES
            )
        )
        for rank, route in routes:
            if (
                rank is not None
                and f"mode{rank}" not in remaining
                and star.exists()
                and not any(k.startswith("frame") for k in remaining)
            ):
                continue
            with tempfile.TemporaryDirectory(dir=root) as temp:
                folder = Path(temp)
                for p in original.iterdir():
                    if p.is_file():
                        os.link(p, folder / p.name)
                    else:
                        shutil.copytree(p, folder / p.name)
                (folder / "out").mkdir()
                (folder / "save_dat").mkdir()
                shutil.copyfile(api / "lib/wrappers/d3d9.dll", folder / "d3d9.dll")
                capture(wine, folder, n, route, rank)
                if route == "00":
                    effects(output, folder / "out", n)
                uploads = list(
                    surfaces(wine, root, folder, star if route != "00" else None)
                )
                if missing:
                    graphics(output, missing, uploads)
                graphics(hud, remaining, uploads)
                print(
                    code,
                    route,
                    rank,
                    len(missing),
                    len(remaining),
                    "remaining",
                    flush=True,
                )
        if remaining or not star.exists():
            raise ValueError(
                f"Le0{n} HUD incomplete: {sorted(remaining)}, star={star.exists()}"
            )
        if not hud_only:
            publish(output, n, missing)
        dest = ROOT / f"Resources/LenEn/Le0{n}"
        if not (dest / "catalog.lua").is_file():
            raise ValueError("Run import_game.py first")
        shutil.copytree(hud, dest / "hud", dirs_exist_ok=True)
        (dest / "hud/ready.lua").write_text("return 1\n")
        print(code, len(HUD[str(n)]) + 1, "HUD textures")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apitrace", required=True, type=Path)
    parser.add_argument(
        "--hud-only",
        action="store_true",
        help="Refresh only original sequence HUD assets",
    )
    parser.add_argument("archives", type=Path, nargs="+")
    args = parser.parse_args()
    for archive in args.archives:
        install(args.apitrace.resolve(), archive, args.hud_only)
