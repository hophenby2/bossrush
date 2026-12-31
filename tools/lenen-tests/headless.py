"""Use an installed private macOS test app with isolated data for each Len'en test."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def continuous_tasks(game, match_pilot=False):
    # Read the imported catalogue independently of the client's route selection.
    catalog = ROOT / f"Resources/LenEn/Le{game:02}/catalog.lua"
    dump = "for _,r in ipairs(dofile(arg[1])) do print(r.character,r.rank,r.id,tostring(r.extension),r.stage) end"
    output = subprocess.check_output(
        ["luajit", "-", str(catalog)], input=dump, text=True
    )
    routes = {}
    extensions = {}
    hidden = {}
    seen = set()
    for line in output.splitlines():
        character, rank, card, extension, stage = line.split()
        card = int(card)
        if card in seen:
            raise ValueError(f"Duplicate catalogue ID {card}")
        seen.add(card)
        if game == 3 and stage == "8":
            hidden.setdefault((character, rank), []).append(card)
        elif extension == "true":
            extensions[character, rank] = card
            yield {
                "mode": "practice",
                "id": card,
                "game": game,
                "complete": True,
                "expected": [card],
                **({"pilot": int(character)} if match_pilot else {}),
            }
        else:
            routes.setdefault((character, rank), []).append(card)
    if not routes:
        raise ValueError(f"No routes in {catalog}")
    for (character, rank), cards in routes.items():
        bonus = hidden.get((character, rank))
        route = {
            "mode": "sequence",
            "key": f"le{game:02}_{character}_{rank}",
            "game": game,
            "complete": True,
            "phases": len(cards),
            "steps": 96,
            "max_frames": 300000,
            "expected": cards,
            "optional": bonus or extensions.get((character, rank)),
            **({"pilot": int(character)} if match_pilot else {}),
        }

        yield route
        if bonus:
            yield {
                **route,
                "chapter": "EX+α",
                "phases": len(bonus),
                "expected": bonus,
                "optional": None,
            }


def expected_route(expected, optional, data):
    if data.get("extension"):
        if data["extension"] != optional or not data.get("pilot"):
            raise ValueError("Unexpected extension")
        return [*expected, optional]
    if isinstance(optional, list):
        if data.get("gateSouls") is None:
            raise ValueError("Missing EX+α check")
        if data["gateSouls"] >= 1000:
            return [*expected, *optional]
    return expected


def check_hud(task, report):
    if task["mode"] != "sequence" or task.get("chapter"):
        return
    _, pilot, rank = task["key"].split("_")
    media = report["media"]
    if media.get("hudPilot") != task.get("pilot", int(pilot)) or media.get(
        "hudRank"
    ) != int(rank):
        raise ValueError(f"Wrong sequence panel for {task}: {media}")
    if task.get("capture") and not report.get("hudSnapshot"):
        raise ValueError(f"No spell HUD captured for {task}")
    if (
        task.get("capture")
        and report.get("extension")
        and not report.get("longClockSnapshot")
    ):
        raise ValueError(f"No extension clock captured for {task}")


def run(app, out, task, timeout):
    task = task.copy()
    expected = task.pop("expected", None)
    optional = task.pop("optional", None)
    key = task.get("id", task.get("key", "round") + "-" + task.get("chapter", "all"))
    if "pilot" in task:
        key = f"{key}-pilot{task['pilot']}"
    if task.get("road"):
        key = f"{key}-road"
    work = out / f"le{task['game']:02}-{task['mode']}-{key}"
    work.mkdir(parents=True)
    (work / "bossrush/User/lenen.json").unlink(missing_ok=True)
    config = work / "request.json"
    config.write_text(json.dumps(task))
    env = dict(
        os.environ,
        BOSSRUSH_MAC_DATA=str(work),
        BOSSRUSH_MAC_HEADLESS="1",
        BOSSRUSH_MAC_TEST="lenen",
        BOSSRUSH_MAC_CASE_CONFIG=str(config),
        BOSSRUSH_MAC_DIAGNOSTIC_SIZE="640x1080" if task.get("portrait") else "960x540",
    )
    env.pop("BOSSRUSH_MAC_LENEN_BOMB_INTERVAL", None)
    if task.get("bombInterval"):
        env["BOSSRUSH_MAC_LENEN_BOMB_INTERVAL"] = str(task["bombInterval"])
    with (work / "run.log").open("wb") as log:
        result = subprocess.run(
            [app / "Contents/MacOS/BossRushHD", "-ApplePersistenceIgnoreState", "YES"],
            cwd=work,
            env=env,
            timeout=timeout,
            check=False,
            stdout=log,
            stderr=subprocess.STDOUT,
        )
    report = work / "bossrush/User/lenen.json"
    data = json.loads(report.read_text()) if report.is_file() else {}
    print(work.name, result.returncode, str(data)[:480], flush=True)
    if expected is not None:
        ended = [
            c["id"]
            for c in data.get("cases", [])
            if c.get("ended") and c.get("tick", 0) > 0
        ]
        if data.get("passed"):
            expected = expected_route(expected, optional, data)
        if ended != expected:
            print(work.name, "expected", expected, "finished", ended, flush=True)
            return False
    if result.returncode or data.get("passed") is not True:
        return False
    check_hud(task, data)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--app", type=Path, default=ROOT / "macos/dist/Boss Rush HD.app"
    )
    parser.add_argument("--out", type=Path)
    parser.add_argument(
        "--mode", choices=["practice", "sequence", "war", "all"], default="all"
    )
    parser.add_argument("--game", type=int, choices=[1, 2, 3])
    parser.add_argument("--cases", nargs="+", type=int)
    parser.add_argument(
        "--full",
        action="store_true",
        help="All distinct boss functions, via chapter practice plus Le02's extension",
    )
    parser.add_argument(
        "--routes",
        action="store_true",
        help="Validate every continuous route and each practice-only extension",
    )
    parser.add_argument(
        "--route-pilots",
        action="store_true",
        help="Use each original shooter on its own routes and practice extensions",
    )
    parser.add_argument("--capture", action="store_true")
    parser.add_argument(
        "--portrait",
        action="store_true",
        help="Exercise portrait rendering in the hidden Mac client",
    )
    parser.add_argument("--fire", action="store_true")
    parser.add_argument(
        "--track",
        action="store_true",
        help="Follow the boss and approach at short range as low-power Suzumi",
    )
    parser.add_argument("--test-bomb", action="store_true")
    parser.add_argument("--test-miss", action="store_true")
    parser.add_argument(
        "--bomb-every",
        type=int,
        metavar="TICKS",
        help="Press the regular bomb key at intervals while the pilot has stock",
    )
    parser.add_argument("--pilot", type=int, help="Original shooter, zero-based")
    parser.add_argument(
        "--road-war", action="store_true", help="Filter the single war pool to roads"
    )
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--timeout", type=int, default=360)
    args = parser.parse_args()
    if args.test_miss and (
        args.pilot is None or args.mode != "sequence" or args.test_bomb
    ):
        parser.error("--test-miss needs a sequence pilot and no --test-bomb")
    if args.bomb_every is not None and (
        args.bomb_every < 2
        or args.test_bomb
        or args.mode == "war"
        or (args.pilot is None and not args.route_pilots)
    ):
        parser.error("--bomb-every needs a pilot, at least 2 ticks, and no --test-bomb")
    if args.route_pilots and (not args.routes or args.pilot is not None):
        parser.error("--route-pilots requires --routes and excludes --pilot")
    if args.routes and (
        args.mode not in ("sequence", "all") or args.full or args.cases
    ):
        parser.error(
            "--routes runs only continuous sequences, without --full or --cases"
        )
    if args.routes:
        args.mode = "sequence"
    out = (args.out or Path(tempfile.mkdtemp(prefix="br-lenen-run-"))).resolve()
    print(out, flush=True)
    tasks = []
    for game in [args.game] if args.game else [1, 2]:
        if args.pilot is not None and not 0 <= args.pilot < min(4, game + 2):
            parser.error("Unknown pilot")
        if args.mode in ("all", "practice"):
            practice = {
                1: [540331, 541429],
                2: [550331, 550394],
                3: [560331, 560487, 561440],
            }[game]
            if args.full and game == 2:
                practice.append(550492)
            for card in args.cases or practice:
                tasks.append(
                    {"mode": "practice", "id": card, "game": game, "complete": True}
                )
        if args.mode in ("all", "sequence"):
            counts = [8, 10, 12, 10, 12, 12 if game == 1 else 14, 23]
            if game == 3:
                counts = [8, 10, 12, 9, 13, 9, 23, 5]
            if args.routes:
                tasks.extend(continuous_tasks(game, args.route_pilots))
                continue
            phases = counts if args.full else counts[:1]
            for stage, count in enumerate(phases, 1):
                characters = range(
                    4
                    if stage == 4 and game == 3
                    else 2
                    if stage == 3 and game == 1
                    else 1
                )
                for character in characters if args.pilot is None else [args.pilot]:
                    chapter = {7: "EX", 8: "EX+α"}.get(stage, str(stage))
                    rank = 4 if stage >= 7 else 1
                    tasks.append(
                        {
                            "mode": "sequence",
                            "key": f"le{game:02}_{character}_{rank}",
                            "game": game,
                            "chapter": chapter,
                            "complete": True,
                            "phases": count,
                            "steps": 96,
                            "max_frames": 120000,
                        }
                    )
        if args.mode in ("all", "war"):
            tasks.append({"mode": "war", "game": game, "complete": True})
    tasks.sort(key=lambda t: -t.get("phases", 0))
    for task in tasks:
        task.update(
            capture=args.capture,
            fire=args.fire,
            track=args.track,
            portrait=args.portrait,
        )
        if task["mode"] == "war":
            task["road"] = args.road_war
        elif args.pilot is not None:
            task["pilot"] = args.pilot
        if "pilot" in task:
            task["testBomb"] = args.test_bomb
            task["testMiss"] = args.test_miss
            if args.bomb_every:
                task["bombInterval"] = args.bomb_every
    with ThreadPoolExecutor(args.jobs) as executor:
        checks = list(
            executor.map(
                lambda task: run(args.app.resolve(), out, task, args.timeout), tasks
            )
        )
    if not all(checks):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
