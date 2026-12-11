# LF2 Recalbox Engine

Source and development tools for the Raspberry Pi 5 AArch64 port of Little Fighter All In Ultimate. The engine is based on [OpenLF2 1.2.0](https://github.com/OpenLF2/OpenLF2/tree/v1.2.0). The [porting guide](LF2-MOD-PORTING-GUIDE.md) maps the changes to the original paths, and the [QA report](COMPATIBILITY-QA.md) records coverage and limitations.

- `OpenLF2-1.2.0/` is the patched C++ and Lua tree. `package/source/openlf2-ultimate.patch` is the corresponding upstream diff.
- `build-native.py` is the reference Recalbox build, including libzip linkage and alignment for 16 KiB targets. `fetch-sdk.py` documents the Debian SDK inputs.
- `audit-assets.py`, `pack-assets.py` and `prepare-stage.py` operate on your local mod archive or extracted data. Review their input paths and prepare the inventory first. The porting guide documents the three local asset additions.
- `trace.sh`, `test-matches.py` and `gameplay/` contain the synthetic test runner and Lua fixture patches. Apply fixture patches to a temporary copy of the Lua tree with `patch -p1` and run the native binary with `--scripts` pointing to the copy. Keep fixture code out of the release scripts.
- The launcher, controller defaults and registration template are included under `package/` and at the repository root. The installer expects a locally assembled bundle with the structure described in [INSTALL.md](INSTALL.md).

Run commands from the repository root. Supply the AArch64 SDK under `sdk/`, SDL 3.4.0 headers under `SDL-release-3.4.0/`, and compatible ARM64 runtime libraries. The reference build script uses fixed Recalbox paths for some libraries. Supply a verified stock LF2 v2.0a installer and a separately obtained Ultimate archive. The Windows installer serves as a resource container.

Original LF2 and Ultimate assets, generated packages, compiled libraries, and upstream media and fonts are omitted from this repository. Obtain the stock OpenLF2 fonts from the pinned upstream release if packaging the full Lua runtime. OpenLF2's MIT license and third-party notices are preserved. Their scope does not extend to the original games or their assets.

## Release packages

See [RELEASE.md](RELEASE.md) for DEV builds, incremental updates, expansion packs, campaign compilation, and installation rollback.
