# Test history

Full per-pass check results are in [docs/Passes.md](../docs/Passes.md) under **Checks**.

| Date | Pass | Debug | Release | Notes |
| --- | --- | --- | --- | --- |
| 2026-12-15 | baseline at 023 | 72 passed | 72 passed | 0 warnings |
| 2026-12-15 | 024 | 73 passed | 73 passed | New `CompositionTests.shortVideoTrackKeepsItsTimingBesideLongerSound` failed 3 frame checks before the fix |
| 2026-12-15 | 025 | 74 passed | 74 passed | New `RangeTests.rangeAfterTheLastSoundStillExports` failed with "missing its audio mix" before the fix. Debug build has 0 warnings |

Not run: live Speech transcription (requires permission and a supported device), UI checks in light and dark windows (these passes did not change UI), and long-form 4K playback.
