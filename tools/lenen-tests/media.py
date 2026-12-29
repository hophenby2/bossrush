"""Import the verified render surfaces and short sound effects of Le01/02 1.20a.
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
TRACER = {
    "bin/apitrace.exe": "9d4975242b584ec3c360fb897107aead54cb9d8a166feed47c86170f4dad5b24",
    "lib/wrappers/d3d9.dll": "66594e8d80a29bb04566240244b496bb652f75ef4aad6e567b0c216f17f5c508",
}
# Call to SetUseASyncLoadFlag at boot, end of menu, test route, first update.
SITES = {
    1: (0x4BDE27, 0x4BEE87, 0x4BF025, SCENE[1][1]),
    2: (0x4B1B27, 0x4B2B97, 0x4B2D35, SCENE[2][1]),
}
# Include both third-stage bosses and every selectable shooter.
ROUTES = {
    1: ("10", "21", "30", "31", "41", "52", "60", "70"),
    2: ("11", "12", "20", "30", "33", "41", "50", "61", "70"),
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
    return wine


def capture(wine, folder, n, route):
    boot = route == "00"
    start, menu, select, first = SITES[n]
    sites = (start, menu) if boot else (select, first)
    env = dict(
        os.environ,
        TRACE_FILE="game.trace",
        BR_LE_OUTPUT="1",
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
                # One synchronous menu load for a stable order of the 53 SE requests.
                send("set *(unsigned int*)($esp+0) = 0", "cont")
            else:
                stage, pilot = map(int, route)
                send(
                    f"set *(unsigned int*)($edi+0x30) = {stage}",
                    f"set *(unsigned int*)($edi+0x34) = {4 if stage == 7 else 0}",
                    f"set *(unsigned int*)($edi+0x38) = {pilot}",
                    "cont",
                )
            wait(f"Stopped on breakpoint 2 at 0x0*{sites[1]:x}")
            if not boot:
                send("x/2x $ecx+0x23c")
                wait(rf"0x[0-9a-f]+: +0000000{4 if stage == 7 else 0} 0000000{stage}")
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


def surfaces(wine, api, folder):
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
        f"Le0{game}", len(SOURCES[str(game)]["graphics"]), "textures, 53 effect slots"
    )


def install(api, archive):
    with tempfile.TemporaryDirectory(prefix="br-lenen-media-") as td:
        root = Path(td).resolve()
        app, code = prepare(archive, root)
        n = int(code[-1])
        original = app / "Contents/Resources/game"
        if sha(original / f"{code}.exe") != GAMES[n][0].digest:
            raise ValueError("Expected the original 1.20a package")
        wine = setup(root, api)
        output = root / "media"
        output.mkdir()
        missing = SOURCES[str(n)]["graphics"].copy()
        for route in ("00", *ROUTES[n]):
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
                capture(wine, folder, n, route)
                if route == "00":
                    effects(output, folder / "out", n)
                graphics(output, missing, surfaces(wine, api, folder))
                print(code, route, len(missing), "remaining", flush=True)
        publish(output, n, missing)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apitrace", required=True, type=Path)
    parser.add_argument("archives", type=Path, nargs="+")
    args = parser.parse_args()
    for archive in args.archives:
        install(args.apitrace.resolve(), archive)
