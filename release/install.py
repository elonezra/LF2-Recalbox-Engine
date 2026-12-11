"""Install verified packages on a Pi with a writable Recalbox SHARE."""
import fcntl
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

from .build import read_release
from .common import (
    INSTALLED, MANIFEST, PORT, ROOT, copy, digest, dump, file_path, fingerprint, load,
    managed, verify_payload, version,
)


def port_name(channel):
    return PORT + ("-dev" if channel == "dev" else "")


def validate_runtime(port):
    if os.uname().machine != "aarch64":
        raise RuntimeError("Installation validation requires a Raspberry Pi AArch64 runtime")
    runtime = port / "runtime"
    binary = runtime / "openlf2.aarch64"
    assets = port / "assets.zip"
    installer = port / "defaults/LF2_v2.0a.exe"
    if digest(installer) not in {
        "540c485547e234b0d09595f54d067aafd7176092c308aca61868f3cbc03030e1",
        "2d9629fa1ca67d636c595842aafeb563603b97de4c8530d0bcb7641ad717e9ee",
    }:
        raise ValueError("Unsupported stock LF2 installer")
    with ZipFile(assets) as archive:
        archive.getinfo("data/data.txt")
    env = {k: v for k, v in os.environ.items()
           if k not in ("LD_LIBRARY_PATH", "LD_PRELOAD", "SDL_VIDEO_DRIVER", "SDL_RENDER_DRIVER")}
    loader = ["/lib/ld-linux-aarch64.so.1", "--library-path", str(runtime / "libs.aarch64")]
    subprocess.run([*loader, "--list", binary], check=True, env=env, timeout=30,
                   stdout=subprocess.DEVNULL)
    with tempfile.TemporaryDirectory(prefix="lf2-smoke-") as state:
        result = subprocess.run(
            [*loader, binary, "--assets-zip", assets, "--installer", installer,
             "--scripts", runtime / "scripts", "--config-dir", state, "--seed", "123",
             "--input-trace", "@350_225!,*3,u,,u,,u,,c,,*4"],
            check=True, env=env, text=True, capture_output=True, timeout=90,
        )
    if "screen=campaigns page=list" not in result.stdout:
        raise RuntimeError(f"Campaigns menu smoke failed:\n{result.stdout}\n{result.stderr}")
    print("Headless Campaigns menu smoke passed")


def recover(port, transaction):
    journal = transaction / "journal.json"
    if journal.is_file() and not (transaction / "committed").exists():
        original = load(journal)
        for name, existed in reversed(list(original.items())):
            if name != INSTALLED:
                managed(name)
            pending = file_path(transaction / "incoming", name)
            saved = file_path(transaction / "backup", name)
            live = file_path(port, name)
            if saved.exists():
                saved.replace(live)
            elif not existed and not pending.exists() and live.is_file():
                live.unlink()
    shutil.rmtree(transaction)


def soundtrack(assets):
    """Compare music resources by decoded ZIP member bytes."""
    with ZipFile(assets) as archive:
        tracks = {}
        for item in archive.infolist():
            name = item.filename.replace("\\", "/").lower()
            if name.startswith("bgm/") and not item.is_dir():
                if name in tracks:
                    raise ValueError(f"Ambiguous music resource: {name}")
                with archive.open(item) as stream:
                    tracks[name] = hashlib.file_digest(stream, "sha256").hexdigest()
        return tracks


def apply(package, port, transaction, manifest, validator):
    installed = port / INSTALLED
    if installed.is_symlink():
        raise ValueError("Installed manifest must be a regular file")
    previous = load(installed) if installed.is_file() else None
    if previous:
        if previous["channel"] != manifest["channel"]:
            raise ValueError("Installed channel mismatch")
        validate_version = version(manifest["version"])
        if validate_version <= version(previous["version"]):
            raise ValueError("Release is not newer than the installed version")
    if manifest["kind"] == "update":
        if previous and digest(installed) == manifest["base"]:
            baseline = previous["files"]
        elif not previous and "legacy_base" in manifest:
            baseline = manifest["legacy_base"]
        else:
            raise ValueError("Exact base release manifest is required")
        for name, details in baseline.items():
            if fingerprint(file_path(port, managed(name))) != details:
                raise ValueError(f"Installed base was modified: {name}")
        expected = {name: info for name, info in manifest["files"].items()
                    if baseline.get(name) != info}
        if expected != manifest["payload"]:
            raise ValueError("Update does not contain the complete delta")
    assets = file_path(port, "assets.zip")
    if assets.is_file() and "assets.zip" in manifest["payload"]:
        replacement = soundtrack(file_path(package / "payload", "assets.zip"))
        if any(replacement.get(name) != sha for name, sha in soundtrack(assets).items()):
            raise ValueError("Package would replace existing music; build from the private installed archive")
    obsolete = (set(previous["files"]) - set(manifest["files"])) if previous else set()
    if "assets.zip" in obsolete:
        raise ValueError("A release cannot remove the installed asset archive")
    changes = sorted(set(manifest["payload"]) | obsolete)
    for name in changes:
        live = file_path(port, managed(name))
        if live.exists() and not live.is_file():
            raise ValueError(f"Expected a regular installed file: {name}")
    fresh_port = not port.exists()
    transaction.mkdir(mode=0o700)
    try:
        for name in manifest["payload"]:
            copy(file_path(package / "payload", name), transaction / "incoming" / name)
        copy(package / MANIFEST, transaction / "incoming" / INSTALLED)
        copied = load(transaction / "incoming" / INSTALLED)
        if copied != manifest:
            raise ValueError("Release manifest changed during installation")
        for name, details in manifest["payload"].items():
            if fingerprint(transaction / "incoming" / name) != details:
                raise ValueError(f"Staged file checksum mismatch: {name}")
        names = {name: (port / name).is_file() for name in [*changes, INSTALLED]}
        draft = transaction / "journal.pending"
        dump(draft, names)
        draft.replace(transaction / "journal.json")
        for name in names:
            live = port / name
            if names[name]:
                saved = transaction / "backup" / name
                saved.parent.mkdir(parents=True, exist_ok=True)
                live.rename(saved)
            incoming = transaction / "incoming" / name
            if incoming.is_file():
                live.parent.mkdir(parents=True, exist_ok=True)
                incoming.rename(live)
        for name, details in manifest["files"].items():
            if fingerprint(file_path(port, name)) != details:
                raise ValueError(f"Installed checksum mismatch: {name}")
        validator(port)
        (transaction / "committed").touch()
    except BaseException:
        recover(port, transaction)
        if fresh_port and port.exists():
            for path in sorted(port.rglob("*"), key=lambda item: len(item.parts), reverse=True):
                if path.is_dir():
                    path.rmdir()
            port.rmdir()
        raise
    recover(port, transaction)


