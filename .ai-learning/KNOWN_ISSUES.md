# Known issues

**[Round 13 · 1.7.1 build 18](CRUCIBLE_2026-12-17_R13.md)** · Only the latest movie delivery is retained. Standalone subtitle and package shortcuts last for the session. External-drive behavior remains unverified.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). Physical disconnect while the encoder holds the movie is still unmeasured. A displaced file on a volume that disappeared stays under a hidden name until the user moves it.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). The unsupported volume was simulated. Physical disconnect during encoding and failure of the APFS rollback itself still need coverage.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). Volumes without an atomic swap still have a short window before publication. A physical disconnect while the encoder holds the file and the earlier screenshot process crash remain open.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). A physical drive disconnect, a rename between the last check and publication and the earlier screenshot process crash remain open.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). The initial signal 11 has no confirmed cause. Disconnected drives, relinking and the interval between verification and replacement still require testing.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). One end-frame check cannot detect every corrupt sample. A disconnected volume during replacement and ambiguous relinks need further trials.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). A nonempty but truncated movie could still pass the file check. Power loss during replacement and ambiguous relinks remain unverified.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). Interrupted finalization and ambiguous duplicate filenames remain untested here.

Updated by Crucible Round 2 on 2026-12-16 ([Round 2 report](CRUCIBLE_2026-12-16_R2.md), [Round 1 report](CRUCIBLE_2026-12-16.md)). See the [precision review](../docs/PrecisionReview.md) for tested boundaries.

1. **One writer per project.** Cooperating local saves lock before checking the current revision. Other tools can ignore that lock. There is no edit merging. Explicit Save, switch and quit can still wait for slow storage.
2. **A picture track with an empty edit in the middle** (not only at the head) still inserts that gap. Pass 029 handles empty edits at the head and tail via the track's segment span. No such file has been seen yet.
3. **Reverse shuttle falls back to frame stepping** when `AVPlayerItem.canPlayReverse` is false. It is smooth at 1× but approximate at 8× and has no sound. Not checked on real long-form footage.
4. **Space estimate is an average.** `ExportFailure.estimatedBytes` uses the target bitrate plus 10 percent. A very complex picture can exceed it; the disk-full path during encoding still reports correctly (pass 031).
5. **Disconnected destinations.** A changed parent identity can leave a hidden partial file. Prefer a leftover to deleting a different file. Physical disconnection and full-volume testing remain open.
6. **Distribution.** Development signature only. Gatekeeper may block downloads. Developer ID and notarization remain outstanding.
7. **Accessibility.** Hosted tests verify the search responder. Symbol names, clip announcements and lane contrast have automated checks. See the [1.6 accessibility audit](1.6-ProductExcellence.md) for live keyboard order and native accessibility results. Spoken feedback, system Full Keyboard Access and system preference overrides need separate validation.

8. **Continuous integration is unverified.** Run 49809824110 hit the 45-minute job limit with a log that could not show where. Pass 063 made a hang name itself, and run 49882418172 did: it stopped after 300 silent seconds in Debug tests, and its stack sample showed all three of the runner's Swift cooperative threads blocked in `copyNextSampleBuffer` (two audio scans and one export). AVFoundation needs a free cooperative thread to deliver a buffer, so nothing could move. Pass 069 moves every blocking read to a dispatch queue and the stall check to a dispatch timer. Locally the full suite now passes with the pool limited to three threads and to one, where it hung with the same stack before. The fix has not run on GitHub yet; push and read the first hosted log.
9. **Find in Timeline matches within one moment.** Every word must appear in the same marker name, clip name or caption. A clip name and a caption are separate results, so words split across them do not combine. Results stay in timeline order without ranking whole-phrase matches first.
10. **X on the Captions page** does nothing, as before. It does not mark the clip linked to the selected caption.
11. **A rare export reader stall has no known trigger.** Once, exporting one second at the end of an 11-hour, 26,666-clip timeline after random edits, AVFoundation's reader stopped delivering frames with every reader thread waiting. Before pass 064 that export waited forever and Cancel did nothing. Now it stops after two minutes with “The encoder stopped responding” and Cancel ends it at once. A rerun of the 20,000-clip stress test (its edits are random), a 5,000-clip run and nine deep-timeline probes (up to 11.1 hours, with music, captions, long sources and stills) did not stall again. Its stack sample shows one blocked cooperative thread with the rest of the pool free, so it is not the pool exhaustion fixed in pass 069. Since pass 069 the two-minute check runs on a dispatch timer, so it also fires when every cooperative thread is busy. Run the stress test with `CS_STRESS_KEEP` to save the project if it recurs, then shrink it with `StressTests/replayExport`.
12. **Resolved in Crucible Round 2 (2026-12-16):** Seeking a 5,000-clip timeline now uses O(1) `TimelineLaneState` revision checks and single-`Canvas` rendering (`DenseClipLane`) when more than 120 items are visible in a lane, reducing 5,000-clip seek median from `171.4 ms` to `22.5 ms` and initial open from `3.50 s` to `0.52 s` in the release layout probe. Waveform scans in `MediaPreviews` are now capped at 4 concurrent scans with cancellation-safe waiter deduplication.
13. **Disk image tests depend on the host.** `hdiutil attach` was refused on the Crucible host. The opt-in ReliabilityTests fall back to `diskutil image attach`.

Resolved in 1.1: orphaned staging after a crash, range-end alignment, late picture start, silent stereo, export errors, missing Trim symbol and permission recovery.

Resolved in 1.2: main-actor autosave, unsafe cleanup after folder replacement, reversed shuttle direction loss, frame-rate-dependent SRT drift, disappearing search and zoom reset. See passes 035–042.
