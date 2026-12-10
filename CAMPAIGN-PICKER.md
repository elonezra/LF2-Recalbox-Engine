# Shared campaign fighter selection

Replaces the campaign-only single portrait arrow list with the existing alphabetical fighter browser from character_select.lua. Same data, 40 entries per page, picture preview, D-pad moves, A confirms, X next page, B cancels (keyboard labels follow existing mappings). Opens immediately; in co-op player 2 chooses with their own assigned controller; P1 can also back out of player 2. Back on player 1 returns to player-count screen. Random remains optional and resolves to a concrete ID before checkpoint storage. Standard fighter selection uses the same extracted open_browser function. No new art or combat changes.

Run tests/campaign_picker_fixture.lua, existing fixtures and headless/physical regression before deployment. No production change. Visual validation pending.
