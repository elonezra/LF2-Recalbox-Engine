"""Recalbox Pi 5 package builder and installer."""
import argparse
from pathlib import Path
import subprocess
import sys
from zipfile import BadZipFile

from .assets import compose
from .build import expansion, export_catalogs, legacy_delta, read_release, release
from .common import MANIFEST, digest, load, verify_payload
from .install import install_package, register


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build")
    build.add_argument("--version", required=True)
    build.add_argument("--revision", required=True)
    build.add_argument("--channel", choices=("dev", "production"), default="dev")
    build.add_argument("--private-inputs", required=True, type=Path)
    build.add_argument("--assets", type=Path)
    build.add_argument("--composed-assets", type=Path)
    build.add_argument("--defer-assets", action="store_true",
                       help="Stage manifests and small files; place the declared assets.zip in payload before verification")
    delta = commands.add_parser("legacy-delta")
    delta.add_argument("--full", required=True, type=Path)
    delta.add_argument("--port", required=True, type=Path)
    delta.add_argument("--output", required=True, type=Path)
    delta.add_argument("--defer-assets", action="store_true")
    build.add_argument("--binary", type=Path)
    build.add_argument("--base", type=Path, help="Previous release package for an incremental update")
    build.add_argument("--pack", action="append", type=Path, default=[])
    build.add_argument("--campaign-dir", action="append", type=Path, default=[])
    build.add_argument("--luac", default="luac")
    build.add_argument("--output", required=True, type=Path)
    composition = commands.add_parser("compose")
    composition.add_argument("--assets", required=True, type=Path)
    composition.add_argument("--pack", action="append", type=Path, required=True)
    composition.add_argument("--output", default="-", help="ZIP path or - to stream to stdout")
    pack = commands.add_parser("pack")
    pack.add_argument("source", type=Path)
    pack.add_argument("output", type=Path)
    catalogs = commands.add_parser("catalogs")
    catalogs.add_argument("assets", type=Path)
    catalogs.add_argument("output", type=Path)
    deploy = commands.add_parser("install")
    deploy.add_argument("package", type=Path)
    deploy.add_argument("--share", type=Path, default=Path("/recalbox/share"))
    deploy.add_argument("--allow-production", action="store_true")
    verify = commands.add_parser("verify")
    verify.add_argument("package", type=Path)
    registration = commands.add_parser("register")
    registration.add_argument("--share", type=Path, default=Path("/recalbox/share"))
    registration.add_argument("--channel", choices=("dev", "production"), default="dev")
    registration.add_argument("--allow-production", action="store_true")
    args = parser.parse_args()
    try:
        if args.command == "build":
            release(args)
        elif args.command == "legacy-delta":
            legacy_delta(args)
        elif args.command == "compose":
            packs = []
            for path in args.pack:
                manifest = load(path / MANIFEST)
                if manifest.get("kind") != "expansion":
                    raise ValueError(f"Expected expansion package: {path}")
                verify_payload(path, manifest["files"])
                packs.append((path, manifest))
            output = sys.stdout.buffer if args.output == "-" else Path(args.output)
            compose(args.assets, packs, output)
        elif args.command == "pack":
            expansion(args)
        elif args.command == "catalogs":
            export_catalogs(args.assets, args.output)
        elif args.command == "verify":
            manifest = read_release(args.package)
            verify_payload(args.package, manifest["payload"])
            print(f"{digest(args.package / MANIFEST)}  {MANIFEST}")
        elif args.command == "register":
            register(args.share.resolve(), args.channel, args.allow_production)
        else:
            install_package(args.package.resolve(), args.share.resolve(), args.allow_production)
    except (OSError, ValueError, RuntimeError, KeyError, TypeError, BadZipFile, subprocess.SubprocessError) as error:
        if isinstance(error, subprocess.CalledProcessError) and error.stderr:
            print(error.stderr, file=sys.stderr)
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
