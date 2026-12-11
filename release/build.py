"""Build private full, incremental, and expansion packages from pinned inputs."""
from contextlib import contextmanager
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from zipfile import ZipFile

from .assets import append_records, compose, zip_path
from .items import export as export_items
from .common import (
    MANIFEST, ROOT, TARGET, copy, digest, dump, file_path, fingerprint, load,
    managed, scan, validate_files, verify_payload, version,
)


@contextmanager
def output_directory(path):
    path = path.resolve()
    if path.exists():
        raise FileExistsError(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".lf2-build-", dir=path.parent) as staging:
        output = Path(staging) / path.name
        (output / "payload").mkdir(parents=True, mode=0o700)
        output.chmod(0o700)
        yield output
        if path.exists():
            raise FileExistsError(path)
        output.rename(path)


def expansion(args):
    spec = load(args.source / "expansion.json")
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", spec["id"]):
        raise ValueError("Invalid expansion ID")
    version(spec["version"])
    if not spec.get("objects") and not spec.get("backgrounds"):
        raise ValueError("Expansion has no objects or backgrounds")
    resources = args.source / "resources"
    files = scan(resources)
    for name in files:
        zip_path(name)
    with output_directory(args.output) as output:
        for name in files:
            copy(file_path(resources, name), output / "payload" / name)
        dump(output / MANIFEST, {"schema": 1, "target": TARGET, "kind": "expansion",
                                 "id": spec["id"], "version": spec["version"],
                                 "entries": {k: spec[k] for k in ("objects", "backgrounds") if k in spec},
                                 "files": files})


def export_catalogs(assets, output):
    output.mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.executable, ROOT / "export-map-catalog.py", assets,
                    "--output", output / "MAP-CATALOG.json",
                    "--fighters-output", output / "FIGHTER-CATALOG.json"], check=True)


def compile_campaigns(payload, extra):
    catalogs = [payload / "MAP-CATALOG.json", payload / "FIGHTER-CATALOG.json"]
    for catalog, key in zip(catalogs, ("maps", "fighters")):
        rows = load(catalog)[key]
        if len({row["id"] for row in rows}) != len(rows):
            raise ValueError(f"Duplicate catalog IDs in {catalog.name}")
    sources = sorted((ROOT / "campaigns").glob("*.json"))
    sources += sorted(path for folder in extra for path in folder.glob("*.json"))
    if not sources:
        raise ValueError("No campaign sources")
    target = payload / "runtime/scripts/base/game/campaign_data.lua"
    target.unlink(missing_ok=True)
    subprocess.run([sys.executable, ROOT / "compile-campaigns.py", *sources,
                    "--maps", catalogs[0], "--fighters", catalogs[1], "--output", target], check=True)


def build_files(args, payload, assets):
    name = "Little Fighter All In Ultimate"
    extension = ".lf2u"
    if args.channel == "dev":
        name += " DEV"
        extension += "d"
    for filename in ("launch.py", "hotkey.py", "defaults/config.json"):
        copy(ROOT / "package" / filename, payload / filename)
    for filename in ("defaults/LF2_v2.0a.exe", "media/ultimate.png"):
        copy(args.private_inputs / filename, payload / filename)
    copy(ROOT / "LICENSE", payload / "LICENSE")
    runtime = args.private_inputs / "runtime"
    copy(args.binary or runtime / "openlf2.aarch64", payload / "runtime/openlf2.aarch64")
    for directory in ("libs.aarch64", "licenses"):
        shutil.copytree(runtime / directory, payload / "runtime" / directory, symlinks=True)
    scripts = payload / "runtime/scripts"
    shutil.copytree(ROOT / "OpenLF2-1.2.0/scripts", scripts, symlinks=True)
    for font in ("dejavu_sans.ttf", "droid_sans_fallback.ttf"):
        copy(runtime / "scripts/base/fonts" / font, scripts / "base/fonts" / font)
    copy(ROOT / "package/Little Fighter All In Ultimate.lf2u", payload / (name + extension))
    gamelist = (ROOT / "package/gamelist.xml").read_text(encoding="utf-8")
    if args.channel == "dev":
        gamelist = gamelist.replace(".lf2u</path>", ".lf2ud</path>").replace(
            "Ultimate.lf2ud", "Ultimate DEV.lf2ud").replace("Ultimate</name>", "Ultimate DEV</name>")
    (payload / "gamelist.xml").write_text(gamelist, encoding="utf-8")
    (payload / "SOURCE-REVISION").write_text(f"develop {args.revision}\n", encoding="ascii")
    export_catalogs(assets, payload)
    export_items(assets, payload / "ITEM-CATALOG.json")
    compile_campaigns(payload, args.campaign_dir)
    for script in sorted(scripts.rglob("*.lua")):
        subprocess.run([args.luac, "-p", script], check=True)


