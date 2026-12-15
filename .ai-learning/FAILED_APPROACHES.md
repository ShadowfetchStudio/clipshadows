# Failed approaches

- Building a camera-style fixture (picture plus longer sound) with `AVMutableComposition` and `AVAssetExportSession` passthrough to `.mov` failed with OSStatus -12780 for both LPCM and AAC sound. Writing the file with `AVAssetWriter` worked (`tests/MediaFixtures.swift`, `Fixture.camera`).
- Earlier failed passes (003, 014, 019, 021) are reproduction passes. Each is followed by its fix in `docs/Passes.md`.
