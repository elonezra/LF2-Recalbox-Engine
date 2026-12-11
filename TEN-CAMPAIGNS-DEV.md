# Ten campaign anthology (DEV candidate)

Ten new schema-1 campaigns, 56 chapters, 168 finite combat waves and 56 pre-boss cinematics. Each chapter has bespoke story beats, a named ally or party, solo/co-op counts and a boss. English dialogue matches the bitmap font. All references checked against the checked-in catalogs, with basic structural checks in the authoring tool. No native, compiler or full playthrough QA executed in this session; health and AI difficulty are provisional. Existing four campaign definitions are preserved in the checked-in bundle. Release builds regenerate from JSON automatically.

- Dead City: 5 chapters, 15 waves
- Room 666: 5 chapters, 15 waves
- The Last Crown: 5 chapters, 15 waves
- Final Exam: 6 chapters, 18 waves
- Earth Offline: 5 chapters, 15 waves
- Vacation Impossible: 6 chapters, 18 waves
- Don't Follow the Voices: 6 chapters, 18 waves
- Brothers of Ash and Ice: 6 chapters, 18 waves
- The Useless Avengers: 5 chapters, 15 waves
- The Forgotten Shinobi: 7 chapters, 21 waves

No new runtime operations: existing props, ally AI, HP tuning, dialogue, cinematic movements, checkpoints and wave progression are reused. Horror darkness/audio, true mirror selection, escort objectives, item collection and branching endings are deferred rather than faked. Run compile-campaigns.py against both catalogs and all campaigns; then run Lua fixtures, menu navigation, solo and co-op playthroughs and physical Pi QA before release.
