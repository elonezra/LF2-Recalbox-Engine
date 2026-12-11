"""Compose private asset packs by appending LF2 catalog records."""
from copy import copy
import re
import shutil
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


def zip_path(name):
    if not re.fullmatch(r"[a-z0-9_. /+()!&-]+", name) or any(
        part in ("", ".", "..") for part in name.split("/")
    ):
        raise ValueError(f"Invalid asset path: {name}")
    if name == "data/data.txt" or name.startswith(("scripts/", "mods/")):
        raise ValueError(f"Reserved asset path: {name}")
    return name


def append_records(data, section, records, names):
    start, end = (f"<{section}>".encode(), f"<{section}_end>".encode())
    if data.count(start) != 1 or data.count(end) != 1:
        raise ValueError(f"Expected one {section} section")
    position = data.index(end)
    old = data[data.index(start):position]
    if not old:
        raise ValueError(f"Invalid {section} section")
    used = set(map(int, re.findall(rb"(?m)^[ \t]*id:[ \t]*(\d+)", old)))
    lines = []
    for row in records:
        number, path = row["id"], zip_path(row["path"])
        if type(number) is not int or not 0 <= number <= 1000000 or number in used:
            raise ValueError(f"Invalid or already registered {section} ID: {number}")
        if path not in names or not path.endswith((".dat", ".txt")) or " " in path:
            raise ValueError(f"Invalid catalog definition: {path}")
        used.add(number)
        if section == "object":
            kind = row.get("type", 0)
            if type(kind) is not int or kind not in range(7):
                raise ValueError(f"Invalid object type: {kind}")
            lines.append(f"id: {number} type: {kind} file: {path}\n")
        else:
            lines.append(f"id: {number} file: {path}\n")
    return data[:position] + "".join(lines).encode("ascii") + data[position:]


def compose(base, packs, output):
    with ZipFile(base) as source, ZipFile(output, "x", compression=ZIP_DEFLATED) as result:
        original = {name.replace("\\", "/").lower() for name in source.namelist()}
        added = {}
        objects, backgrounds = [], []
        for pack, manifest in packs:
            spec = manifest["entries"]
            objects.extend(spec.get("objects", []))
            backgrounds.extend(spec.get("backgrounds", []))
            for name in manifest["files"]:
                zip_path(name)
                if name in original or name in added:
                    raise ValueError(f"Assets may only be added: {name}")
                added[name] = pack / "payload" / name
        names = original | added.keys()
        catalog = append_records(source.read("data/data.txt"), "object", objects, names)
        catalog = append_records(catalog, "background", backgrounds, names)
        result.comment = source.comment
        for info in source.infolist():
            with result.open(copy(info), "w", force_zip64=info.file_size >= 2**31) as dest:
                if info.filename == "data/data.txt":
                    dest.write(catalog)
                else:
                    with source.open(info.filename) as stream:
                        shutil.copyfileobj(stream, dest, 1024 * 1024)
        for name, path in sorted(added.items()):
            info = ZipInfo(name)
            info.compress_type = ZIP_DEFLATED
            with path.open("rb") as stream, result.open(info, "w", force_zip64=True) as dest:
                shutil.copyfileobj(stream, dest, 1024 * 1024)
