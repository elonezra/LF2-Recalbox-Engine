# Pause Menu V2 — isolated experimental branch

Base: b5cd0c5b7fbcfd9ec7c7f1c83b385ffd2bbea9c8 (installed DEV).

Local Versus, Stage, Battle and Campaign matches now show Resume / Moves / Restart / Back to Menu underneath existing move panels. The first human controls menu Left/Right and mapped Attack; every player's Up/Down still browses their own moves. Jump/Defend resume or cancel. Restart and leave require a separate confirmation press. Menu/Start retains native F1 pause behavior. Network, replay, demo, championships and late result screens retain original behavior.

Restart recreates the fight with its resolved background and initial roster/options, or the current stock Stage segment, or the current campaign chapter's first wave. Campaign restart does not replay the intro and does not change the saved checkpoint. Back to Menu leaves a campaign checkpoint intact. Normal matches return to title. An unsaved recording is discarded when leaving/restarting; a restart can start a fresh recording in ordinary modes. Physical input, complete runtime integration, and recording behavior must be tested before merging.

The character browser now displays physical button labels from the saved mapping.

QA: syntax and existing fixtures; tests/pause_menu_fixture.lua; local 1/2/4-player menu and independent move scrolling; hold/release confirm; cancel restart; restart VS with same map and characters; restart Stage segment and campaign chapter; preserve campaign save when leaving; reload checkpoint; verify recording, Menu/F1 resume, original network/replay/demo behavior and ordinary Stage/Versus. Use a separate test port/config or temporary headless state. Do not replace current DEV or production without permission.

## DEV simplification after live QA 81446b3

All 12 user QA checks passed on 81446b3. Removed the redundant Moves command: the move lists are already visible and independently scrollable for every player. The local pause menu now has exactly Resume / Restart / Back to Menu. A selects, B cancels or resumes, Left/Right selects the menu command, Up/Down browses moves. Destructive confirmation remains. The fixture now checks the three-command layout and wraparound. This follow-up requires fresh regression testing.
