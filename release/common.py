"""Release manifest and file inventory utilities."""
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
TARGET = "recalbox-pi5-aarch64"
MANIFEST = "release-manifest.json"
INSTALLED = ".lf2-release.json"
PORT = "lf2-all-in-ultimate"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def dump(path, doc):
    path.write_text(json.dumps(doc, sort_keys=True, indent=2) + "\n", encoding="utf-8")


def version(value):
    if not isinstance(value, str) or not re.fullmatch(r"(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}", value):
        raise ValueError(f"Expected MAJOR.MINOR.PATCH, got {value}")
    return tuple(map(int, value.split(".")))


def safe_name(name):
    if (not isinstance(name, str) or name != str(PurePosixPath(name))
            or any(not re.fullmatch(r"[A-Za-z0-9_.()+!& -]+", p) or p in (".", "..")
                   or p.endswith((".", " ")) for p in name.split("/"))):
        raise ValueError(f"Invalid package path: {name}")
    return name


def file_path(root, name):
    path = root
    for component in safe_name(name).split("/"):
        path = path / component
        if path.is_symlink():
            raise ValueError(f"Symlink in package or install: {path}")
    return path


def managed(name):
    safe_name(name)
    if name not in {
        "LICENSE", "launch.py", "hotkey.py", "gamelist.xml", "SOURCE-REVISION", "assets.zip",
        "media/ultimate.png", "defaults/config.json", "defaults/LF2_v2.0a.exe",
        "Little Fighter All In Ultimate DEV.lf2ud", "Little Fighter All In Ultimate.lf2u",
        "runtime/openlf2.aarch64", "MAP-CATALOG.json", "FIGHTER-CATALOG.json", "ITEM-CATALOG.json",
    } and not name.startswith(("runtime/scripts/", "runtime/libs.aarch64/", "runtime/licenses/")):
        raise ValueError(f"Unmanaged installation path: {name}")
    return name


def scan(root):
    if root.is_symlink() or not root.is_dir():
        raise ValueError(f"Expected a directory: {root}")
    entries = {}
    for path in sorted(root.rglob("*")):
        name = path.relative_to(root).as_posix()
        file_path(root, name)
        if path.is_file():
            entries[name] = fingerprint(path)
        elif not path.is_dir():
            raise ValueError(f"Expected a regular file or directory: {path}")
    validate_files(entries)
    return entries


def fingerprint(path):
    return {"size": path.stat().st_size, "sha256": digest(path)}


def validate_files(entries, check=safe_name):
    for name, value in entries.items():
        check(name)
        if (type(value["size"]) is not int or value["size"] < 0
                or not re.fullmatch(r"[0-9a-f]{64}", value["sha256"])):
            raise ValueError(f"Invalid file metadata: {name}")
    folded = {name.casefold() for name in entries}
    if len(folded) != len(entries) or any(
        any(str(parent).casefold() in folded for parent in PurePosixPath(name).parents)
        for name in entries
    ):
        raise ValueError("Colliding package paths")


def verify_payload(package, entries):
    if scan(package / "payload") != entries:
        raise ValueError(f"Payload checksum or inventory mismatch: {package}")


def copy(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
