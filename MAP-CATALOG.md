# Map catalog for campaign authors

Run the read-only metadata exporter against the exact deployed mod assets ZIP, for example:

    python3 export-map-catalog.py /recalbox/share/roms/ports/lf2-all-in-ultimate/assets.zip --output MAP-CATALOG.json

It does not extract or modify any game files. The output is deliberately metadata only: original row (1-based, used by the match engine), authored ID, relative definition path, display name, width, depth bounds, layer count and inferred category hints. Existing output is not overwritten. The archive SHA-256 pins the source. The script reads the same background catalog section and DAT encoding as the current engine. It does not reproduce every parser behavior or load resources from the stock installer fallback. Such gaps are reported rather than invented.

The repository does not contain the actual mod asset ZIP. No real map catalog or visual classification is claimed yet. Once generated, review the small JSON before adding it to GitHub; no game graphics, private paths, user settings or credentials should be published. For visual validation use the existing engine background preview screen or capture local screenshots. Names and relative paths are only clues; classify ambiguous maps as unknown until visually reviewed. Campaign references should use catalog row and ID together and validate against the pinned asset hash.

The pause move list now shows the destination frame's entry MP cost (same C-style remainder as control.enter_frame). Red means current MP is below that amount; it does not guarantee an affordable move can be performed. Unknown/basic costs display MP --. A selected move with nonzero HP cost also shows that cost in the footer. Later-frame costs, conditional prerequisites and Windows-only behavior remain outside this indicator.
