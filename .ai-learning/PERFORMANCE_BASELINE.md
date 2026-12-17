# Performance baseline

[Round 13 · 24 repeated trials](PRODUCT_EXCELLENCE_R13.md) · After recording and streaming finished, I ran the same optimized workflow 12 times per revision, alternating which revision went first. All 24 trials passed. Median new-edit render time changed from 550.6 to 466.9 ms, with build 18 faster in 7 pairs. Returning render time changed from 284.4 to 310.2 ms, with build 18 faster in 5 pairs. The direction changed from the first sample. Neither a repeatable regression nor a speedup is established.

New-edit range selection and export setup took 2.45 → 2.40 ms at the median, but peaked at 351.2 → 873.3 ms. Both maxima occurred in pair 11. The benchmark calls HardwareExporter directly after setup. It excludes saving the Finder shortcut and opening Finder. Run a separate trace for selection, export settings and persistence before assigning a cause. The Mac was still uploading another build.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). Across three runs each, app-side work for each core job took under 1 ms except import (7.9 to 34.0 ms) and first Find (up to 20.0 ms). A 2-second ProRes range rendered in 224 to 902 ms under shared load. A returning export now takes 7 steps instead of 9.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). Pass 82 took 11.2 seconds for the focused command, 34.5 seconds for debug and 106.1 seconds for release including compilation.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). Pass 80 ran 28 focused export and release tests in 93.4 seconds including compilation. 500 confirmed subtitle replacements took a median 415 to 435 µs before and 457 to 570 µs after across three runs each. That is a small cost, not an improvement.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). Pass 78 ran 26 focused export, cleanup and range tests in 28.4 seconds including compilation. The full debug command took 10.1 seconds. These timings include test setup.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Pass 77 ran 25 focused tests in 8.1 seconds including build overhead. The release run took 56.0 seconds including compilation. There is no separate caption latency comparison.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Pass 75 ran 24 focused cases in 17.2 seconds including build overhead. Real H.264, HEVC and ProRes output, cancellation and the final movie check ran in the export suite. No independent export latency improvement is claimed.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Cancellation at progress thresholds 0, 10, 50, 99 and 99.5 percent preserved the original destination. The release suite including the build took 76.2 seconds. These thresholds do not establish the exact frame at cancellation.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). See the minute samples, app process scans and action timings under Acceleration and Refinement.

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

## Crucible · passes 063–068 · 2026-12-16

Shared Mac with other agents; load beside each number. See [the Crucible report](CRUCIBLE_2026-12-16.md).

- Launch, six alternating signed optimized launches each under perf.lock (load 4.2–6.5): first window median 486 → 489 ms, idle CPU 0.019 → 0.020 %, footprint 44.9 → 47.0 MiB with overlapping ranges. No measurable change.
- Five workflows (`ExcerptTests.fiveJobs`, five alternating optimized runs, load 6.9–8.6): all within noise; exporting the range 788 → 808 ms new, 662 → 649 ms returning.
- 5,000-clip timeline open in the optimized layout probe (load 21.9–23.8): 15.2–19.2 s → 5.2–6.3 s (pass 066). Seek with layout 311–328 → 246–299 ms median; still the slowest interaction at that scale.
- 26,666 clips (11.1 h, debug): save 0.46–0.68 s for 16.9 MB, reopen 0.37 s, edit median 26–30 ms, X 9.5–11.2 ms, Find index 0.07–0.10 s, whole composition 4.6–4.8 s, peak footprint 771 MiB with relinking.
- Endurance at nice 10: 1 h of 583 cycles, footprint median 29.8 MiB, slope −3.4 MiB/h, 0.56 % of a core (load median 15.5). Final code, 30 min through `scripts/soak.sh`: 293 cycles, footprint median 29 MiB, 0.38 % of a core (load median 4.7).
