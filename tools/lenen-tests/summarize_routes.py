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
            stage == 7 and slot in ((18, 19) if game == 1 else (2, 19))
        )
        kind = "roads" if spawns >= 0 else "spells" if effect else "nonspells"
        result[card] = (kind, ticks, spawns, character, survival)
    return result


def audit(root, game, use_pilots):
    catalog = catalogue(game)
    expected = {tuple(task["expected"]) for task in continuous_tasks(game, use_pilots)}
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
        cases = data["cases"]
        order = tuple(case["id"] for case in cases)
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
    parser.add_argument("--game", type=int, choices=(1, 2))
    parser.add_argument("--route-pilots", action="store_true")
    args = parser.parse_args()
    games = (args.game,) if args.game else (1, 2)
    print(
        json.dumps(
            {n: audit(args.results, n, args.route_pilots) for n in games}, indent=2
        )
    )
