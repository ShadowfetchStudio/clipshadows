# Performance baseline

## Cycle 2 (1.0.0 at 5fa43c6 → 1.1.0), 2026-12-15

Measured on the same arm64 Mac (macOS 27.2, Swift 6.4) with `scratchpad/clip2/perf/measure.swift`: each Release binary runs inside a copy of the app with the test bundle ID `com.shadowfetch.clipshadows.perftest` and an empty temporary `CLIPSHADOWS_ROOT`. First window = process spawn to the first on-screen layer-0 window of that pid wider than 400 pt (`CGWindowListCopyWindowInfo` polled every 2 ms). Idle CPU = CPU time from 5 to 15 s after the window appeared. Memory = `ri_phys_footprint` at 15 s. Other agents were building on this Mac, so runs alternate old and new builds.

| Metric (median) | 1.0.0 | 1.1.0 | Notes |
| --- | --- | --- | --- |
| First window, 9 alternating runs | 369 ms (332–386) | 437 ms (415–483) | +68 ms. See below. |
| Idle CPU after launch | 0.03 % | 0.03 % | No timers or polling while idle. |
| Memory footprint after launch | 55.9 MB | 58.5 MB | +2.6 MB for the split view and inspector columns. |
| Release build warnings | 0 | 0 | `-warnings-as-errors` in `pass.py check --release`. |

An earlier 3-run baseline under heavier load gave 783 ms (536–1181) for 1.0.0, so single short series are not comparable; use alternating runs.

**Launch regression, investigated.** Variant builds measured under the same conditions:
- without `.searchable`: no measurable change;
- inspector content replaced by `Color.clear`: no measurable change;
- inspector presented one frame after launch: 440 ms median over 7 runs, the same as 1.1.0;
- without `.inspector` and `.searchable` (under load): about 90 ms faster than 1.1.0.
The cost is the `NavigationSplitView` plus `.inspector` structure, which the cycle-2 brief requires. Deferring the inspector did not help and would reflow the window as it opens, so it was not adopted. First window stays under half a second.

Test suite times (`pass.py`): full debug suite 96–97 tests in 3–7 s warm; release with warnings as errors in the final check below. Timing varies by several times with parallel builds on this Mac.

## Earlier

Measured 2026-12-15 with `python3 scripts/pass.py check --release` (macOS 27.2, Swift 6.4). Times include the build when it was cold.

| Check | Before (HEAD 10498ee) | After (b0b6464) |
| --- | --- | --- |
| planner | 11 passed, 0.1 s | 11 passed, 0.1 s |
| full debug suite | 72 passed, 35.8 s (cold build) | 74 passed, 2.7 s (warm) |
| release, warnings as errors | 72 passed, 57.5 s | 74 passed, 27.0 s |

Pass 018 recorded timeline setup medians falling from 160.25 ms to 38.65 ms for a six-minute timeline with 1,000 unused library entries. Long-form 4K playback has not been profiled.

## Cycle 3 (1.1 → 1.2), 2026-12-15

Median peak autosave scheduling gap 49.6 → 3.6 ms. Within 1.2, seek and layout at 1,000 edits went from 102.2 to 22.7 ms. The hosted editor setup probe excludes process start. Keep it separate from cycle 2 launch times. See [measurements and endurance](../docs/StudioReview.md).

## 1.4.0 · Passes 044–048

See [the measurements](../docs/PrecisionReview.md). Median peak 20,000-cue probe gap 106.4 → 3.1 ms. Warm startup 484 → 493 ms. Do not use the overlapping export tests as an isolated codec throughput estimate.
