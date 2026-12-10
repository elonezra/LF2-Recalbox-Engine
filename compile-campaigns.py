#!/usr/bin/env python3
"""Compile campaign JSON into a data-only Lua module for the OpenLF2 sandbox.

This is an offline build step. It refuses unresolved maps and invalid references.
It does not execute campaign text or modify a deployed game.
"""
import argparse
import json
from pathlib import Path

def lua(value):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        # Lua 5.1-compatible byte escapes preserve UTF-8 and cannot inject code.
        return '"' + ''.join(chr(b) if 32 <= b <= 126 and b not in (34,92)
                             else '\\%03d' % b for b in value.encode('utf-8')) + '"'
    if isinstance(value, list):
        return "{" + ",".join(lua(v) for v in value) + "}"
    if isinstance(value, dict):
        return "{" + ",".join("[" + lua(k) + "]=" + lua(v)
                              for k, v in sorted(value.items()) if v is not None) + "}"
    raise ValueError("Unsupported campaign value")

def load(path):
    return json.loads(path.read_text(encoding="utf-8"))

def validate(campaign, maps, roster):
    if maps["assets_sha256"] != roster["assets_sha256"]:
        raise ValueError("Map and fighter catalogs have different source archives")
    if campaign.get("schema_version") != 1:
        raise ValueError("Unsupported campaign schema")
    chapters = campaign["chapters"]
    if not 1 <= len(chapters) <= 100:
        raise ValueError("Invalid chapter count")
    map_rows = {m["row"]: m for m in maps["maps"] if m["status"] == "metadata_read"}
    actors = {}
    for f in roster["fighters"]:
        if f["id"] in actors:
            raise ValueError("Duplicate fighter ID")
        actors[f["id"]] = f
    def actor(ref, allow_role=True):
        if allow_role and ref.get("role") in ("player_1","player_2"):
            return
        found = actors.get(ref.get("id"), {})
        if found.get("status") != "metadata_read" or (
            found.get("name","").replace("_"," ").casefold() !=
            ref.get("name","").replace("_"," ").casefold()
        ):
            raise ValueError(f'Unresolved fighter: {ref}')
    ids = set()
    for i, chapter in enumerate(chapters):
        if chapter["id"] in ids:
            raise ValueError("Duplicate chapter ID")
        ids.add(chapter["id"])
        chosen = chapter["map"]
        row = map_rows.get(chosen.get("resolved_row"))
        if not row or row["id"] != chosen.get("resolved_id"):
            raise ValueError(f'Unresolved map: {chapter["title"]}')
        chosen["resolved_path"] = row["path"]
        for key in ("intro","outro"):
            for line in chapter[key]:
                actor(line["speaker"])
                if not isinstance(line["text"],str) or not 1 <= len(line["text"].encode("utf-8")) <= 1024:
                    raise ValueError("Invalid dialogue length")
        if not 1 <= len(chapter["waves"]) <= 40:
            raise ValueError("Invalid wave count")
        for wave in chapter["waves"]:
            if not wave["enemies"]:
                raise ValueError("Empty wave")
            for enemy in wave["enemies"]:
                actor(enemy, False)
                for mode in ("solo","coop"):
                    if type(enemy[mode]) is not int or not 1 <= enemy[mode] <= 20:
                        raise ValueError("Invalid enemy count")
            if any(sum(e[mode] for e in wave["enemies"]) > 20 for mode in ("solo","coop")):
                raise ValueError("Wave exceeds 20 enemies")
        expected = chapters[i+1]["id"] if i+1 < len(chapters) else None
        if chapter.get("next") != expected:
            raise ValueError("Nonlinear chapter links are not supported yet")
    campaign["assets_sha256"] = maps["assets_sha256"]
    return campaign

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("campaigns", type=Path, nargs="+")
    parser.add_argument("--maps", type=Path, required=True)
    parser.add_argument("--fighters", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    maps, roster = load(args.maps), load(args.fighters)
    definitions = [validate(load(path), maps, roster) for path in args.campaigns]
    if len({d["id"] for d in definitions}) != len(definitions):
        raise ValueError("Duplicate campaign ID")
    with args.output.open("x", encoding="utf-8") as out:
        out.write("-- Generated from validated campaign JSON; do not edit.\nreturn " + lua(definitions) + "\n")
    print(f"Compiled {len(definitions)} campaigns")
if __name__ == "__main__":
    main()
