"""Translate private NS and extracted Mega source data into modular packs."""
import argparse
from collections import defaultdict
import io
import json
from pathlib import Path
import re
from zipfile import ZipFile

from .common import dump
from .assets import zip_path

KEY = b"SiuHungIsAGoodBearBecauseHeIsVeryGood"
RECORD = re.compile(r"id:\s*(\d+)\s+type:\s*(\d+)\s+file:\s*(\S+)", re.I)
ASSET = re.compile(r"(?<!\S)((?:file\([^)]*\):|head:|small:|sound:)\s*)(\S+)", re.I)
LINK = re.compile(r"(?<!\S)(oid|state)(:\s*)(-?\d+)")
NAME = re.compile(r"(?<!\S)(name:\s*)(\S+)", re.I)
UTILITY = {100, 101, 120, 121, 122, 123, 124, 150, 151, 300, 998, 999}


def canonical(path):
    return re.sub(r"/+", "/", path.replace("\\", "/").lower())


def rows(data):
    section = re.search(r"<object>(.*?)<object_end>", data.decode("latin-1"), re.S)
    if not section:
        raise ValueError("Missing object catalog")
    result = []
    for line in section[1].replace("\xc2\xa0", " ").replace("\xa0", " ").splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        match = RECORD.fullmatch(line)
        if not match:
            raise ValueError(f"Invalid object record: {line}")
        result.append((int(match[1]), int(match[2]), canonical(match[3])))
    return result


def decode(data):
    if len(data) < 123:
        raise ValueError("Short DAT definition")
    text = bytes((byte - KEY[index % len(KEY)]) % 256
                 for index, byte in enumerate(data) if index >= 123)
    if b"\x1a" in text[-2:]:
        text = text.split(b"\x1a", 1)[0]
    if b"\x00" in text or b"\x1a" in text:
        raise ValueError("Invalid DAT control character")
    return text.decode("latin-1")


def encode(text, header):
    return header + bytes((byte + KEY[(123 + i) % len(KEY)]) % 256
                          for i, byte in enumerate(text.encode("latin-1")))


