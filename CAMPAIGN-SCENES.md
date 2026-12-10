# Campaign Scenes — experimental candidate

Based on installed DEV b5cd0c5. Independent of Pause Menu V2.

A wave may include a data-only scene with up to 8 actors and 80 commands. Supported commands: move (x world pixels, z 0–1000 normalized depth, bounded frames), face, camera (world x, bounded frames), say (original portrait and typewriter), wait. Actors are resolved from the validated installed fighter roster, including player_1/player_2. The stage simulation does not tick during a scene; the renderer uses separate original-sprite actors and an independent background view. A scene plays once per match before its wave; restarting the chapter replays scenes. No executable script is accepted from campaign data. The actual fighters retain HP, MP, positions and combat state; cinematic actors do not join or damage the battle. This is not full scripted combat or persistent NPC control.

The Shattered Seal adds six authored scenes: the village opening and one confrontation before the second wave of each chapter. Normal Stage, Versus and recordings are unaffected. Map positions and frame choices have not been visually verified. Scenes use English, classic viewport, limited camera panning and original standing/walking sprites. They have no explicit skip UI yet; the existing leave action abandons the campaign fight.

QA gates: all Lua syntax; tests/campaign_fixture.lua and tests/campaign_scene_fixture.lua; confirm each scene runs once before its wave, no combat ticks or health/mana changes during it, actual actor sprites and portraits render, movement/facing/pan, hold-to-confirm protection, wave starts after release, retry repeats scenes, and standard Stage/Versus regression. Validate on separate experimental port only. Not merged/deployed.

Co-op-only actors can be authored for player_2; their commands are skipped in solo play. The story scenes now show the selected second player when present and add a co-op-only line before the final confrontation. The offline compiler validates cinematic structure as well as the runtime validator. All new fixtures are authored but execution is pending.
