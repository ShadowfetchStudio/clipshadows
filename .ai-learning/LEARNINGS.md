# Learnings

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). If the earlier file cannot be put back after an exchange, ClipShadows keeps both files: the new export keeps the name and the other file is kept beside it as “name (previous)”. The Export sheet opens with the choices of the last export.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). When a volume cannot swap files atomically, ClipShadows asks for a new export name and leaves the existing export intact.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). On APFS, ClipShadows publishes an export in one atomic step and confirms that the file it replaced was the earlier export. If another file took that name during saving, it goes back and the export stops.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). ClipShadows verifies the destination folder before publishing a movie or subtitles. If the path now points to another folder, the export stops and tells you how to retry.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Both SRT and WebVTT exports compare the bytes on disk with the serialized captions before replacing a file.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 12 validates the video track length, decodes a frame at the end and rechecks file identity before replacement.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Cancellation tests now cover five points from startup through finalization. The exporter rejects incomplete staging files before replacement.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). Repeated project tests checked reopen, relink, export refusal and decoded tail frames across 13,333 clips.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

- `AVAssetTrack.timeRange` of a picture track can be shorter than the asset duration that becomes `MediaAsset.duration`. Never scale the intersection to the full clip length. Place it at its offset and hold the nearest frame (pass 024).
- `AVAssetReaderAudioMixOutput` emits nothing for a reader window that lies wholly outside a track's media, so the writer produces no audio track. Choose audio tracks by their segments in the window (pass 025).
- A missing source frame in `VideoCompositor` throws and fails the whole render. Every movie layer must have media across its full instruction range.
- `AVAssetExportSession` passthrough of a generated composition failed with -12780 in tests. Use `Fixture.camera` (`AVAssetWriter`) to build multi-track fixtures.
- `pass.py record` attributes every uncommitted change to the pass. Commit each pass before starting the next, or move later edits aside.
- `pass.py` runs `swift test` in the repository `.build`. For ad hoc runs use `--scratch-path` outside the repo so the two builds do not contend.
- A camera file whose picture starts after its sound has an empty edit at the head of the picture track; `timeRange` still starts at zero. Use the span of non-empty `segments` (pass 029).
- `AVAssetWriter` keeps source times behind an edit list. A range export starting at 0.083 s has samples stamped from 0.083 s in the file; compare frame spacing relative to the first sample, or decode through `AVAssetImageGenerator` at presentation times.
- `VideoCompositor` blends dissolves in linear light, so a 50 percent mix reads well above 128 in 8-bit gamma values. Test mixes with ranges, not midpoints.
- `AVAssetWriterInput` accepts generated LPCM silence (`CMAudioSampleBufferCreateReadyWithPacketDescriptions`) and encodes it to AAC or 24-bit PCM like reader output (pass 030).
- An `hdiutil` 4 MB HFS+ image is a reliable real disk-full test; AVFoundation reports it as AVError -11807 or an underlying ENOSPC. Keep such tests opt-in (`CLIPSHADOWS_DISK_TESTS=1`).
- `@MainActor` types make their static helpers main-actor isolated too; mark pure helpers `nonisolated` so tests can call them synchronously.
- `RunLoop.run(until:)` is unavailable in async tests; wrap it in a synchronous `@MainActor` helper to let SwiftUI lay out an `NSHostingView`.

## Reusable across ShadowCode apps

- **Crash-safe staging ledger** (`StagingLedger.swift`): register every hidden temp item with pid and process start time (`sysctl KERN_PROC_PID`), unregister on commit, sweep at launch in a detached task. Delete only strictly generated names; never scan folders the user chose. Copy imports under a hidden name and rename when complete.
- **Plain export failures** (`ExportFailure`): walk the `NSUnderlyingErrorKey` chain for out-of-space (Cocoa 640, POSIX ENOSPC/EDQUOT, AVError.diskFull), check whether the destination folder still exists, and map permission errors. Preflight free space with `volumeAvailableCapacityForImportantUsage`.
- **Opt-in offscreen renders**: host the root view in an `NSWindow` at alpha 0 with `.aqua`/`.darkAqua`, spin the run loop, `cacheDisplay` the window's frame view to PNG. Gate on an environment variable naming the output folder. Note that selected segments of glass controls render blank offscreen.
- **Source-level accessibility and symbol checks**: scan `Sources` for icon-only `Button` labels without `.accessibilityLabel`/`.help`, and assert every `systemImage:`/`systemName:` literal resolves with `NSImage(systemSymbolName:)`. Caught a missing symbol here.
- **Launch measurement without instrumentation**: spawn the binary inside a test-bundle-ID copy of the app with an isolated data root, poll `CGWindowListCopyWindowInfo` for the pid's first layer-0 window, read CPU and footprint with `proc_pid_rusage`. Alternate old and new builds run by run; parallel builds on the same Mac add hundreds of milliseconds of noise.
- **Install script pattern** (`scripts/install.sh`): resolve the install folder with `pwd -P`, refuse when a process runs from the bundle (compare resolved folders), stage under a hidden name in the same folder, verify the signature, stage the old copy, move the new one in, then retire the old copy after verification; an EXIT trap restores the old copy on failure. Choose the Apple Development identity by the certificate's OU, not the name.
- **Bare-key menu shortcuts are safe** next to text fields in AppKit: the field editor receives the key first.
- Passes 035–042. Start with `python3 scripts/pass.py plan --file <changed-path>`. An unrelated last failure used to occupy all three suggestions. Explicit paths now take priority. Include a regression that covers the original loss and the recovery, especially when a drive disappears or a save partially succeeds.

