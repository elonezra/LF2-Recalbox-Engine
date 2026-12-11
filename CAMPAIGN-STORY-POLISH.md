# Campaign story polish and live combo strip

All 14 authored campaigns, 83 chapters reviewed. Each chapter opens with an individually written English narrator line. 257 existing dialogue lines or cinematic speech steps revised. Campaign/chapter IDs, maps, enemy waves, ally rosters, scene placement and step order are unchanged. Existing callbacks are retained where possible. Narrator is text-only, with no portrait or fighter ID; gold accent distinguishes it. Runtime and compiler accept the role in chapter dialogue only.

Live combat combo strip background alpha 112/255 (previously 225/255), softened dividers and progress line. 300 active ticks (10 seconds at normal 30 Hz), unchanged full pause overlay.

The two content commits checked that each original source matched its compiled Lua representation exactly before substituting the revised data. Native Lua/SDL tests and physical controller checks have not been run here. Run all existing fixtures and the new narrator coverage fixture on DEV; verify all campaign menu entries, existing checkpoints, narrator typewriter, P1-P4, live strip rotation, and map visibility. Do not deploy to Production without approval.

Follow-up character-voice pass: 112 additional NPC lines across all 56 anthology chapters rewritten as natural first-person dialogue, with stronger clues, stakes and comic beats rather than repeated narration. Preserved all 83 chapter-open narrators and existing campaign order. Rebuilt the checked-in Lua bundle from all 14 JSON sources and verified all chapter dialogue fits the 240-byte runtime limit. Updated the live combo strip fixture to test 299/300 active ticks and alpha 112. Fixtures and hardware playthrough still pending.
