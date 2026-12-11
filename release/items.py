"""Export pickup object metadata from the private LF2 asset archive."""
import argparse
import hashlib
from pathlib import Path
import re
from zipfile import ZipFile

from .common import digest, dump
from .import_fighters import ASSET, NAME, RECORD, canonical, decode, rows

KINDS = {1: "light_item", 2: "heavy_item", 4: "baseball", 6: "drink"}
# Each review applies only to this exact definition and primary sprite.
REVIEW = {
    110: ("soccerball.dat", "soccerball.bmp", "Soccer ball"),
    156: ("menorah.dat", "menorah.bmp", "Menorah"),
    128: ("ozenhaman.dat", "ozenhaman.bmp", "Hamantaschen"),
    9873: ("frock.dat", "rock.bmp", "Small gray rock"),
    654: ("earth_weapon2.dat", "earth_weapon2.bmp", "Golden rocks"),
    170: ("weapon1.dat", "weapon1.bmp", "Blank sprite sheet for the stock stone record"),
    104: ("weapon14.dat", "weapon14.bmp", "Dark spherical bomb"),
    112: ("sos.dat", "sos.bmp", "Blue SOS ball"),
    153: ("weapon_mace.dat", "weapon_mace.bmp", "Spiked mace"),
    628: ("weapon.dat", "weaponvv.bmp", "Pink orb"),
    652: ("earth_weapon.dat", "earth_weapon.bmp", "Gold-colored humanoid figure"),
    1439: ("weapon8.dat", "weapon8.bmp", "Molotov cocktail"),
    141: ("weapon5.dat", "weapon5.bmp", "Baseball"),
    197: ("weaponninja2.dat", "weaponninja2.bmp", "Gold shuriken"),
    277: ("rocky_weapon.dat", "rocky_weapon.bmp", "Hammer"),
}

REVIEW_SPRITES = {
    "sprite/sys/soccerball.bmp": "6489739c3305ab468a2de9fdb437864d60e78a75756f07625e6e8f18e0beb983",
    "sprite/sys/menorah.bmp": "b19432ec86f61f7e252ba1f09f2ec08e70f725438c3d9766c39aded9a5081610",
    "sprite/sys/ozenhaman.bmp": "37f75a6570d88623e8613558289b84d9dabb093cc42972e54b1c69aeffb22823",
    "sprite/orthodoxj/rock.bmp": "523c8cfea9711b9d7e230d962860433a879045cc6dec3aa15c76a7458cc69861",
    "sprite/earth/earth_weapon2.bmp": "435233a878751b67be8c759be02637f1eace8a444a93d8af9417c970f8e4b375",
    "sprite/sys/weapon1.bmp": "558a42764ab26a85cccac45d3e2abe6d391bd76b57fccde9fcc382731a9371c6",
    "sprite/sys/weapon14.bmp": "357f06b015ae36eea68d7659e3a08182ef6577d70f39e24525c0d6c5cee319b5",
    "sprite/sys/sos.bmp": "5f87060fab60dc18cd1fe22aa150936fe5dd1eb575be6e16fbfe1e705a18fd95",
    "sprite/sys/weapon_mace.bmp": "9c0833ee9498843d504ab6abaad69326d47c5dbb0b8ba1e7d676542d3e6cd47a",
    "sprite/varinziel/weaponvv.bmp": "c94100fb9ce7d1c465581bcabacb4da04480add867c312f82543294fe723d596",
    "sprite/earth/earth_weapon.bmp": "0405e6db3712154502c06f3fd2bf82f9f72d4554de6f4841f429d5b05e9cf371",
    "sprite/reaver/weapon8.bmp": "362a50e8f42172d2a302f437fd571987acf3b1cc6f8b668799a81fe2cb1ce244",
    "sprite/sys/weapon5.bmp": "ca2f70f3e7eb9bbc06be1fd8c87a3a7b89e9b0d9dec6b456b15a72f743700e6a",
    "sprite/sys/weaponninja2.bmp": "c75cf5f1965fabadd75a901fc58775a6524a9cf211b9ffa162bd2db462bd25d2",
    "sprite/rocky/rocky_weapon.bmp": "cb14e5598aa110f4a654af64d1b718e9b2491f4d950c58a9355d53efabf3d80f",
}


def export(archive, output):
    with ZipFile(archive) as source:
        names = {canonical(name): name for name in source.namelist()}
        catalog = source.read(names["data/data.txt"])
        entries = rows(catalog)
        ids = {row[0] for row in entries}
        comments = {}
        for line in catalog.decode("latin-1").splitlines():
            match = RECORD.match(line.strip())
            if match and "#" in line:
                comments[int(match[1])] = line.split("#", 1)[1].strip()
        items = []
        for number, kind, path in entries:
            if kind not in KINDS:
                continue
            item = {"id": number, "type": kind, "type_name": KINDS[kind],
                    "name": Path(path).stem, "definition_path": path, "sprite_paths": [],
                    "missing_dependencies": [], "visual_review": None, "capabilities": None}
            if path in names:
                try:
                    text = decode(source.read(names[path])) if path.endswith(".dat") else source.read(names[path]).decode("latin-1")
                    assets = {canonical(m[2]) for m in ASSET.finditer(text)}
                    sounds = {canonical(p) for p in re.findall(r"\bweapon_\w+_sound:\s*(\S+)", text)}
                    sprites = list(dict.fromkeys(canonical(m[2]) for m in ASSET.finditer(text)
                                                 if m[1].startswith("file(")))
                    item["sprite_paths"] = sprites
                    declared = NAME.search(text)
                    if declared:
                        item["name"] = declared[2]
                    elif re.fullmatch(r"weapon\d+", item["name"]) and comments.get(number):
                        item["name"] = comments[number]
                    review = REVIEW.get(number)
                    if (review and Path(path).name == review[0] and sprites
                            and Path(sprites[0]).name == review[1] and sprites[0] in names
                            and hashlib.sha256(source.read(names[sprites[0]])).hexdigest() == REVIEW_SPRITES.get(sprites[0])):
                        item["visual_review"] = review[2]
                        if number != 170:
                            item["name"] = review[2]
                    missing = sorted((assets | sounds) - names.keys())
                    missing += [f"oid:{oid}" for oid in sorted({int(v) for v in re.findall(r"\boid:\s*(\d+)", text)} - ids - {0})]
                    item["missing_dependencies"] = missing
                    state = 2004 if kind == 2 else 1004
                    resting = [frame for frame in re.split(r"<frame>\s+", text)[1:]
                               if re.search(rf"\bstate:\s*{state}\b", frame)]
                    item["capabilities"] = {
                        "pickup_kind": "heavy" if kind == 2 else "light",
                        "resting_pickup_body_declared": any(re.search(r"\bbdy:", frame) for frame in resting),
                        "throw_kind": "heavy" if kind == 2 else "light",
                        "airborne_frame_declared": bool(re.search(r"<frame>\s+0\b", text)),
                        "collision_body_declared": bool(re.search(r"\bbdy:", text)),
                        "attack_interaction_declared": bool(re.search(r"\bitr:", text)),
                    }
                except ValueError as error:
                    item["missing_dependencies"] = [str(error)]
            else:
                item["missing_dependencies"] = [path]
            items.append(item)
    dump(output, {"schema_version": 1, "assets_sha256": digest(archive), "count": len(items),
                  "note": "Capabilities describe native object kinds and authored frame fields. Missing paths refer to the ZIP and may resolve in the stock installer. Visual review describes sprite sheets.",
                  "items": items})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("assets", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        raise FileExistsError(args.output)
    export(args.assets, args.output)


if __name__ == "__main__":
    main()
