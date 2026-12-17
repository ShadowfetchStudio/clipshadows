# Test history

**[Round 13 · 1.7.1 build 18](CRUCIBLE_2026-12-17_R13.md)** · Two assertions failed on 82c2c56. Reopening lost movie and subtitle shortcuts and cancelling another attempt left them empty. Both passed after the change. Pass 084 ran 15 planner and 23 focused tests, then debug and optimized suites with 193 cases each, including opt-in cases. Five additional checks covered delivery and history. I inspected the editor at 1040 × 620 and Library settings at 520 × 330 in light and dark appearances.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · 24 export, workflow and release checks passed, including cancellation, interrupted replacement and preserving a newer file. The test suite does not establish Finder retrieval after relaunch.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). The new restore tests failed four assertions on unchanged code. After the fix, 15 planner checks, 32 focused tests and 191 debug and release tests each passed. 33 disk-image-enabled export and cleanup tests passed. Thread Sanitizer passed 30 export, data-protection and workflow tests with no reports.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). The first validation caught a second stale build number in the README. After correction, 15 planner checks, 29 focused tests and 187 debug and release tests each passed. The release suite treated warnings as errors.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). The planner passed 15 tests, the focused suites passed 28 and debug and release passed 186 each. Pass 79 failed because the release notes still named build 14. Resource and diff checks passed.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). The planner passed 15 tests, the focused suites passed 26 and debug and release passed 181 each. Resource and diff checks passed.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Pass 76 stopped with signal 11 during a combined test run. Standalone screenshot rendering passed in 22.197 seconds. Pass 77 passed 15 planner checks, 25 focused tests and 180 tests each in debug and release with the optional screenshots separated. Three subsequent combined runs with screenshots also passed 180 tests each.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). The planner passed 15 tests. Both full and release configurations passed 179 tests each. Resources, Git diff and staged changes passed the local checks.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Pass 74 passed 15 planner tests, 24 focused tests, 177 full tests and 177 release tests. The sets overlap. Resource, diff and index checks passed.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). Repeated project tests checked reopen, relink, export refusal and decoded tail frames across 13,333 clips.

The release regression exercises five additional invalid staging cases. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**ClipShadows 1.7.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

Run `swift scripts/promote.swift --test` to repeat publication checks. The 1,000-swap trial and rejection cases passed.

Full per-pass check results are in [docs/Passes.md](../docs/Passes.md) under **Checks**.

| Date | Pass | Debug | Release | Notes |
| --- | --- | --- | --- | --- |
| 2026-12-15 | baseline at 023 | 72 passed | 72 passed | 0 warnings |
| 2026-12-15 | 024 | 73 passed | 73 passed | New `CompositionTests.shortVideoTrackKeepsItsTimingBesideLongerSound` failed 3 frame checks before the fix |
| 2026-12-15 | 025 | 74 passed | 74 passed | New `RangeTests.rangeAfterTheLastSoundStillExports` failed with "missing its audio mix" before the fix. Debug build has 0 warnings |
| 2026-12-15 | cycle 2 baseline at 026 (5fa43c6) | 74 passed | 74 passed | 0 warnings; planner 11 passed |
| 2026-12-15 | 027 | 79 passed | — | New CleanupTests (5). Reproduction by code review: no sweep existed |
| 2026-12-15 | 028 | 82 passed | — | New RangeTests cross-rate export failed frame count and durations; retimed clip mark was 0.43 frames off grid |
| 2026-12-15 | 029 | 83 passed | — | New CompositionTests late-picture test failed with “No video frame for late” |
| 2026-12-15 | 030 | 84 passed | — | Silent-track tests for H.264 and ProRes; pass 025 and replace tests updated to expect a silent track |
| 2026-12-15 | 031 | 88 passed | — | New ReliabilityTests; removed-folder test caught raw -17913 before. Opt-in disk image test passed with CLIPSHADOWS_DISK_TESTS=1 |
| 2026-12-15 | 032 | 96 passed | — | New InterfaceTests; symbol test failed on `trim` before the fix. Screenshot test opt-in |
| 2026-12-15 | 033 | 97 passed (2 opt-in skipped) | 97 passed (check --release) | 0 warnings with -warnings-as-errors |
| 2026-12-15 | 035–042 | 131 discovered | 131 discovered | Both default runs passed with four opt-ins. See [separate checks and mount limitation](../docs/StudioReview.md). |

### 1.1 historical checks

The old mount test did not enforce a successful mount. Its full-disk result is inconclusive. See the 1.2 review for the corrected check.

Opt-in tests (skipped unless their variable is set): `ReliabilityTests.fullDiskIsExplainedAndLeavesNothing` (`CLIPSHADOWS_DISK_TESTS=1`, mounts a 4 MB disk image) and `InterfaceTests.renderReviewScreenshots` (`CLIPSHADOWS_SCREENSHOT_DIR`). Both were reported as passing in 1.1.

Not run: live Speech transcription and permission denial (requires a person to answer the prompt), on-screen UI checks by a person (offscreen light and dark renders were reviewed instead), trackpad pinch, VoiceOver and Full Keyboard Access, and long-form 4K playback.

## 1.4.0 · Passes 044–048

Pass 048 passed 12 planner checks and the default debug and release runs with 146 tests discovered in 31 suites. [UI, load and package checks](../docs/PrecisionReview.md) used generated media.

## Unreleased · Passes 058–062

New: RangeTests.markClipFollowsThePlayheadAcrossRetimedShots, MomentTests.wordsMatchInAnyOrder, InterfaceTests.momentSearchRemembersTheSelectedLastQuery. Each failed before its change (5, 7 and 5 expectations). Pass 058 failed ReleaseTests on the new Unreleased heading and pass 059 corrected the test. See [the pass log](../docs/Passes.md) for counts.

## Crucible · Passes 063–068 · 2026-12-16

Baseline at `2e3e5a3`: 156 tests in 32 suites passed (debug), 0 warnings. Each fix's new test failed or hung before its change: `ExportTests.stalledReaderEndsByWatchdogOrCancel` hung until the harness stopped it after 70 silent seconds, `RecoveryTests.launchRemovesSaveLeftoversFromACrash` removed nothing, and the opt-in `ReliabilityTests.fullDiskCopyLeavesNoPartialProject` found an unreadable project on a real 4 MB volume. Pass records 064–067: full suite 163, 166, 167 and 167 tests passed. Pass 068 with `--release`: full 168 passed in debug and 168 in the optimized build with warnings as errors. Thread Sanitizer and Address Sanitizer each passed 167 tests in 33 suites with no reports. Opt-in ReliabilityTests with `CLIPSHADOWS_DISK_TESTS=1`: 5 passed. Stress, deep-export, fuzz, crash and endurance probes are summarized in [the Crucible report](CRUCIBLE_2026-12-16.md).

## Crucible · Pass 069 · 2026-12-16

Hosted run 49882418172 stopped in Debug tests after 300 silent seconds, with every cooperative thread blocked in `copyNextSampleBuffer`. The new `PoolTests` (4 tests) each failed on the `016891d` sources after 120–124 s, when the parked cooperative threads gave up, and pass in 0.01–2.3 s after the fix. The full debug suite with `CS_POOL_THREADS=3` hung before the fix with the hosted stack. After it, 172 tests in 34 suites passed with the default pool (twice), `CS_POOL_THREADS=3` and `CS_POOL_THREADS=1`. Pass record with `--release`: planner 15, focused 37, full 172, optimized build with warnings as errors 172. Thread Sanitizer and Address Sanitizer: 172 passed, no reports. The fix has not run on GitHub.