def read_release(path):
    doc = load(path / MANIFEST)
    if doc["schema"] != 1 or doc["target"] != TARGET or doc["kind"] not in ("full", "update"):
        raise ValueError("Unsupported release manifest")
    version(doc["version"])
    if doc["channel"] not in ("dev", "production") or not re.fullmatch(r"[0-9a-f]{40}", doc["revision"]):
        raise ValueError("Invalid release identity")
    validate_files(doc["files"], managed)
    validate_files(doc["payload"], managed)
    if any(doc["files"].get(name) != details for name, details in doc["payload"].items()):
        raise ValueError("Payload does not match final inventory")
    if "legacy_base" in doc:
        if doc["kind"] != "update" or doc["base"] is not None:
            raise ValueError("Invalid legacy update")
        validate_files(doc["legacy_base"], managed)
        if not {"SOURCE-REVISION", "assets.zip"} <= doc["legacy_base"].keys():
            raise ValueError("Legacy update must pin the installed revision and asset archive")
    if doc["kind"] == "full" and (doc["payload"] != doc["files"] or doc["base"] is not None):
        raise ValueError("Incomplete full package")
    return doc


def release(args):
    if not re.fullmatch(r"[0-9a-f]{40}", args.revision):
        raise ValueError("Expected a full Git commit SHA")
    version(args.version)
    base = read_release(args.base) if args.base else None
    if base and (base["channel"] != args.channel or version(args.version) <= version(base["version"])):
        raise ValueError("Update requires the same channel and a newer version")
    packs = []
    pack_ids = set()
    for pack in args.pack:
        manifest = load(pack / MANIFEST)
        if (manifest["schema"], manifest["kind"], manifest["target"]) != (1, "expansion", TARGET):
            raise ValueError(f"Invalid expansion package: {pack}")
        version(manifest["version"])
        if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", manifest["id"]):
            raise ValueError(f"Invalid expansion ID: {pack}")
        if manifest["id"] in pack_ids:
            raise ValueError(f"Duplicate expansion: {manifest['id']}")
        pack_ids.add(manifest["id"])
        verify_payload(pack, manifest["files"])
        packs.append((pack, manifest))
    expansions = [{"id": m["id"], "version": m["version"], "sha256": digest(p / MANIFEST)}
                  for p, m in packs]
    prior_packs = base.get("expansions", []) if base else []
    if expansions[:len(prior_packs)] != prior_packs:
        raise ValueError("Pass existing expansion packages in their original order before adding new packs")
    with output_directory(args.output) as output:
        payload = output / "payload"
        assets = args.assets or args.private_inputs / "assets.zip"
        if args.composed_assets:
            if not packs:
                raise ValueError("--composed-assets requires the source --pack inputs")
            verify_composition(assets, packs, args.composed_assets)
            assets = args.composed_assets
        elif packs:
            composed = output / "expanded-assets.zip"
            compose(assets, packs, composed)
            assets = composed
        build_files(args, payload, assets)
        for filename, key, field in (("MAP-CATALOG.json", "maps", "backgrounds"),
                                      ("FIGHTER-CATALOG.json", "fighters", "objects")):
            rows = {row["id"]: row for row in load(payload / filename)[key]}
            for _, pack in packs:
                for entry in pack["entries"].get(field, []):
                    if field == "objects" and entry.get("type", 0) != 0:
                        continue
                    if rows.get(entry["id"], {}).get("status") != "metadata_read":
                        raise ValueError(f"Unreadable expansion definition: {entry['path']}")
        files = scan(payload)
        files["assets.zip"] = fingerprint(assets)
        validate_files(files, managed)
        changed = {name: info for name, info in files.items() if not base or base["files"].get(name) != info}
        for name in files.keys() - changed.keys() - {"assets.zip"}:
            (payload / name).unlink()
        finish_payload(output, changed, assets, args.defer_assets,
                       owns_assets=bool(packs and not args.composed_assets))
        dump(output / MANIFEST, {
            "schema": 1, "target": TARGET, "kind": "update" if base else "full",
            "channel": args.channel, "version": args.version, "revision": args.revision,
            "base": digest(args.base / MANIFEST) if base else None,
            "expansions": expansions,
            "files": files, "payload": changed,
        })


