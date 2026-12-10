# Campaign victory beat

After each authored wave is won, including the final wave of a chapter, retain the last arena view for 105 normal-speed simulation UI ticks (~3.5 seconds at 30 Hz). Show WAVE CLEARED or CHAPTER CLEARED and a countdown line. Freeze combat and turn off fast-forward during the beat. A/B and directions do not skip it; F4 can abandon. Do not delay defeat, startup cinematics, or ordinary Stage/Versus. After the beat, existing scene/phase routing continues automatically. Final victory uses the existing campaign route/checkpoint behavior. No new viewport or assets.

QA: on native and physical controllers test a wave with and without a following cinematic, chapter completion, final campaign victory, co-op with one downed player, defeat and F4, held A, pause and fast-forward. Verify one hold per phase, no combat or stage advancement during hold, no duplicate viewport, and normal game modes unchanged. Runtime testing pending.
