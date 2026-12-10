#!/usr/bin/env python3
"""Read-only map metadata exporter for the deployed Ultimate assets.zip."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile

KEY = b"SiuHungIsAGoodBearBecauseHeIsVeryGood"
LIMIT = 1024 * 1024
# These are name/path hints, NOT confirmed visual classifications.
HINTS = {
    "forest": r"\b(forest|woods|woodland|jungle|grove)\b",
    "mountain": r"\b(mountain|hill|cliff|peak|canyon)\b",
    "desert": r"\b(desert|sand|dunes|wasteland)\b",
    "snow_ice": r"\b(snow|ice|frozen|winter|glacier|tundra)\b",
    "city": r"\b(city|town|village|street|urban|road)\b",
    "fortress": r"\b(castle|fortress|fort|citadel|palace)\b",
    "interior": r"\b(room|hall|temple|tower|laboratory|lab|dungeon|cave)\b",
    "water": r"\b(river|lake|sea|ocean|beach|harbor|port|waterfall)\b",
    "arena": r"\b(arena|stadium|ring|dojo|tournament)\b",
}
def canonical(path):
    return re.sub(r"/+", "/", path.replace("\\", "/")).lower()

def read_text(z, path):
    info = z.getinfo(path)
    if info.file_size > LIMIT:
        raise ValueError("definition exceeds engine 1 MiB limit")
    raw = z.read(info)
    if path.endswith(".dat"):
        if len(raw) < 123:
            raise ValueError("DAT shorter than 123-byte prefix")
        raw = bytes((raw[i] - KEY[i % len(KEY)]) % 256
                    for i in range(123, len(raw)))
    if b"\x1a" in raw[-2:]:
        raw = raw[:raw.index(b"\x1a")]
    if b"\x00" in raw or b"\x1a" in raw:
        raise ValueError("invalid control byte")
    return raw.decode("latin-1")

def field(text, key, pattern):
    m = re.search(r"(?<!\S)" + re.escape(key) + r":\s*" + pattern, text)
    return m.groups() if m else None

def metadata(text, path):
    # Separate header from layer widths; preserve runtime row separately from ID.
    header = re.split(r"(?<!\S)layer:", text, maxsplit=1)[0]
    name = field(header, "name", r"(\S+)")
    name = name[0][:29].replace("_", " ") if name else None
    width = field(header, "width", r"(-?\d+)")
    zbound = field(header, "zboundary", r"(-?\d+)\s+(-?\d+)")
    layers = re.findall(r"(?<!\S)layer:\s*(\S+)", text)
    # Category hints use complete words after splitting separators.
    keywords = re.sub(r"[^a-z0-9]+", " ", ((name or "") + " " + path).lower())
    tags = [tag for tag, pattern in HINTS.items() if re.search(pattern, keywords)]
    return {
        "name": name,
        "width_px": int(width[0]) if width else None,
        "zboundary": [int(x) for x in zbound] if zbound else None,
        "layer_count": len(layers),
        "category_hints": tags or ["unknown"],
        "visual_review": "not_reviewed",
    }

def export(z):
    src = read_text(z, "data/data.txt").replace("\xc2\xa0", " ").replace("\xa0", " ")
    section = re.search(r"<background>(.*?)<background_end>", src, re.S)
    if not section:
        raise ValueError("missing background catalog")
    # Match the engine's catalog order and row numbering (1-based).
    entries = re.findall(r"id:\s*(\d+)\s+\S+\s+(\S+)", section[1])
    if not entries:
        raise ValueError("empty background catalog")
    rows = []
    for row, (id_, source) in enumerate(entries, 1):
        path = canonical(source)
        item = {"row": row, "id": int(id_), "path": path}
        try:
            item.update(metadata(read_text(z, path), path))
            item["status"] = "metadata_read"
        except (KeyError, ValueError, OSError, RuntimeError) as e:
            item.update(status="unavailable_in_zip", error=str(e),
                        category_hints=["unknown"], visual_review="not_reviewed")
        rows.append(item)
    return rows

def export_fighters(z):
    """Preserve picker index, object record index and ID, as distinct values."""
    src = read_text(z, "data/data.txt").replace("\xc2\xa0", " ").replace("\xa0", " ")
    section = re.search(r"<object>(.*?)<object_end>", src, re.S)
    if not section:
        raise ValueError("missing object catalog")
    fighters = []
    record = -1
    for line in section[1].splitlines():
        line = line.split("#", 1)[0]
        m = re.search(r"id:\s*(\d+)\s+type:\s*(\d+)\s+file:\s*(\S+)", line)
        if not m:
            if line.strip():
                raise ValueError("invalid object catalog line")
            continue
        record += 1
        id_, kind, path = m.groups()
        if int(kind) != 0:
            continue
        path = canonical(path)
        if path == "data/boss.dat":
            path = "data/ultimate-boss.dat"
        entry = {"picker_index": len(fighters) + 1, "record_index": record,
                 "id": int(id_), "path": path, "gameplay_verified": False}
        try:
            data = read_text(z, path)
            header = re.search(r"<bmp_begin>(.*?)<bmp_end>", data, re.S)
            if not header:
                raise ValueError("missing character header")
            name = field(header[1], "name", r"(\S+)")
            portrait = field(header[1], "head", r"(\S+)")
            if not name or not portrait:
                raise ValueError("missing name or portrait")
            frames = set(map(int, re.findall(r"<frame>\s+(\d+)", data)))
            hits = sorted(set(re.findall(r"(?<!\S)hit_(Fa|Ua|Da|Fj|Uj|Dj|ja):\s*(-?\d+)", data)))
            declared = [{"field": key, "target": abs(int(target))}
                        for key, target in hits if int(target) != 0
                        and abs(int(target)) != 999 and abs(int(target)) in frames]
            rank = re.search(r"(?<!\S)(?:power|rank|star):\s*(\S+)", header[1])
            entry.update(name=name[0], portrait=canonical(portrait[0]),
                         frame_count=len(frames), declared_transitions=declared,
                         power_raw=rank[1] if rank else None,
                         status="metadata_read")
        except (KeyError, ValueError, OSError, RuntimeError) as e:
            entry.update(status="unavailable_in_zip", error=str(e))
        fighters.append(entry)
    if not fighters:
        raise ValueError("empty fighter catalog")
    return fighters

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("assets_zip", type=Path)
    ap.add_argument("--output", type=Path, default=Path("MAP-CATALOG.json"))
    ap.add_argument("--fighters-output", type=Path,
                    help="also export the complete enabled fighter metadata catalog")
    args = ap.parse_args()
    if args.fighters_output and args.fighters_output.resolve() == args.output.resolve():
        ap.error("map and fighter output paths must differ")
    for output in (args.output, args.fighters_output):
        if output is not None and output.exists():
            ap.error(f"output already exists: {output.name}")
    with args.assets_zip.open("rb") as f:
        digest = hashlib.sha256()
        for block in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(block)
    with ZipFile(args.assets_zip) as z:
        rows = export(z)
        fighters = export_fighters(z) if args.fighters_output else None
    result = {"schema_version": 1, "assets_sha256": digest.hexdigest(),
              "count": len(rows),
              "metadata_read_count": sum(r["status"] == "metadata_read" for r in rows),
              "note": "Category hints are inferred from names/paths, not images. "
                      "Missing ZIP entries may be available through the stock installer fallback.",
              "maps": rows}
    with args.output.open("x", encoding="utf-8") as f:
        json.dump(result, f, indent=2, ensure_ascii=True)
        f.write("\n")
    print(f'{result["metadata_read_count"]}/{result["count"]} map definitions read; {args.output.name}')
    if fighters is not None:
        roster = {"schema_version": 1, "assets_sha256": digest.hexdigest(),
                  "count": len(fighters),
                  "metadata_read_count": sum(r["status"] == "metadata_read" for r in fighters),
                  "note": "Enabled catalog entries only. Declared transitions are not verified moves. "
                          "Portrait-baked star ratings are not extracted.",
                  "fighters": fighters}
        with args.fighters_output.open("x", encoding="utf-8") as f:
            json.dump(roster, f, indent=2, ensure_ascii=True)
            f.write("\n")
        print(f'{roster["metadata_read_count"]}/{roster["count"]} fighters read; {args.fighters_output.name}')

if __name__ == "__main__":
    main()
