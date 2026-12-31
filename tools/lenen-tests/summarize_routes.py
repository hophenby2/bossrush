"""Audit an isolated headless.py --routes run. Reject missing or duplicate phases."""

from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path

from headless import ROOT, continuous_tasks


def catalogue(game):
    path = ROOT / f"Resources/LenEn/Le{game:02}/catalog.lua"
    script = """
    for _,r in ipairs(dofile(arg[1])) do
        print(r.id, r.stage, r.slot, r.ticks, r.expected or -1, r.effect or 0,
              r.character, tostring(r.extension))
    end
    """
    lines = subprocess.check_output(["luajit", "-", path], input=script, text=True)
    result = {}
    for line in lines.splitlines():
        fields = line.split()
        card, stage, slot, ticks, spawns, effect, character = map(int, fields[:7])
        survival = fields[7] == "true" or (
            stage == 7 and slot in {1: (18, 19), 2: (2, 19), 3: (19,)}[game]
        )
        kind = "roads" if spawns >= 0 else "spells" if effect else "nonspells"
        result[card] = (kind, ticks, spawns, character, survival)
    return result


def audit_media(summary, report, data, use_pilots):
    media = data["media"]
    if (
        not media["fields"]
        or not media["bosses"]
        or not media["shots"] + media["lasers"]
    ):
        raise ValueError(f"No original battle imagery at {report}")
    if data["mode"] == "sequence" and not (
        data["game"] == 3 and len(data["cases"]) == 5
    ):
        length = len(data["cases"])
        dialogues = (
            {23: 3, 28: 5, 61: 13}.get(length)
            if data["game"] == 3
            else (3 if length == 23 else 13)
        )
        if (
            not dialogues
            or media.get("dialogues") != dialogues
            or not media["storyDraws"]
        ):
            raise ValueError(f"Missing story or ending at {report}")
        if not media["mobs"] or not media["sounds"]:
            raise ValueError(f"No mobs or sound requests at {report}")
        if use_pilots:
            play = data["economy"]
            if play["start"] != 0 or not 0 <= play["power"] <= 500:
                raise ValueError(f"Power out of range at {report}")
            if (
                not media["players"]
                or not media["items"]
                or not 0 < play["collected"] <= play["drops"]
            ):
                raise ValueError(f"No original player or item pickups at {report}")
            for k in ("kills", "drops", "collected"):
                summary[k] = summary.get(k, 0) + play[k]
        summary["sequences"] = summary.get("sequences", 0) + 1
    for k in (
        "fields",
        "bosses",
        "mobs",
        "players",
        "shots",
        "lasers",
        "items",
        "sounds",
        "dialogues",
        "storyDraws",
    ):
        summary[k] = summary.get(k, 0) + media.get(k, 0)


def audit_rewards(summary, report, data, catalog):
    play = data["economy"]
    if data["game"] == 3 and (
        not 0 <= play["reserve"] <= 500
        or not 0 <= play["souls"] <= 9999
        or play["member"] not in (0, 1)
    ):
        raise ValueError(f"Invalid team state at {report}")
    total = 0
    spells = 0
    drops = 0
    for case in data["cases"]:
        kind, _, _, _, survival = catalog[case["id"]]
        if kind == "roads":
            continue
        if case["survival"] != survival or (case["bonus"] > 0) != (kind == "spells"):
            raise ValueError(f"Invalid reward on {case['id']} at {report}")
        total += case["bonus"]
        spells += kind == "spells"
        drops += 1
    if not (0 <= play["flower"] <= 5000 and 0 <= play["points"] <= 9999):
        raise ValueError(f"Invalid gauge at {report}")
    if (
        play["captures"] > spells
        or play["phaseDrops"] < drops
        or play["phaseDrops"] + play["cancelDrops"] > play["drops"]
        or play["score"] < total
    ):
        raise ValueError(f"Inconsistent phase totals at {report}")
    if data["mode"] == "sequence":
        if data["game"] == 2 and len(data["cases"]) > 23:
            flower = data["gateFlower"]
            if (flower >= 3000) != bool(data.get("extension")) or data["ending"] != (
                2 if flower >= 3000 else 0
            ):
                raise ValueError(f"Incorrect flower branch at {report}")
            if data.get("extension") and play["livesEarned"] < flower // 1000:
                raise ValueError(f"Missing flower reward at {report}")
        for key in ("phaseDrops", "cancelDrops", "livesEarned", "captures", "hits"):
            summary[key] = summary.get(key, 0) + play[key]
    summary["settlements"] = summary.get("settlements", 0) + drops


