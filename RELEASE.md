# LF2 All In Ultimate releases for Recalbox on Raspberry Pi 5

The release tools assemble a Pi 5 runtime, launcher, game assets, and authored campaigns into a versioned directory package. Run the commands from the repository root with Python 3.11 or newer and `luac`. Installation and the headless hardware check require AArch64 Recalbox and a writable SHARE root. Stop the game before deploying. The installer takes the same launch lock as the game.

## Build in DEV

Keep the installer, asset archive, cover art, native libraries, fonts, and output packages in authorized private storage. The private input directory uses the layout of an existing authorized DEV port. It must contain `assets.zip`, `defaults/LF2_v2.0a.exe`, `media/ultimate.png`, and these paths under `runtime/`.

- `openlf2.aarch64` and its matching `libs.aarch64/` and `licenses/`
- `scripts/base/fonts/dejavu_sans.ttf` and `scripts/base/fonts/droid_sans_fallback.ttf`

Source scripts, default settings, and launcher come from the checkout. Use `--binary` to include a freshly built binary from the pinned checkout. See [INSTALL.md](INSTALL.md) and `build-native.py` for native build inputs. The packaging tool does not infer binary provenance. Record the native build source alongside the manifest in private storage.

```sh
python3 -m unittest discover -s tests -p test_release.py
for test in tests/*_fixture.lua; do luajit "$test" || exit; done

python3 -m release build --version 0.1.0 --revision "$ENGINE_COMMIT" \
  --private-inputs "$PRIVATE_INPUTS" --output "$PRIVATE_RELEASES/dev-0.1.0"
python3 -m release verify "$PRIVATE_RELEASES/dev-0.1.0"
python3 -m release install "$PRIVATE_RELEASES/dev-0.1.0" --share "$DEV_SHARE"
python3 -m release register --share "$DEV_SHARE"
```

Set `ENGINE_COMMIT` to the full SHA of the checkout used for the build. To install on an isolated Pi without an existing registration, run `register` once, then reload EmulationStation. Registration retains other entries and saves the previous system list. Run it with EmulationStation idle. You can also launch the port directly with `python3 <installed-port>/launch.py` from a Recalbox console. The package includes the required resources and does not use a previous LF2 install.

Use `--base "$PRIVATE_RELEASES/dev-0.1.0"` and increase the version to build an incremental package. A delta carries only changed files plus a complete final inventory, and can remove files owned by the prior manifest. Both the exact base manifest digest and base file checksums must match. On an existing unpackaged installation, install one full package first. Keep the base package manifest to build future deltas.

The manifest records the target, channel, semantic version, engine revision, expansion versions, sizes, SHA-256 hashes, and required base manifest hash. `verify` prints the release manifest digest for distribution over a trusted channel. Compare it with the digest recorded by the build operator before installing a transferred package. SHA-256 detects corruption and mismatches. Distribution authentication depends on who supplies the expected digest and packages.

## Expand content and integrate campaigns

Build a modular pack with `python3 -m release pack PRIVATE_SOURCE PRIVATE_PACK`. Supply an `expansion.json` and a `resources/` directory that mirrors asset ZIP paths. An example manifest follows.

```json
{
  "id": "training-grounds",
  "version": "1.0.0",
  "objects": [{"id": 9500, "type": 0, "path": "data/training-fighter.dat"}],
  "backgrounds": [{"id": 9500, "path": "bg/training/bg.dat"}]
}
```

Use free IDs within each catalog, lowercase resource paths, and definitions that include or reference all required sprites, sounds and related records. Type 0 registers a fighter; other supported object types can supply dependencies. Pass the previous packs in their original order before adding any new packs. Add packs to a release with repeated `--pack PRIVATE_PACK` options. The builder rejects path overwrites and duplicate IDs, appends records to preserve existing picker and map indices, and regenerates both catalogs for the composed archive. An incremental release containing a changed asset archive includes the complete composed ZIP. The source expansion package contains only its own additions.

Place new authored JSON in `campaigns/`, or supply additional source directories with `--campaign-dir DIR`. Each build compiles all campaigns against its actual catalogs, including expansion entries, and fails on unresolved references or duplicate campaign IDs. Author against the resulting map row and ID and exact fighter ID and name. Pass prior external campaign directories again for incremental builds. Never recycle campaign IDs or reorder existing chapter positions with live checkpoints. To refresh checked-in base metadata, run `python3 -m release catalogs PRIVATE_ASSETS_ZIP CATALOG_OUTPUT_DIR`, review both JSON files, and commit only their metadata.

## Installation and promotion

The installer verifies the package, stages the changes on the target filesystem, and keeps a journal and backups while applying them. It verifies installed files, checks AArch64 dependencies and the stock installer, then runs the Campaigns menu headlessly with a temporary configuration. A failed check restores the previous managed files and manifest. After an interruption, run the installer again with the same package to recover and retry. Allow enough free space for the incoming delta while the old files are still present. Power loss during filesystem writes can require normal filesystem recovery.

The separate `saves/ports/<port>` directory holds user settings and campaign checkpoints. Installation does not replace it or unmanaged files in the port directory. An update with the same assets leaves the ZIP in place. An assets-changing package must retain every existing BGM entry byte-for-byte after decompression. Use the authorized installed ZIP as the base to retain private music when composing expansions.

Before promotion, build and test the full package and the exact incremental upgrade chain in DEV. Verify campaign selection, Versus, Stage, expansion entries, and state preservation after a successful update and an injected validation failure. Record the versions, manifest digests, engine revision and test results. DEV is the default channel. To produce a production candidate, rebuild with the same reviewed inputs and `--channel production`; use production manifests for production deltas. Installation or registration on production requires separate approval and `--allow-production`. Never push packages, private configuration, original game assets or music to the source repository.

See [EXPANSIONS.md](EXPANSIONS.md) for source imports, the legacy DEV migration, and the pickup item catalog.