def import_pack(label, records, media, base, reserved, output):
    namespace = label.lower() + "_pack/"
    by_id = defaultdict(list)
    for row in records:
        by_id[row[0]].append(row)
    stock_paths = {(kind, path): number for number, kind, path in base}
    shared = {row: stock_paths[(row[1], row[2])] for row in records
              if row[0] in UTILITY and (row[1], row[2]) in stock_paths}
    candidates = [row for row in records if row[1] == 0]
    imports = [row for row in records if row not in shared]
    free = [i for i in range(400, 998) if i not in reserved]
    if len(free) < len(imports):
        raise ValueError("Too few free IDs for native 8000+ID transformations")
    mapping = dict(zip(sorted(imports), free))
    rendered, edges, failures = {}, {}, {}
    transform_links = []

    def target_for(row, number):
        targets = by_id.get(number, ())
        if len(targets) == 1:
            return targets[0]
        if row in targets:
            return row
        raise ValueError(f"{'Ambiguous' if targets else 'Missing'} object ID {number}")

    for row in imports:
        old_id, kind, path = row
        dependencies = set()
        resources = set()
        transformations = []
        try:
            if path not in media:
                raise ValueError(f"Missing definition {path}")
            original = media[path]()
            text = decode(original)
            if "<frame>" not in text or (kind == 0 and not NAME.search(text)):
                raise ValueError("Missing frames or fighter name")

            def asset(match):
                raw = canonical(match[2])
                if raw not in media:
                    raise ValueError(f"Missing resource {raw}")
                result = zip_path(namespace + raw)
                resources.add(raw)
                return match[1] + result

            def link(match):
                key, value = match[1], int(match[3])
                transform = key == "state" and 8000 <= value < 9000
                if not transform and (key != "oid" or value == 0):
                    return match[0]
                target = target_for(row, value - 8000 if transform else value)
                dependencies.add(target)
                assigned = shared[target] if target in shared else mapping[target]
                if transform:
                    transformations.append(assigned)
                return key + match[2] + str(assigned + (8000 if transform else 0))

            text = LINK.sub(link, ASSET.sub(asset, text))
            if kind == 0:
                display = NAME.search(text)[2]
                if not display.isascii():
                    display = Path(path).stem
                text = NAME.sub(lambda name: name[1] + display + "_" + label, text, count=1)
            rendered[row] = (encode(text, original[:123]), resources, transformations,
                             NAME.search(text)[2] if kind == 0 else None)
            edges[row] = dependencies
        except (KeyError, ValueError) as error:
            failures[row] = str(error)

    def closure(row, visited):
        if row in visited or row in shared:
            return
        if row in failures:
            raise ValueError(f"{row[2]}: {failures[row]}")
        visited.add(row)
        for dep in sorted(edges[row]):
            closure(dep, visited)

    accepted, quarantine, selected = [], [], set()
    for row in candidates:
        visited = set()
        try:
            closure(row, visited)
        except ValueError as error:
            quarantine.append({"source_id": row[0], "definition": row[2], "reason": str(error)})
        else:
            accepted.append({"source_id": row[0], "id": mapping[row], "name": rendered[row][3]})
            selected.update(visited)
    if label == "NS" and len(accepted) != 31:
        raise ValueError(f"NS must include all 31 fighters: {quarantine}")
    output.mkdir(parents=True)
    resources = output / "resources"

    def emit(name, data):
        path = resources / zip_path(namespace + name)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    entries, media_used = [], set()
    for row in imports:
        if row not in selected and not (label == "NS" and row not in failures):
            continue
        try:
            closure(row, set())
        except ValueError:
            continue
        _, kind, path = row
        data, used, transforms, _ = rendered[row]
        entries.append({"id": mapping[row], "type": kind, "path": namespace + path})
        emit(path, data)
        media_used.update(used)
        transform_links.extend({"from": mapping[row], "to": target} for target in sorted(set(transforms)))
        reserved.add(mapping[row])
    for path in sorted(media_used):
        emit(path, media[path]())
    dump(output / "expansion.json", {"id": label.lower() + "-fighters", "version": "1.0.0",
                                     "objects": entries})
    report = {"pack": label, "candidate_count": len(candidates), "imported": accepted,
              "quarantined": quarantine, "transformations": transform_links,
              "support_records": len(entries) - len(accepted), "resource_count": len(media_used)}
    dump(output / "import-report.json", report)
    return report


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--base", type=Path, required=True)
    cli.add_argument("--ns", type=Path, required=True, help="Supplied LF2-NS-Expansion-DEV.zip")
    cli.add_argument("--mega", type=Path, required=True, help="Extracted lf2_mega_05 directory")
    cli.add_argument("--output", type=Path, required=True)
    args = cli.parse_args()
    with ZipFile(args.base) as base, ZipFile(args.ns) as outer:
        baseline = rows(base.read("data/data.txt"))
        reserved = {row[0] for row in baseline}
        with ZipFile(io.BytesIO(outer.read("ns_payload.zip"))) as source:
            ns_rows = [tuple(row) for row in json.loads(source.read("manifest.json"))["records"]]
            media = {canonical(name[7:]): lambda name=name: source.read(name)
                     for name in source.namelist() if name.startswith("source/") and not name.endswith("/")}
            ns = import_pack("NS", ns_rows, media, baseline, reserved, args.output / "ns")
    mega_rows = rows((args.mega / "data/data.txt").read_bytes())
    media = {canonical(file.relative_to(args.mega).as_posix()): file.read_bytes
             for file in args.mega.rglob("*") if file.is_file() and not file.is_symlink()}
    mega = import_pack("Mega", mega_rows, media, baseline, reserved, args.output / "mega")
    for report in (ns, mega):
        print(f"{report['pack']}: {len(report['imported'])}/{report['candidate_count']} fighters, "
              f"{report['support_records']} supporting records")


if __name__ == "__main__":
    main()
