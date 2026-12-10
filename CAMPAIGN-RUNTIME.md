# Campaign runtime design (authoring contract, not yet playable)

The first authored campaign is `campaigns/the-shattered-seal.json`. Its classic fighter IDs are taken from base/game/constants.lua and must still be resolved against the installed Ultimate catalog. Map selectors are intentionally unresolved until MAP-CATALOG.json exists. No fictional map IDs or power ranks are asserted.

## Runtime requirements

- Replace the Demo title menu entry with Campaigns for local play only. Preserve original Stage mode and network/replay behavior.
- Use a campaign state machine with explicit states: menu, select players, chapter intro, battle wave, chapter outro, defeat choice, completion. Each transition is authored; gameplay does not run during dialogue.
- Resolve each character by exact catalog ID and confirm its name, and each map by asset hash plus row and ID. Reject unresolved/ambiguous maps and missing resources with an explanation before starting. Authoring hints are not executable map references.
- Reuse the real match and stage engines. Custom stage data must be scoped to the campaign run; never mutate the cached stock stage table. Validate wave sizes, HP and spawn bounds; solo/co-op counts are explicit.
- Dialog renderer: original fighter portrait and name, bottom panel, typewriter reveal, short slide/fade animation, speaker emphasis. Confirm reveals the rest of the current line first, then advances; held buttons must not skip lines. Skip requires confirmation. Dialogue lines and event placement are data-driven, not hardcoded in combat scripts. Handle long text and absent portraits safely. Use English first to match bitmap font limitations.
- A defeat is all human players down (one in solo). Offer Retry chapter / Restart campaign / Return to campaigns. Retry reconstructs the checkpoint with the initial chapter roster and full chapter starting state; it does not replay earlier chapters. Restart campaign requires confirmation and resets chapter to 1. Preserve completed chapters and chosen fighters in isolated DEV settings using a versioned campaign save section. Save only after validated transitions. Do not write on every frame.
- Campaign pause restart returns to the chapter checkpoint, never accidentally to a normal Stage or VS menu. Disable unsupported replay/recording or provide a tested format before enabling.
- No network calls or AI runtime on the Pi. AI authors the data outside the game. Treat campaign JSON as data, not executable code.

## QA gates
Validate all actor and map references against the pinned catalogs, verify every wave in solo and co-op, test each dialogue transition and animation, defeat/retry/restart, save/resume, and controller input latching. Keep this feature separate from the production port. Current draft is not wired into the game; do not expose it as a playable menu entry yet.

## First runtime milestone

The pure Lua campaign session module is now implemented: catalog validation, 1–2 player roster, explicit intro/battle/outro/defeat/complete states, per-wave solo/co-op counts, chapter checkpoint serialization, confirmed campaign restart and retry without losing prior chapters. The separate dialogue component implements UTF-8 character reveal and input latching with a slide/fade portrait panel, but English-only bitmap drawing for now. The compiler turns validated JSON into inert Lua table data and pins the catalog archive hash. It refuses unresolved maps; the first campaign remains intentionally unresolved until the real catalogs are exported.

These modules are registered but not called from the normal UI yet. They do not change ordinary Stage/Versus or production. Remaining integration: call the state machine from flow, use the stage engine for authored waves, resolve actor portraits, connect settings persistence, and expose Campaigns after QA. The dialogue animation is an initial component, not an integrated scene. Fixture: `luajit tests/campaign_fixture.lua`. Hardware/fixture execution has not been verified by this commit.

## Local integration milestone (DEV only)

Campaigns replaces Demo for local play; network sessions retain Demo. The menu includes a two-chapter engine test built from installed catalog entries. It is not The Shattered Seal. The test exercises character selection, 1–2 local players, portrait/typewriter dialogue, finite enemy waves in a real Stage match, defeat/retry/restart, chapter completion and checkpoint persistence in isolated config.json. Custom stage data is per match; the ordinary Stage table is untouched. Each chapter starts with a fresh party. English only; no mid-wave story triggers or automatic JSON directory scanning yet. The Shattered Seal is blocked until real map IDs are resolved. No hardware test performed.

Compile the resolved story with `python3 compile-campaigns.py campaigns/the-shattered-seal.json --maps MAP-CATALOG.json --fighters FIGHTER-CATALOG.json --output /tmp/campaign_data.lua` and copy the generated module into the DEV script tree only after validation. The compiler deliberately refuses unresolved maps. Runtime checks actual row/ID/path and fighter names.

## The Shattered Seal: catalog-resolved DEV candidate

Resolved against MAP-CATALOG.json and FIGHTER-CATALOG.json from commit 456346f75e4bdf8b0899eae14d116f8ad4bb5fb1 (archive SHA-256 7058bc0e64e30df73025e63ebfdaadaafaf14b7ded632251d6fadb1a8e12d588). All five maps use verified metadata rows/IDs/paths, not guessed IDs. Bat is ID 68 in this mod; ID 38 is Devetal. The generated campaign_data.lua contains the complete five-chapter campaign. Map choices are based on metadata names, not visual inspection. All actor names/IDs, wave counts and chapter links were checked; actual full playthrough, balance, rendering and controller input remain untested. Earlier agent smoke test covered the engine test only, before this campaign was compiled. Deployment was blocked by a read-only mount. Do not deploy to production.
