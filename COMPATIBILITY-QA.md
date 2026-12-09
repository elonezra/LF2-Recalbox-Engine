# Little Fighter All In Ultimate compatibility and QA

This is a native compatibility port of the RAR supplied on the Recalbox share. It uses an isolated OpenLF2 1.2.0 AArch64 build and the original port's SDL and controller integration. The connected Pi runs Recalbox **10.1.2** with 16 KiB pages. Recalbox 10.1.1 remains untested.

## Character results

| Classification | Count |
| --- | ---: |
| Enabled characters that loaded, appeared in selection, and ran a six-frame native Versus smoke test | 395 |
| Fully verified across their complete move sets and game modes | 0 |
| Known partial character fidelity | 2 |
| Completely incompatible at startup or character selection | 0 |
| Gameplay fidelity still unclassified | 393 |
| Additional source character definitions commented out in the original catalog | 9 |

The 395 entries include the authored record named `(Not_Playable)`. All 404 definitions are retained in the data archive. The nine commented source records remain outside the picker and are listed in the roster CSV. Counts in the first row are smoke-test coverage and overlap the following fidelity categories.

- **Jae** has a missing `jae_2.bmp` in an alternate sprite declaration. The regular sprite sheets and standing-frame smoke test passed. The enhanced sprite behavior remains incomplete.
- **Marshall** refers to the absent `marshall_sb.bmp` for alternate status art and has extended header entries. The asset archive supplies the normal Marshall icon as the fallback. Alternate HUD and form behavior remains unverified.
- The original power ranking is baked into the character portraits, which the native picker uses directly. Ace's four-star portrait was byte-identical to its original gallery image. Portraits across the enabled roster were read on the Pi.

## Archive and engine

- The RAR integrity test passed. It contains 15,168 files. The native resource ZIP includes 14,694 portable data and media files and three local compatibility additions. Windows executables and DLLs from the mod were inspected as data. The native engine opens the existing pinned stock LF2 installer as a resource container.
- Static inspection enumerated 1,058 object records and 139 background entries. No duplicate object IDs were found. The full inventory, roster and reference diagnostics ship with the port.
- The parser accepts the mod's longer frame names and sprite paths, larger interaction and body lists, trailing DOS EOF bytes in backgrounds, and out-of-range integer fields by saturation. A missing Boss frame number and predecessor link were filled with frame 72 based on the adjacent authored frames. Backslashes, casing, redundant separators in object art and audio paths, and nonbreaking catalog whitespace were handled.
- The engine indexes the ZIP once and reads sprites as requested. It uses the existing 128 MiB SDL texture cache and a weak Lua cache for inactive object definitions. The full-roster selection trace held only the resources it needed per frame. Peak RSS figures below come from headless processes and exclude live GPU textures.
- The core mod DLL, DirectDraw proxy, AngelScript AI, richer menu layouts, enhanced frame and interaction semantics, custom HUD and timer behavior, and some stage branch modifiers remain outside verified native support. The port loads the authored portraits and keeps the OpenLF2 controller picker. The Stage data adapter imports 29 standard campaign, boss, and survival segments. It does not implement the hidden special campaign, enhanced stage damage rules, or every metadata-driven branch from the Windows build. The parser diagnostics record ignored tokens. An ignored token can represent a comment, an authored misspelling, or an unsupported property.

## Tests on the Pi

| Test | Result |
| --- | --- |
| Startup, controller launch and title navigation | Passed with synthetic input |
| Whole enabled roster | All 395 selected by a continuous input trace. All 395 also parsed and started in a six-frame Versus fixture with standing bitmap data present |
| Four-player selection | Four mapped controller slots joined and navigated simultaneously in a synthetic trace |
| Two-player Versus | 165 match frames, approximately 72 MiB sampled peak RSS and 2.0 seconds for the full synthetic trace |
| Two-player Stage co-op | 221 match frames with both players and the first wave, approximately 74 MiB sampled peak RSS and 2.0 seconds for the full synthetic trace |
| Special attack, summon and transformation | Firen's Defend → Right → Attack entered frame 235 and spawned fireball object 210. Low-health Louis's Defend → Jump → Attack entered frame 300, changed to LouisEX (50), and spawned objects 204, 217, and 218 |
| Exit and relaunch | The synthetic title-menu exit emitted the quit action. Independent native processes relaunched successfully |
| Existing Little Fighter 2 | The installed original binary and scripts passed an independent headless entry and picker trace |
| Live HDMI, Xbox/PlayStation hardware and Hotkey + Start | Unverified. The bundled SDL backend does not offer the dummy video driver used for the attempted offscreen test |

The installed original port was running during deployment. Its process and the running EmulationStation session were left undisturbed. The new system definition is on disk and will be loaded when EmulationStation next starts.
