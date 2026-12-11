# Nintendo & Sega and LF2 Mega

Use the authorized Nintendo & Sega DEV ZIP and extract the Mega 7z with 7-Zip as data. The original NS 7z is optional. The DEV ZIP includes the prepared `ns_payload.zip`; the importer reads that payload and does not execute its old installer or any source binaries.

```sh
python3 -m release.import_fighters --base "$BASE/assets.zip" \
  --ns "$PRIVATE/LF2-NS-Expansion-DEV.zip" --mega "$EXTRACTED/lf2_mega_05" \
  --output "$PRIVATE/imports"
python3 -m release pack "$PRIVATE/imports/ns" "$PRIVATE/ns-pack"
python3 -m release pack "$PRIVATE/imports/mega" "$PRIVATE/mega-pack"
```

Keep the pack order NS then Mega. Generation allocates unused IDs 400–997 deterministically against the exact base catalog. Separate resource namespaces keep both packs independent of the original art and sound paths. Source-specific object references and native 8000-series transformation states are translated together. Standard utility objects are shared only when their type and definition path match. The importer preserves authored frame numbers and combo fields. Mega’s duplicate source IDs have separate destination records; references that cannot be resolved from the source record are quarantined with their dependency chain. A similarly numbered Ultimate object is insufficient to identify a missing Mega dependency.

The `expansions/` directory records the reviewed IDs and names for this baseline. Check generated manifests against it before building. Changing the baseline catalog can change allocations. Never reuse IDs from an installed release for a different character. The Mega report lists the failed candidates. Source art, sound, full archives and package payloads stay in authorized storage.

Use the full build and pack instructions in [RELEASE.md](RELEASE.md). On a Pi with limited writable scratch space, stream the combined ZIP with `python3 -m release compose --assets "$BASE/assets.zip" --pack "$PRIVATE/ns-pack" --pack "$PRIVATE/mega-pack"`. Its stdout is binary ZIP data. Send it directly to the authorized private file store, then build with `--composed-assets FILE` and the same pack inputs. This validates the complete member inventory, imported resource checksums, unchanged base member CRCs and sizes, and exact catalog additions. With `--defer-assets`, copy that archive into the staged `payload/assets.zip` on the private store before running `release verify`.

For DEV installs predating release manifests, `python3 -m release legacy-delta --full FULL_PACKAGE --port DEV_PORT --output UPDATE_PACKAGE` pins the existing DEV revision and assets, checks the exact base inventory on install, and includes only changed files. Future updates can use the normal manifest-based delta workflow. Deploy with the game closed and keep the previous revision and assets for rollback.

`python3 -m release.items ASSETS_ZIP ITEM-CATALOG.json` exports pickup types 1, 2, 4 and 6, including authored collision bodies, attack interactions, throwing frame and resting pickup geometry indicators. Missing dependency paths are relative to the archive; a stock installer resource can still satisfy one. Visual review is tied to the reviewed sprite checksum. The soccer ball is object **110**, type **4**, from `data/soccerball.dat`. Menorah is **156**, hamantaschen is **128**, and painted rock sprites were verified for **9873** and **654**. The stock stone record **170** points to a blank sheet in this Ultimate archive. The item catalog is maintained on develop and does not change the football feature branch.

Run `python3 tests/native_expansion_smoke.py --port DEV_PORT --assets ZIP --scripts SCRIPTS --pack NS_IMPORT --pack MEGA_IMPORT` to load the imported definitions in the real engine, exercise four simultaneous fighter slots, discover declared combos, and check representative opoints and transformations. The probe builds an isolated script tree and uses temporary state. It does not inject QA code into deployed scripts. The smoke test does not establish complete move-by-move fidelity or physical controller behavior.
