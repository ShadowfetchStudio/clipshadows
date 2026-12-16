# Known issues

Updated by the Crucible cycle on 2026-12-16 ([report](CRUCIBLE_2026-12-16.md)). See the [precision review](../docs/PrecisionReview.md) for tested boundaries.

1. **One writer per project.** Cooperating local saves lock before checking the current revision. Other tools can ignore that lock. There is no edit merging. Explicit Save, switch and quit can still wait for slow storage.
2. **A picture track with an empty edit in the middle** (not only at the head) still inserts that gap. Pass 029 handles empty edits at the head and tail via the track's segment span. No such file has been seen yet.
3. **Reverse shuttle falls back to frame stepping** when `AVPlayerItem.canPlayReverse` is false. It is smooth at 1× but approximate at 8× and has no sound. Not checked on real long-form footage.
4. **Space estimate is an average.** `ExportFailure.estimatedBytes` uses the target bitrate plus 10 percent. A very complex picture can exceed it; the disk-full path during encoding still reports correctly (pass 031).
5. **Disconnected destinations.** A changed parent identity can leave a hidden partial file. Prefer a leftover to deleting a different file. Physical disconnection and full-volume testing remain open.
6. **Distribution.** Development signature only. Gatekeeper may block downloads. Developer ID and notarization remain outstanding.
7. **Accessibility.** Hosted tests verify the search responder. Symbol names, clip announcements and lane contrast have automated checks. See the [1.6 accessibility audit](1.6-ProductExcellence.md) for live keyboard order and native accessibility results. Spoken feedback, system Full Keyboard Access and system preference overrides need separate validation.

8. **Continuous integration is unverified.** Run 49809824110 hit the 45-minute job limit in Debug tests. Piped output stopped at a 16 KB buffer boundary, so the log cannot show where it hung. Tests now run through `scripts/ci-test.sh` (pass 063): every suite has a time limit, a silent or overlong run names its unfinished tests, prints a stack sample and stops, and the CI steps have 18- and 24-minute limits. A camera fixture that could wait forever was fixed. The workflow has not run on GitHub since; push the branch and read the first hosted log.
9. **Find in Timeline matches within one moment.** Every word must appear in the same marker name, clip name or caption. A clip name and a caption are separate results, so words split across them do not combine. Results stay in timeline order without ranking whole-phrase matches first.
10. **X on the Captions page** does nothing, as before. It does not mark the clip linked to the selected caption.
11. **A rare export reader stall has no known trigger.** Once, exporting one second at the end of an 11-hour, 26,666-clip timeline after random edits, AVFoundation's reader stopped delivering frames with every reader thread waiting. Before pass 064 that export waited forever and Cancel did nothing. Now it stops after two minutes with “The encoder stopped responding” and Cancel ends it at once. A rerun of the 20,000-clip stress test (its edits are random), a 5,000-clip run and nine deep-timeline probes (up to 11.1 hours, with music, captions, long sources and stills) did not stall again. Run the stress test with `CS_STRESS_KEEP` to save the project if it recurs, then shrink it with `StressTests/replayExport`.
12. **Seeking a 5,000-clip timeline costs about 250–300 ms** in the optimized layout probe, because every clip is its own SwiftUI view. Opening that timeline takes about 5–6 seconds after pass 066. Drawing dense lanes without a view per clip is the next step.
13. **Disk image tests depend on the host.** `hdiutil attach` was refused on the Crucible host. The opt-in ReliabilityTests fall back to `diskutil image attach`.

Resolved in 1.1: orphaned staging after a crash, range-end alignment, late picture start, silent stereo, export errors, missing Trim symbol and permission recovery.

Resolved in 1.2: main-actor autosave, unsafe cleanup after folder replacement, reversed shuttle direction loss, frame-rate-dependent SRT drift, disappearing search and zoom reset. See passes 035–042.