## 1.4.0 · Passes 044–048

Check the previous save even when the primary has disappeared. When measuring interactive work, report scheduling gaps separately from elapsed time. The transcript probe improved the former with a slight cost to the latter.

## Unreleased · Passes 058–062

- `ReleaseTests` reads the first versioned changelog heading. Describe unreleased work under `## Unreleased`, which the test skips.
- Long chained `Set(...).sorted { ternary }` expressions in `Moments.swift` hit the type checker's time limit under Swift 6.4. Give closures explicit types.
- A word-split matcher that called `allSatisfy(hit.searchKey.contains)` was about 40 percent slower in debug. Testing the longest word first in a plain loop returned to the previous 70–80 ms for 100 queries over 2000 rows.
- `FilterField` already selects its text when focus is requested, so a sheet that starts with a query gets Spotlight-style replacement for free.

## Crucible · 2026-12-16 · passes 063–068

- Piped Swift Testing output is block-buffered at 16 KB, so a hung CI log stops long before the hang. Run `swift test` under a pseudo-terminal (`script -q -F`) and stop the whole process tree; a killed `swift test` otherwise orphans `swiftpm-testing-helper` in its own process group. `.timeLimit` reports a hang but cannot stop code blocked outside Swift concurrency.
- `AVAssetWriter` stalls when one input runs far ahead of the other. Feed picture and sound by readiness, never all picture first (pass 063).
- `AVAssetReaderOutput.copyNextSampleBuffer` has no timeout. When the pipeline stops delivering, a watchdog inside the same loop never runs and task cancellation is never checked. Call `cancelReading()` from outside the loop: the blocked call returns and the custom compositor's `cancelAllPendingVideoCompositionRequests` runs (pass 064). Since pass 069 the caller is a dispatch timer, because a watchdog task can starve with the reader.
- CMTime values are 64-bit. Timeline positions past 9.94 hours at timescale 60,000 exported correctly; an Int32 overflow was a wrong first guess.
- `Data.write(options: .withoutOverwriting)` on a full volume throws Cocoa error 640 and leaves a 0-byte file at the destination. Write a hidden sibling and publish it with `renamex_np(RENAME_EXCL)` (pass 065).
- `hdiutil attach` may be refused where `diskutil image attach --mountOptions nobrowse --mountPoint` works.
- A sanitizer build needs `--sanitize=<kind>` on `swift test --skip-build` too, or the runtime reports “Interceptors are not working”.
- SwiftUI builds `.contextMenu` content with each body evaluation. A per-clip query that scanned the timeline made opening large timelines quadratic (pass 066).
- Writing hours of fixture video frame by frame takes minutes. Use a sparse source (one frame every ten minutes) for deep-time probes.
- Random edits make a stress failure hard to reproduce. Save the project before the risky step (`CS_STRESS_KEEP`) and replay it (`StressTests/replayExport`).

## Crucible · 2026-12-16 · pass 069

- On macOS 27, AVFoundation's reader pipeline needs a free Swift cooperative thread to make progress. The pool has one thread per processor (three on the hosted runner). A synchronous `copyNextSampleBuffer` on a cooperative thread holds one, so as many parallel reads as threads stop every reader, every `Task`-based watchdog and Swift Testing's `.timeLimit`. Locally, a reader on a plain `Thread` made no progress for 13 s while all 12 cooperative threads were blocked, and finished as soon as they were released. Twelve concurrent audio scans hung; eleven finished in 0.07 s.
- Never block a cooperative thread on AVFoundation. `SampleReads` performs each read on a serial dispatch queue and resumes a continuation. `ReaderWatch` cancels a stalled reader from a `DispatchSourceTimer`, which runs even when the pool is full.
- `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1` did not reproduce the hang. Parking cooperative threads in a semaphore wait did: `CooperativePool` in `tests/PoolTests.swift`, or `CS_POOL_THREADS=3` for a whole run, which reproduced the hosted stack exactly.
- Judge a starvation test by whether the work finished while the parked threads were still parked, not by elapsed time. Passing work took up to 35 s with one free thread under the full parallel suite. Parking threads also slows the other suites running beside it.
- An async helper that takes a non-Sendable AVFoundation output from a `@MainActor` test needs `nonisolated(nonsending)`, or the call is a “sending” error.
- The original D-02 stack sample shows one cooperative thread blocked and the rest of the pool free. Pool exhaustion does not explain that stall.
