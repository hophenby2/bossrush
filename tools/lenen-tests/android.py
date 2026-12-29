"""Exercise the installed diagnostic APK on a dedicated emulator with isolated saves."""

import argparse
import json
import subprocess
import time
from pathlib import Path

from headless import check_hud, continuous_tasks

PACKAGE = "org.bossrush.hd"
USER = "files/bossrush-six-validation/User"
FLAG = "files/official-six-validation"
DIAGNOSTIC = USER + "/android-diagnostics"
REQUEST = USER + "/lenen-request.json"
RESULT = USER + "/lenen.json"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial", required=True)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--game", type=int, choices=(1, 2), required=True)
    parser.add_argument(
        "--mode", choices=("practice", "sequence", "war"), default="practice"
    )
    parser.add_argument(
        "--id", type=int, help="Practice ID (defaults to the first Normal spell)"
    )
    parser.add_argument("--route", help="Sequence route key, e.g. le01_0_1")
    parser.add_argument("--fire", action="store_true")
    parser.add_argument("--track", action="store_true")
    parser.add_argument("--pilot", type=int)
    parser.add_argument("--test-bomb", action="store_true")
    parser.add_argument("--test-miss", action="store_true")
    parser.add_argument("--road-war", action="store_true")
    parser.add_argument("--timeout", type=int, default=900)
    args = parser.parse_args()
    if args.test_miss and (
        args.pilot is None or args.mode != "sequence" or args.test_bomb
    ):
        parser.error("--test-miss needs a sequence pilot and no --test-bomb")
    if (
        args.id is not None
        and args.mode != "practice"
        or args.route
        and args.mode != "sequence"
    ):
        parser.error("--id is for practice, --route is for sequence")
    request = {"game": args.game, "mode": args.mode, "complete": True}
    expected = optional = None
    if args.mode == "practice":
        request["id"] = (
            args.id if args.id is not None else (53 + args.game) * 10000 + 331
        )
        expected = [request["id"]]
    elif args.mode == "sequence":
        key = args.route or f"le{args.game:02}_0_1"
        request = next(
            (q for q in continuous_tasks(args.game) if q.get("key") == key), None
        )
        if request is None:
            parser.error(f"Unknown route {key}")
        expected = request.pop("expected")
        optional = request.pop("optional", None)
    request.update(fire=args.fire, track=args.track, steps=24)
    if args.pilot is not None:
        if args.mode == "war" or not 0 <= args.pilot < args.game + 2:
            parser.error("Choose a valid practice or sequence pilot")
        request["pilot"] = args.pilot
        request["testBomb"] = args.test_bomb
        request["testMiss"] = args.test_miss
    if args.road_war:
        if args.mode != "war":
            parser.error("Use --road-war with --mode war")
        request["road"] = True

    def shell(*words, data=None, check=True):
        return subprocess.run(
            [args.adb, "-s", args.serial, "shell", "-T", *words],
            input=data,
            check=check,
            capture_output=True,
            timeout=25,
        )

    def private(*words, **kwargs):
        return shell("run-as", PACKAGE, *words, **kwargs)

    if shell("getprop", "ro.kernel.qemu").stdout.strip() != b"1":
        raise RuntimeError("Use a dedicated Android emulator")
    private("mkdir", "-p", USER)
    shell("am", "force-stop", PACKAGE)
    saved = {
        path: private("cat", path, check=False)
        for path in (FLAG, DIAGNOSTIC, REQUEST, RESULT)
    }
    try:
        private("tee", FLAG, data=b"1")
        private("tee", DIAGNOSTIC, data=b"lenen")
        private("tee", REQUEST, data=json.dumps(request).encode())
        private("rm", "-f", RESULT)
        shell("am", "start", "-n", PACKAGE + "/.BossRushActivity")
        started = time.monotonic()
        deadline = started + args.timeout
        missing = 0
        while time.monotonic() < deadline:
            time.sleep(2)
            raw = private("cat", RESULT, check=False).stdout
            try:
                report = json.loads(raw)
            except json.JSONDecodeError:
                report = {}  # The app rewrites this file in place.
            if "passed" not in report:
                # A killed app can leave a valid-looking partial report forever.
                # Allow startup time and confirm the absence on two polls.
                if time.monotonic() - started >= 15:
                    pid = shell("pidof", PACKAGE, check=False)
                    missing = (
                        missing + 1
                        if pid.returncode == 1 and not pid.stdout.strip()
                        else 0
                    )
                    if missing >= 2:
                        history = shell(
                            "dumpsys", "activity", "exit-info", PACKAGE, check=False
                        )
                        detail = next(
                            (
                                line.strip()
                                for line in history.stdout.decode(
                                    "utf-8", "replace"
                                ).splitlines()
                                if "reason=" in line
                            ),
                            "exit reason unavailable",
                        )
                        raise RuntimeError(
                            f"Android process exited before completing {request}: {detail}"
                        )
                continue
            args.out.parent.mkdir(parents=True, exist_ok=True)
            args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
            print(report, flush=True)
            if not report["passed"] or "GL error=0" not in report["renderer"]:
                raise RuntimeError("Client validation failed")
            check_hud(request, report)
            ended = [
                c["id"] for c in report["cases"] if c.get("ended") and c["tick"] > 0
            ]
            if report.get("extension"):
                if report["extension"] != optional or not report.get("pilot"):
                    raise ValueError("Unexpected extension")
                expected = [*expected, optional]
            if not ended or (expected is not None and ended != expected):
                raise RuntimeError(f"Expected {expected}, finished {ended}")
            return
        raise TimeoutError(f"No final diagnostic report for {request}")
    finally:
        shell("am", "force-stop", PACKAGE)
        for path, old in saved.items():
            if old.returncode == 0:
                private("tee", path, data=old.stdout)
            else:
                private("rm", "-f", path)


if __name__ == "__main__":
    main()