def verify_composition(base, packs, composed):
    with ZipFile(base) as original, ZipFile(composed) as result:
        old = {item.filename: item for item in original.infolist()}
        new = {item.filename: item for item in result.infolist()}
        catalog = original.read("data/data.txt")
        names = {name.replace("\\", "/").lower() for name in old}
        added = set()
        objects, maps = [], []
        for _, pack in packs:
            for name, details in pack["files"].items():
                if name in names or name in added:
                    raise ValueError(f"Pack collision: {name}")
                added.add(name)
                with result.open(name) as stream:
                    if hashlib.file_digest(stream, "sha256").hexdigest() != details["sha256"]:
                        raise ValueError(f"Composed asset checksum mismatch: {name}")
            objects.extend(pack["entries"].get("objects", []))
            maps.extend(pack["entries"].get("backgrounds", []))
        catalog = append_records(catalog, "object", objects, names | added)
        catalog = append_records(catalog, "background", maps, names | added)
        if (len(new) != len(result.infolist()) or set(new) != set(old) | added
                or result.read("data/data.txt") != catalog):
            raise ValueError("Composed catalog or member inventory mismatch")
        for name, info in old.items():
            other = new[name]
            if name != "data/data.txt" and (info.CRC, info.file_size) != (other.CRC, other.file_size):
                raise ValueError(f"Composed archive changed a base resource: {name}")


def finish_payload(output, changed, assets, defer, owns_assets=False):
    if "assets.zip" in changed and not defer:
        target = output / "payload/assets.zip"
        if owns_assets:
            assets.rename(target)
        else:
            copy(assets, target)
    if owns_assets and assets.exists():
        assets.unlink()
    retained = {name: info for name, info in changed.items() if not defer or name != "assets.zip"}
    verify_payload(output, retained)


def legacy_delta(args):
    """Stage an update against an exact pre-release installation inventory."""
    full = read_release(args.full)
    if full["kind"] != "full" or full["channel"] != "dev":
        raise ValueError("Legacy migration requires a full DEV package")
    verify_payload(args.full, full["payload"])
    if args.port.name != "lf2-all-in-ultimate-dev":
        raise ValueError("Legacy migration is scoped to the DEV port")
    original = {}
    for name in full["files"]:
        item = file_path(args.port, managed(name))
        if item.is_file():
            original[name] = fingerprint(item)
    if not {"SOURCE-REVISION", "assets.zip"} <= original.keys():
        raise ValueError("Expected an existing DEV installation")
    changed = {name: info for name, info in full["files"].items() if original.get(name) != info}
    with output_directory(args.output) as output:
        for name in changed.keys() - {"assets.zip"}:
            copy(args.full / "payload" / name, output / "payload" / name)
        finish_payload(output, changed, args.full / "payload/assets.zip", args.defer_assets)
        dump(output / MANIFEST, {**full, "kind": "update", "payload": changed, "legacy_base": original})
