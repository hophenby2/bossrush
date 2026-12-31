"""Build a local boss catalogue and install only the version-checked numeric runtime inputs."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

from le01_source import MANAGER, Reference, spell_filename

ROOT = Path(__file__).resolve().parents[2]


class Le02(Reference):
    digest = "22bba60f6250f95437c08cdcf1e1114ea16aa1537f26c4334f1a699dc37cb8c9"
    sections = (
        (0x401000, 0x400, 0x3AA2DA),
        (0x7AC000, 0x3AA800, 0x9AA52),
        (0x847000, 0x445400, 0x199C00),
    )
    memset = 0x6BF210
    assign, init, end_init = 0x42C2A0, 0x426440, 0x427C4B


class Le03(Reference):
    digest = "955cd8fe51cd95813decf1d429578b9844a63ef9a5b8ebf048be5c2322ca1426"
    sections = (
        (0x401000, 0x400, 0x3D728A),
        (0x7D9000, 0x3D7800, 0x9C4D8),
        (0x876000, 0x473E00, 0x199C00),
    )
    memset = 0x6EBA80
    assign, init, end_init = 0x42F210, 0x427B70, 0x429C83
    table_offsets = (0x38C8, 0x19C, 0x64C, 0xAFC, 0xFAC)
    stages = 8


GAMES = {1: (Reference, 3, 185), 2: (Le02, 4, 141), 3: (Le03, 4, 195)}


def read_source(archive):
    with ZipFile(archive) as z:
        entries = [
            (n, f)
            for n in GAMES
            for f in z.namelist()
            if f.rsplit("/", 1)[-1].lower() == f"le{n:02}.exe"
        ]
        if len(entries) != 1:
            raise ValueError(f"Expected one supported game executable in {archive}")
        ((n, name),) = entries
        exe = z.read(name)
        prefix = name[:-8] + "text_dat/spell_name/"
        names = {
            p[len(prefix) :]: z.read(p).decode("utf-16").strip()
            for p in z.namelist()
            if p.startswith(prefix + "spell_") and p.endswith(".txt")
        }
    return n, exe, names


def cases(n, exe, names):
    profile, characters, name_count = GAMES[n]
    ref = profile(exe)
    rows = []
    used = set()
    for character in range(characters):
        for rank in range(7):
            ordinal = [0] * (profile.stages + 1)
            for stage, slot, addr, hp, limit, value, effect in ref.table(
                character, rank
            ):
                if (rank >= 4) != (stage >= 7):
                    continue
                endpoints = 0x145C if n == 3 else 0x1434
                mid, final, extension = ref.get(MANAGER + endpoints + stage * 12, "3i")
                if n == 3 and final == -1:
                    # Stages 4, 6 and the hidden Extra have only one encounter.
                    mid, final = -1, mid
                # Le02 0x428a6d checks three endpoints. Stage 6 has a separate final spell.
                if slot > final and slot != extension:
                    continue
                title = ""
                changes = []
                if effect > 0:
                    if n == 1:
                        path = spell_filename(stage, character, ordinal[stage], rank)
                    elif n == 3 and stage == 4:
                        path = f"spell_4_{character}_{ordinal[stage]}_{rank}.txt"
                    elif n == 3 and stage == 6 and ordinal[stage] == 4:
                        # 429ce3 selects fixed titles 4..8. 45b4d0 changes them
                        # within the same attack; these are not extra HP bars.
                        path = "spell_6_4_0.txt"
                        for index in range(5, 9):
                            sub = f"spell_6_{index}_0.txt"
                            changes.append(names[sub])
                            used.add(sub)
                    else:
                        path = f"spell_{stage}_{ordinal[stage]}_{0 if rank >= 4 else rank}.txt"
                    title = names[path]
                    used.add(path)
                    ordinal[stage] += 1
                if not (hp > 0 and limit > 0 and effect >= 0 and (not effect or title)):
                    raise ValueError(
                        (stage, rank, character, slot, hp, limit, effect, title)
                    )
                card_id = (
                    (53 + n) * 10000 + (character * 7 + rank) * 300 + stage * 30 + slot
                )
                rows.append(
                    {
                        "id": card_id,
                        "stage": stage,
                        "rank": rank,
                        "character": character,
                        "slot": slot,
                        "mid": slot <= mid,
                        "extension": slot == extension,
                        "routine": int(addr, 16),
                        "hp": hp,
                        "ticks": limit,
                        "effect": effect,
                        "reward": value,
                        "title": title,
                        **({"changes": changes} if changes else {}),
                    }
                )
    if len(used) != name_count or used != names.keys():
        raise ValueError(f"Unexpected spell files: {sorted(used ^ names.keys())}")
    if len({row["id"] for row in rows}) != len(rows):
        raise ValueError("Non-unique card ids")
    return rows


def lua(value):
    if isinstance(value, list):
        return "{" + ",".join(lua(v) for v in value) + "}"
    if isinstance(value, str):
        return json.dumps(value.replace("\r", ""), ensure_ascii=False)
    return str(value).lower()


def stages(n, exe, rows, directory):
    """Install computed live enemy states without changing existing boss IDs."""
    profile, pilots, _ = GAMES[n]
    ref = profile(exe)
    clocks = {}
    for pilot in range(pilots):
        for rank in range(7):
            list(ref.table(pilot, rank))
            for stage in range(1, profile.stages + 1):
                clock = 0x124 if n == 3 else 0xFC
                times = ref.get(MANAGER + clock + 12 * stage, "iii")
                if n == 3 and stage in (4, 6, 8):
                    times = 0, times[0], -1
                clocks[pilot, rank, stage] = times
    result, scenes, seen = [], {}, set()
    for row in rows:
        stage, pilot, rank = row["stage"], row["character"], row["rank"]
        mid, boss, _ = clocks[pilot, rank, stage]
        # 492826 selects either Extra route in Le01, 486526 selects the shared Le02 Extra scene.
        branch = int(n == 1 and stage == 7 and pilot != 0)
        source_rank = 4 if stage >= 7 else rank
        source = f"scene-{n}-{stage}-{source_rank}-{branch}.json"
        if source not in scenes:
            actors = json.loads((directory / source).read_text())
            if (not actors and not (n == 3 and stage == 8)) or any(
                x["index"] != i or not 0 <= x["time"] < boss
                for i, x in enumerate(actors)
            ):
                raise ValueError(f"Unexpected event outside stage {source}")
            scenes[source] = actors
        scene = stage * 100 + source_rank * 10 + branch
        key = (stage, pilot, rank, row["mid"])
        if key not in seen and not row["extension"]:
            seen.add(key)
            start, end, slot = (0, mid, 28) if row["mid"] else (mid, boss, 29)
            if not 0 <= start < end:
                raise ValueError((key, start, end))
            count = sum(start <= x["time"] < end for x in scenes[source])
            if count:
                result.append(
                    {
                        "id": row["id"] - row["slot"] + slot,
                        "stage": stage,
                        "rank": rank,
                        "character": pilot,
                        "slot": slot,
                        "mid": row["mid"],
                        "extension": False,
                        "road": scene,
                        "start": start,
                        "ticks": end - start,
                        "expected": count,
                        "title": "道中前半" if row["mid"] else "道中后半",
                    }
                )
            else:
                # Keep the silent interval, e.g. Le01 stage 6 or Le03 EX+α.
                row["waitBefore"] = end - start
        if (
            not row["mid"]
            and not row["extension"]
            and result
            and (
                result[-1].get("mid")
                or result[-1].get("road")
                or (n == 3 and stage == 8 and row["slot"] == 0)
            )
            and not (n == 3 and stage == 4)
        ):
            row["nameplate"] = 8 if n == 1 and stage == 3 and pilot == 1 else stage
        result.append(row)
    if len(scenes) != (25 if n == 2 else 26):
        raise ValueError("Missing original scenes")
    if len({row["id"] for row in result}) != len(result):
        raise ValueError("Conflicting boss or road ID")
    return result, scenes


def serialize_scene(actors):
    fields = (
        "x",
        "y",
        "speed",
        "radius",
        "kind",
        "solid",
        "time",
        "delay",
        "hp",
        "move",
        "fire",
    )
    return (
        "return {\n"
        + "".join(
            "  {" + ",".join(map(str, [*(r[k] for k in fields), *r["args"]])) + "},\n"
            for r in actors
        )
        + "}\n"
    )


BOSS_NAMES = {
    1: (
        "Kurohebi",
        "Aoji",
        "Tsubakura",
        "Hooaka",
        "Kuroji",
        # The second talk file introduces the final boss in both stage 6 and EX.
        "Clause",
        "Tsurubami",
        "Yabusame",
    ),
    2: ("Jun", "Shou", "Lumen", "Hibaru", "Sukune", "Yaorochi", "Saragimaru"),
    3: ("sese", "tsugumi", "iyo", None, "humikado", "shion", "tenkai", "exsese"),
}


def install_titles(archive, n, output):
    with ZipFile(archive) as z:
        png = {
            s.split("text_img/")[-1]: s
            for s in z.namelist()
            if "text_img/" in s and s.endswith(".png")
        }
        for stage in range(1, GAMES[n][0].stages + 1):
            for k in (0, 1):
                dest = output / f"stage-{stage}-{k}.png"
                dest.write_bytes(z.read(png[f"stage_name/stage_title_{stage}_{k}.png"]))
            (output / f"prologue-{stage}.png").write_bytes(
                z.read(png[f"stage_text/stage_text_{stage:02d}.png"])
            )
        # The last playable character (Suzumi) has no loose action plates.
        for index in range(6 if n == 3 else GAMES[n][1] - 1):
            for ability in ("bom", "flash"):
                target = output / f"{ability}-{index}.png"
                target.write_bytes(
                    z.read(
                        png[
                            f"bom_name/{'flash_bom' if n == 3 and ability == 'flash' else ability}_name_{index:02}.png"
                        ]
                    )
                )
        for i, name in enumerate(BOSS_NAMES[n], 1):
            if name is None:
                continue
            (output / f"name-{i}.png").write_bytes(
                z.read(png[f"boss_name/{name}_name.png"])
            )


def install_story(archive, n, output):
    # The two original script lines follow speaker ID, displayed name and face ID.
    with ZipFile(archive) as z:
        files = {
            Path(p).name: p
            for p in z.namelist()
            if "/talk_dat/" in p and p.endswith(".txt")
        }
        if len(files) != {1: 51, 2: 72, 3: 80}[n]:
            raise ValueError("Missing dialogue files")
        for pilot in range(GAMES[n][1]):
            content = ["return {"]
            for stage in (*range(1, GAMES[n][0].stages + 1), 99):
                count = n + 1 if stage == 99 else 3 if stage == 7 else 2
                if n == 3:
                    count = {5: 3, 6: 1, 7: 3, 99: 3}.get(stage, 2)
                content.append(f"  [{stage}]={{")
                for part in range(count):
                    name = f"talk_{stage}_{pilot}_{part}.txt"
                    lines = z.read(files[name]).decode("utf-16").splitlines()
                    content.append(f"    [{part}]={{")
                    for line in lines:
                        fields = line.split(",")
                        if len(fields) not in (4, 5):
                            raise ValueError(f"Invalid line in {name}")
                        speaker = fields[1].strip()
                        text = [
                            s.strip().replace(chr(9), " ")
                            for s in fields[3:]
                            if s.strip()
                        ]
                        if text:
                            content.append(
                                "      {"
                                + ",".join(lua(s) for s in [speaker, *text])
                                + "},"
                            )
                    content.append("    },")
                content.append("  },")
            content.append("}")
            (output / f"story-{pilot}.lua").write_text(
                "\n".join(content) + "\n", encoding="utf-8"
            )


def install(archive):
    n, exe, names = read_source(archive)
    rows = cases(n, exe, names)
    tag = f"Le{n:02}"
    output = ROOT / "Resources/LenEn" / tag
    code = ROOT / ".cache/lenen" / tag
    # A missing stage must never silently produce the older boss-only catalog.
    try:
        rows, events = stages(n, exe, rows, code / "observed")
    except FileNotFoundError as error:
        raise ValueError(
            f"Missing {error.filename}. Run tools/lenen-tests/observe.py with {archive} first."
        ) from error
    output.mkdir(exist_ok=True, parents=True)
    code.mkdir(exist_ok=True, parents=True)
    install_titles(archive, n, output)
    install_story(archive, n, output)
    # Only the local build needs the PE sections. They never enter a shared resource pack.
    (code / "source.bin").write_bytes(exe)
    for source, actors in events.items():
        _, _, stage, rank, route = source[:-5].split("-")
        dest = output / f"road-{stage}{rank}{route}.lua"
        dest.write_text(serialize_scene(actors), encoding="utf-8")
    print(
        tag,
        len(events),
        "scenes,",
        sum(map(len, events.values())),
        "enemies,",
        sum("road" in r for r in rows),
        "road phases",
    )
    content = [
        f"-- {tag} {hashlib.sha256(exe).hexdigest()} | tools/lenen-tests/import_game.py",
        "return {",
    ]
    # Preserve the original base value even where it is not a round number.
    rewards = [content[0], "return {"]
    for row in rows:
        if "reward" in row:
            rewards.append(f"  [{row['id']}]={row.pop('reward')},")
        content.append(
            "  {" + ",".join(f"{key}={lua(v)}" for key, v in row.items()) + "},"
        )
    content.append("}")
    rewards.append("}")
    (output / "rewards.lua").write_text("\n".join(rewards) + "\n", encoding="utf8")
    (output / "catalog.lua").write_text("\n".join(content) + "\n", encoding="utf8")
    print(
        tag,
        len(names),
        "spell files,",
        len(rows),
        "cases,",
        len({row["routine"] for row in rows if "routine" in row}),
        "unique routines",
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, nargs="+")
    for archive in parser.parse_args().archives:
        install(archive)
