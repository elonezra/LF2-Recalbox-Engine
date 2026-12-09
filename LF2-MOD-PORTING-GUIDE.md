# Porting Little Fighter 2 mods to Recalbox ARM64

Little Fighter All In Ultimate is the reference implementation. Its isolated OpenLF2 1.2.0 build ran on a Raspberry Pi 5 with Recalbox **10.1.2**, AArch64 and 16 KiB pages. EmulationStation scanned the game and added it to Ports. That establishes deployment and menu discovery. The installed binary passed headless gameplay checks on the Pi. Live HDMI gameplay and physical controller input remain unverified, and Recalbox 10.1.1 has no test result.

The source archive was already on SMB at `SHARE/LF2 All-In-Ultimate.rar` (local Pi path `/recalbox/share/LF2 All-In-Ultimate.rar`). Pin the archive by SHA-256 because the community download can change while keeping the same title. The OpenLF2 base was release 1.2.0. [Ultimate release page](https://www.lf2.co.il/Downloads/ShowDownload.asp?id=309) · [OpenLF2 source](https://github.com/OpenLF2/OpenLF2)

## Source layout

Paths below are relative to the porting workspace unless an absolute path is shown.

| Path | Purpose |
| --- | --- |
| `pristine/OpenLF2-1.2.0/` | Unmodified source used for comparison. |
| `OpenLF2-1.2.0/` | Patched build tree. |
| [package/source/openlf2-ultimate.patch](package/source/openlf2-ultimate.patch) | Authoritative C++ and Lua diff. Apply to a clean 1.2.0 tree with `patch -p1` from that tree. |
| `audit-assets.py`, `pack-assets.py`, `prepare-stage.py` | Archive/reference audit, resource ZIP builder and Ultimate stage conversion. They use workspace-relative paths and Ultimate-specific input assumptions. |
| `build-native.py`, `fetch-sdk.py` | Reference build and SDK preparation scripts. The build script uses the Pi's AArch64 libraries and staged SDK. |
| `package/runtime/scripts/`, `package/runtime/openlf2.aarch64` | Runtime Lua tree and branded native binary. |
| `package/launch.py`, `package/hotkey.py`, `package/defaults/config.json` | Launch, Recalbox exit-chord integration and initial controller settings. |
| `package/diagnostics/` and `diagnostics/` | Archive inventory, asset audit, roster CSV, parser output and native test logs. |

## Why stock OpenLF2 could not load Ultimate

Stock OpenLF2 loaded LF2 v2.0a assets from the pinned original installer. It needed a resource overlay to see the mod's replacement DAT files, sprites, sounds and backgrounds. The stock Lua catalog also enforced **400 character records, 500 objects and 100 backgrounds**. Ultimate contained **404 character definitions, 1,058 active object records and 139 background entries**. The enabled fighter count was **395**, so the active roster alone did not exceed the stock 400-fighter Lua guard. The object and background limits and stock visibility and random-selection rules still needed changes.

After the catalog and resources were available, some files hit stricter assumptions in the parser. Examples included long sprite paths and frame names, extra interaction and body blocks, out-of-range integer literals, and trailing DOS EOF markers. Windows-style separators, duplicate separators, case differences and nonbreaking spaces created additional lookup and tokenization failures. The Windows release also ships a modified `lf2.exe`, `ddraw.dll` and `allin_core.dll`. Accepting its data resolves file and parser failures. Additional Windows gameplay semantics require their own implementations.

## Implemented C++ changes

| Exact path in OpenLF2 1.2.0 | Change and effect |
| --- | --- |
| `src/app/application.cpp` | Added optional `--assets-zip PATH` to argument parsing and help. Opened it once with libzip in read-only mode and attached the archive to `GameResources` using RAII. Resource reads validate the virtual path, then retain priority for packaged script assets and the reserved `pe/` namespace. For normal game paths they consult the mod ZIP before falling back to the stock installer. Each ZIP read uses the entry index, a 96 MiB per-entry limit and a loop that reports truncated reads. Only the requested entry is decompressed. |
| `src/adapters/luajit/runtime.cpp` | Increased the script resource delivery limit from 4 MiB to 32 MiB. This check runs after the resource read. For ZIP entries the earlier 96 MiB guard is the allocation bound, so the Lua limit does not cap temporary native allocation at 32 MiB. |
| `src/resources/data_file.cpp` | After DAT decoding, removed a DOS EOF byte (`0x1A`) within the final two bytes and any byte after it. Embedded NUL and EOF bytes still trigger errors. |
| `src/resources/object_data.cpp` | Increased sprite-sheet and portrait (`head:`) path limits from 40 to 512 and status icon (`small:`) paths from 36 to 512. Increased frame-name tokens from 20 to 200. Updated overflow messages for `itr:` and `bdy:` lists. |
| `include/openlf2/resources/object_data.hpp` | Increased the independent per-frame interaction and body block limit from 5 to 32. The 400 frame slots per object, 10 sprite sheets and 500 cells per sheet remain. A fighter roster count and the frame-slot count describe different limits. |
| `include/openlf2/detail/resources/scan_stream.hpp` | Saturated signed decimal integers at the appropriate 32-bit bound while consuming all digits. Previously overflow produced a parser error. Saturation preserves loadability and can affect gameplay when the original runtime handled extreme values differently. |

The mod ZIP branch serves supplied BMP bytes directly. The stock installer fallback retains OpenLF2's existing conversion for its RLE8 bitmaps. Future packages should verify decoding, transparency, sprite grids, frame-to-cell mappings and facing or mirror variants in the actual renderer.

## Implemented Lua and data changes

| Exact path in OpenLF2 1.2.0 | Change and effect |
| --- | --- |
| `scripts/base/game/catalog.lua` | Normalized both byte forms of nonbreaking space to ordinary spaces before catalog parsing and word checksumming. Normalized path case and separators, removed the three stock catalog ceilings and cleared stock ID-family hiding for Ultimate. Retained source IDs, ordered records and the existing first-entry-wins `by_id` map. Redirected only `data/boss.dat` to the corrected `data/ultimate-boss.dat`. |
| `scripts/base/game/background.lua` | Canonicalized backslashes, repeated slashes and case. Removed a stock filename pattern that rejected names outside the base game's conventions. |
| `scripts/base/game/constants.lua` and `scripts/base/game/match.lua` | Moved symbolic Random and Lee on the road background values from 100 and 99 to −1 and −2 so they cannot collide with real rows. Random samples the actual catalog size. |
| `scripts/base/game/object_data.lua` and `scripts/runtime/bootstrap.lua` | Changed the object definition memo table to weak values using `setmetatable({}, {__mode = "v"})` and exposed `setmetatable` to the sandbox. Active match references keep definitions alive. When those references disappear, Lua collection may reclaim the definitions. |
| `scripts/base/game/sounds.lua` | Canonicalized path separators and skipped item sound tokens beginning with `#`. |
| `scripts/base/game/stage.lua` | Read `data/ultimate-stage.txt` through the existing native stage parser. |
| `scripts/base/ui/character_select.lua` | Reused `catalog.selectable(fighter)` for random eligibility instead of the stock maximum ID. Preserved standard Left/Right, added Up/Down stepping through 20 selectable entries, and retained OpenLF2's controller-driven picker. |

`pack-assets.py` derives the member list from the complete RAR inventory, strips the archive's wrapper directory, writes lowercase relative keys, filters extensions and rejects unsafe or unhandled archive paths. It extracts in batches into temporary directories and checks member sizes before packing. It logs canonical key collisions and continues with the first entry. For a new mod, resolve each such collision explicitly or fail the build. The shipped resource ZIP contains **14,694** copied data/media members and three local additions. The complete archive inventory covered **15,168** files. Mod EXEs and DLLs were excluded from the resource ZIP. The launcher uses a separately pinned stock LF2 installer as a data container and never runs it.

The three local ZIP additions were:

- `data/ultimate-stage.txt` — `prepare-stage.py` decoded the five standard campaign files, three boss files and survival data under `data/stage/`, stripped comments and offset stage IDs to fit the stock stage reader's slots. It imported 29 segments.
- `data/ultimate-boss.dat` — restored Boss frame 72 and its predecessor link from the surrounding authored frames. Keep this type of repair narrowly scoped and log the before and after.
- `sprite/sys/marshall_sb.bmp` — substituted Marshall's normal status icon for a missing alternate icon. Jae's missing `sprite/sys/jae_2.bmp` was left as a reported issue. Other initially flagged paths involved repeated separators or commented item sound tokens.

The audit found **zero duplicate object IDs**. IDs are links used by spawns, transformations and stage participants, so preserve them and keep roster display index separate from runtime object ID. For new mods, generate a report of duplicate IDs and dangling references before changing anything. Automatically renumbering can silently redirect a move or stage wave. Preserve disabled records in the archive and report them separately. The Ultimate baseline kept nine disabled definitions outside the picker and retained even the enabled entry named `(Not_Playable)`.

## Memory and asset loading

The picker reads character header data to build rows and locate portraits. Reading headers still requires obtaining their source DAT bytes. The engine does not create full sprite textures for every row. Portraits are requested when drawn and match objects load as needed. An ordered fighter list supports picker navigation, and the existing object-ID map supports lookup outside the picker.

The port reused the **128 MiB texture cache** in `src/adapters/sdl/platform.cpp`. It creates textures on demand and clears the cache when it would exceed its byte or entry limit. This is a bounded cache with bulk eviction. The native implementation did not add LRU eviction or a per-match texture flush. Weak Lua values address retained object definitions independently of GPU textures, and collection timing remains under Lua's control. The ZIP sits on disk and only requested members are read into memory. The complete 395-character navigation trace touched 405 distinct bitmap resources over time. That number measures resources accessed, not simultaneous residency.

Headless two-player Versus and Stage traces sampled roughly **72 MiB** and **74 MiB** peak process RSS respectively, with approximately **2 seconds** wall time per synthetic trace. These runs exclude live GPU texture allocations and do not establish cold-launch latency or latency after many successive matches.

## Windows behavior and fidelity

| Behavior | Native result |
| --- | --- |
| Large catalog and usable picker | Recreated with catalog and picker changes. The Ultimate Windows selection layout and richer custom menu were not ported. |
| Star power rankings | Original ranking artwork appears in the portraits. Ace's four-star portrait was byte-identical to the original gallery image. A separate numerical ranking system or gameplay modifier was not implemented. |
| Standard moves, projectiles, summons and transformations | Existing OpenLF2 behavior consumes the authored DAT frames. Synthetic checks verified Firen's combination entering frame 235 and spawning object 210. Low-health Louis entered frame 300, became LouisEX (ID 50), and spawned 204, 217 and 218. These results verify representative stock-compatible semantics. |
| Standard and split Stage files | Translated to existing stage definitions. Two-player co-op reached the first wave. The hidden special campaign, enhanced Stage damage rules and some metadata-driven branches have no native implementation. |
| `allin_core.dll`, `ddraw.dll`, AngelScript AI, extended frame/interaction semantics, timers and HUD | No equivalent plugin host, ABI, scripting bridge or complete semantic adapter was implemented. Successfully parsing a file or logging an unknown token provides no evidence of the Windows mechanic. Unknown tokens can also be harmless comments or authored typos. |

Full roster QA reached selection and six Versus fixture frames for all **395** enabled fighters. **0** have complete verified move sets, **2** have known partial fidelity and **393** remain unclassified for full gameplay. **0** failed at startup or selection. Reproduce unsupported behavior from author documentation, data and expected gameplay traces with explicit fixtures for affected characters. The reference port deliberately left unknown mechanics documented where their behavior could not be established.

## Reusing the approach on another mod

1. **Pin inputs.** Start with a clean OpenLF2 1.2.0 tree or review every hunk against the chosen newer revision. Record the mod archive hash, upstream version and target Recalbox version and page size.
2. **Inventory statically.** Check archive integrity, identify the actual game directory and enumerate DAT catalogs, background files, stages, sounds, sprites, configuration, Windows EXEs/DLLs and scripts. Index canonical asset paths and keep the original spelling in audit output. Check sprite, sound, spawn, transform and stage references and assign a diagnosis to every unresolved reference.
3. **Build an isolated data overlay.** Use the ZIP loader and catalog support where needed. Keep each mod's named fallback art, repair redirects, visibility, audio conventions and stage translation in its own data or Lua configuration. The shipped patch hardcodes Ultimate's Boss redirect, stage filename and visibility changes. Review those hunks individually before using it for another mod.
4. **Add mechanics where the engine already owns them.** Use Lua for supported simulation and menu extensions. Add C++ only for parser, decoder or resource capabilities that need it. Derive a small fixture for each new field or state with expected frame, object, health and timing results. Preserve unsupported data in the audit and list affected characters.
5. **Build against the target ABI.** The reference build used GCC 14, C++23, the staged AArch64 SDK, SDL 3.4.0 headers, copied SDL/FFmpeg runtime libraries, libzip and LuaJIT. It compiled with `-O2 -DOPENLF2_DEFAULT_JIT=0` and linked with `-Wl,-z,max-page-size=65536` for page alignment. Inspect ELF architecture, segment alignment and library dependencies against the target. Use a clean build for header edits because `build-native.py`'s timestamp shortcut tracks only source files.
6. **Verify before publishing.** Run asset ZIP CRC and transfer SHA-256, loader dependency and parser checks, then exercise the entire enabled roster and stage fixtures. Measure cold launch, sustained RSS and texture residency on the target. Run Versus, stage co-op and four-player selection, then verify a physical controller-only launch, Xbox and PlayStation simultaneously, the exit chord, relaunch and a smoke run of the original port. Report selection coverage separately from full move parity.
7. **Deploy over SMB into a unique Ports directory.** In the reference port the paths are `/recalbox/share/roms/ports/lf2-all-in-ultimate/` and `/recalbox/share/saves/ports/lf2-all-in-ultimate/`. The launcher uses `/lib/ld-linux-aarch64.so.1` with `runtime/libs.aarch64` and passes `--installer`, `--assets-zip`, `--scripts`, and `--config-dir`. Copy the launcher, native runtime, data ZIP, reviewed controller defaults, ROM marker, artwork and gamelist together. Back up `/recalbox/share/system/.emulationstation/systemlist.xml` before appending a unique registration. Compare prior entries, reload EmulationStation after any active game has exited and confirm the frontend log records the entry in Ports. Rollback removes only the added registration and moves the isolated game directory out of Ports. [Installation and rollback details](INSTALL.md)

### Proposed improvements

- Move mod policy into a manifest consumed by a shared resource adapter. Include selection rules, redirects, stage mapping and checksums so a new mod can reuse the engine without inheriting Ultimate policy.
- Derive a small roster index at packaging time with ID, rank artwork, visibility and portrait path. Validate it against source checksums. This would avoid reading every character DAT header on startup.
- Track unsupported DAT fields by object, frame and use in gameplay. Emit diagnostic records for integer saturation, missing references and fallback assets. Make unresolved canonical collisions build failures.
- Measure live GPU memory and cache churn before replacing bulk eviction with an LRU or pinning current-match sheets. Add a long-run trace that cycles matches and returns to the picker to measure whether memory plateaus.

## Applicability to LF2-RN

**The workflow applies. Compatibility with LF2-RN is unverified.** The specific LF2-RN build and its archive were not examined for this port, so the name alone establishes neither the base LF2 version nor its dependence on executable patches. Start with its exact archive and hash. Check whether it uses the classic LF2 DAT format and stock resource types, then inventory custom binaries, scripts, state codes, interaction kinds, stage directives and sprite conventions. The reusable starting points are the resource overlay, dependency isolation, canonical paths, audit, catalog handling and QA fixtures. The Ultimate stage conversion, Boss repair, portrait assumptions and roster rules require RN-specific evidence before reuse.

If RN gameplay is expressible using existing LF2 DAT behavior, an overlay and targeted Lua changes may be enough. If essential actions are implemented by its Windows executable or DLLs, implement those mechanics in native Lua or C++ only once the expected behavior is understood and can be tested. A practical first milestone is a native smoke run with one stock-style fighter, one RN-specific fighter and one representative stage, followed by an audit of the moves that rely on extensions.

## Published evidence

- [Compatibility and QA report](COMPATIBILITY-QA.md)
- [Native test summaries](diagnostics/) and [gameplay fixtures](gameplay/)
- [Installation and rollback instructions](INSTALL.md)

The full archive inventory, generated roster, installation ZIP and raw parser traces are local build artifacts. Run the supplied audit against your own archive to regenerate the inventory and roster.
