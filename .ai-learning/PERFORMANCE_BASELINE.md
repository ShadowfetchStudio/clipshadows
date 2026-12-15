# Performance baseline

Measured 2026-12-15 with `python3 scripts/pass.py check --release` on an arm64 Mac (macOS 27.2, Swift 6.4). Times include the build when it was cold.

| Check | Before (HEAD 10498ee) | After (b0b6464) |
| --- | --- | --- |
| planner | 11 passed, 0.1 s | 11 passed, 0.1 s |
| full debug suite | 72 passed, 35.8 s (cold build) | 74 passed, 2.7 s (warm) |
| release, warnings as errors | 72 passed, 57.5 s | 74 passed, 27.0 s |

Earlier measurements: pass 018 recorded timeline setup medians falling from 160.25 ms to 38.65 ms for a six-minute timeline with 1,000 unused library entries. Long-form 4K playback has not been profiled.