def audit(root, game, use_pilots, check_media=False, check_rewards=False):
    catalog = catalogue(game)
    routes = {
        tuple(task["expected"]): task.get("optional")
        for task in continuous_tasks(game, use_pilots)
    }
    expected = set(routes)
    seen = set()
    summary = {
        "runs": 0,
        "roads": 0,
        "spells": 0,
        "nonspells": 0,
        "survival": 0,
        "ticks": 0,
        "spawns": 0,
        "timedOut": [],
    }
    for report in sorted(root.glob(f"le{game:02}-*/bossrush/User/lenen.json")):
        data = json.loads(report.read_text())
        if data["game"] != game or not data.get("passed") or not data["renders"]:
            raise ValueError(f"Failed or incomplete session at {report}")
        if check_media:
            audit_media(summary.setdefault("media", {}), report, data, use_pilots)
        if check_rewards:
            audit_rewards(summary.setdefault("rewards", {}), report, data, catalog)
        cases = data["cases"]
        order = tuple(case["id"] for case in cases)
        if data.get("extension"):
            # Count the independently practiced copy in unique catalogue totals.
            extra = data["extension"]
            if (
                not use_pilots
                or not order
                or order[-1] != extra
                or routes.get(order[:-1]) != extra
                or not cases[-1]["ended"]
                or cases[-1]["tick"] != catalog[extra][1]
                or data.get("gateFlower", 0) < 3000
                or data.get("ending") != 2
            ):
                raise ValueError(f"Unexpected extra survival spell at {report}")
            summary.setdefault("unlocked", []).append(extra)
            cases, order = cases[:-1], order[:-1]
        if game == 3 and len(order) in (23, 28):
            souls = data.get("gateSouls")
            if souls is None or (souls >= 1000) != (len(order) == 28):
                raise ValueError(f"Invalid EX+α transition at {report}")
            if len(order) == 28:
                if routes.get(order[:23]) != list(order[23:]) or any(
                    not case["ended"] or not 0 < case["tick"] <= catalog[case["id"]][1]
                    for case in cases[23:]
                ):
                    raise ValueError(f"Invalid EX+α sequence at {report}")
                summary.setdefault("hiddenRuns", []).append(order[23])
                cases, order = cases[:23], order[:23]
        if order not in expected:
            raise ValueError(f"Unexpected, repeated or partial route at {report}")
        expected.remove(order)
        summary["runs"] += 1
        for case in cases:
            card = case["id"]
            kind, limit, spawns, pilot, survival = catalog[card]
            tick = case["tick"]
            if card in seen or not case["ended"] or not 0 < tick <= limit:
                raise ValueError(f"Repeated or unfinished {card} at {report}")
            if use_pilots and data.get("pilot") != f"le{game:02}_p{pilot}":
                raise ValueError(f"Unexpected player for {card} at {report}")
            if case["road"] != (kind == "roads"):
                raise ValueError(f"Wrong phase type for {card}")
            if kind == "roads":
                if (
                    tick != limit
                    or spawns != case["spawned"]
                    or spawns != case["expected"]
                ):
                    raise ValueError(f"Bad wave count or end time for {card}")
                summary["spawns"] += spawns
            elif survival:
                if tick != limit:
                    raise ValueError(f"Early end for survival spell {card}")
                summary["survival"] += 1
            elif tick == limit:
                # A stationary player may miss a moving target. Report separately
                # from a crash, a stuck update or an incorrect route order.
                summary["timedOut"].append(card)
            summary[kind] += 1
            summary["ticks"] += tick
            seen.add(card)
    if expected or seen != catalog.keys():
        raise ValueError(f"Le{game:02} missing {len(catalog.keys() - seen)} entries")
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    parser.add_argument("--game", type=int, choices=(1, 2, 3))
    parser.add_argument("--route-pilots", action="store_true")
    parser.add_argument("--media", action="store_true")
    parser.add_argument(
        "--rewards",
        action="store_true",
        help="Check original pilot bonuses and Le02 stage 6 branch",
    )
    args = parser.parse_args()
    if args.rewards and not args.route_pilots:
        parser.error("--rewards requires --route-pilots")
    games = (args.game,) if args.game else (1, 2)
    print(
        json.dumps(
            {
                n: audit(args.results, n, args.route_pilots, args.media, args.rewards)
                for n in games
            },
            indent=2,
        )
    )