def install_package(package, share, allow_production=False, validator=validate_runtime):
    manifest = read_release(package)
    if manifest["channel"] == "production" and not allow_production:
        raise ValueError("Production requires explicit approval and --allow-production")
    name = port_name(manifest["channel"])
    port = file_path(share, f"roms/ports/{name}")
    state = file_path(share, f"saves/ports/{name}")
    state.mkdir(parents=True, exist_ok=True)
    port.parent.mkdir(parents=True, exist_ok=True)
    transaction = file_path(port.parent, f".{name}.release-transaction")
    with file_path(state, "launch.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if transaction.exists():
            recover(port, transaction)
        verify_payload(package, manifest["payload"])
        apply(package, port, transaction, manifest, validator)
    print(f"Installed {manifest['channel']} {manifest['version']} at {port}")


def register(share, channel, allow_production=False):
    """Register an installed port while retaining other systems byte-for-byte."""
    import xml.etree.ElementTree as ET

    if channel == "production" and not allow_production:
        raise ValueError("Production requires explicit approval and --allow-production")
    port = file_path(share, f"roms/ports/{port_name(channel)}")
    if not (port / INSTALLED).is_file():
        raise ValueError("Install a verified release before registering it")
    config = file_path(share, "system/.emulationstation/systemlist.xml")
    config.parent.mkdir(parents=True, exist_ok=True)
    fragment = (ROOT / "ultimate-system.xml").read_bytes()
    if channel == "dev":
        fragment = fragment.replace(b"8cec49bc-ca50-4672-9434-525c146f1df5",
                                    b"883b5788-4669-5a04-9571-ad2658df35dc")
        fragment = fragment.replace(b"lf2allinultimate", b"lf2allinultimatedev")
        fragment = fragment.replace(b"lf2-all-in-ultimate", b"lf2-all-in-ultimate-dev")
        fragment = fragment.replace(b"Ultimate\x22", b"Ultimate DEV\x22").replace(b".lf2u", b".lf2ud")
    original = config.read_bytes() if config.exists() else None
    document = original if original is not None else b'<?xml version="1.0"?>\n<systemList>\n</systemList>\n'
    tree = ET.fromstring(document)
    new = ET.fromstring(fragment)
    if tree.tag != "systemList" or document.count(b"</systemList>") != 1:
        raise ValueError("Invalid EmulationStation system list")
    if any(node.get("name") == new.get("name") for node in tree.findall("system")):
        print(f"EmulationStation already has {new.get('name')}")
        return
    if any(node.get("uuid") == new.get("uuid") for node in tree.findall("system")):
        raise ValueError("EmulationStation system UUID is already in use")
    updated = document.replace(b"</systemList>", fragment + b"</systemList>")
    ET.fromstring(updated)
    with tempfile.NamedTemporaryFile(dir=config.parent, delete=False) as pending:
        path = Path(pending.name)
        pending.write(updated)
    try:
        if (config.read_bytes() if config.exists() else None) != original:
            raise RuntimeError("EmulationStation system list changed during registration")
        if original is not None:
            backup = config.with_name(config.name + f".pre-{new.get('name')}")
            if not backup.exists():
                with backup.open("xb") as stream:
                    stream.write(original)
        if config.exists():
            path.chmod(config.stat().st_mode & 0o777)
        path.replace(config)
    finally:
        path.unlink(missing_ok=True)
    print(f"Registered {new.get('name')}")
