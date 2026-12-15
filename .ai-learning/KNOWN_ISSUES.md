# Known issues

Updated for 1.6.0 on 2026-12-15. See the [precision review](../docs/PrecisionReview.md) for tested boundaries.

1. **One writer per project.** Cooperating local saves lock before checking the current revision. Other tools can ignore that lock. There is no edit merging. Explicit Save, switch and quit can still wait for slow storage.
2. **A picture track with an empty edit in the middle** (not only at the head) still inserts that gap. Pass 029 handles empty edits at the head and tail via the track's segment span. No such file has been seen yet.
3. **Reverse shuttle falls back to frame stepping** when `AVPlayerItem.canPlayReverse` is false. It is smooth at 1× but approximate at 8× and has no sound. Not checked on real long-form footage.
4. **Space estimate is an average.** `ExportFailure.estimatedBytes` uses the target bitrate plus 10 percent. A very complex picture can exceed it; the disk-full path during encoding still reports correctly (pass 031).
5. **Disconnected destinations.** A changed parent identity can leave a hidden partial file. Prefer a leftover to deleting a different file. Physical disconnection and full-volume testing remain open.
6. **Distribution.** Development signature only. Gatekeeper may block downloads. Developer ID and notarization remain outstanding.
7. **Accessibility.** Hosted tests verify the search responder. Symbol names, clip announcements and lane contrast have automated checks. See the [1.6 accessibility audit](1.6-ProductExcellence.md) for live keyboard order and native accessibility results. Spoken feedback, system Full Keyboard Access and system preference overrides need separate validation.

8. **Continuous integration is unverified.** `.github/workflows/ci.yml` targets GitHub's `xcode-27` Apple silicon image and selects Xcode 27.1 when present. It has not run on GitHub. Hosted runners are virtual machines: the window-hosting InterfaceTests, hardware HEVC and ProRes export and the optimized build time (about a minute locally) may fail or exceed the 45 minute limit there. If they do, gate those suites with an environment variable rather than deleting them.
9. **Find in Timeline matches within one moment.** Every word must appear in the same marker name, clip name or caption. A clip name and a caption are separate results, so words split across them do not combine. Results stay in timeline order without ranking whole-phrase matches first.
10. **X on the Captions page** does nothing, as before. It does not mark the clip linked to the selected caption.

Resolved in 1.1: orphaned staging after a crash, range-end alignment, late picture start, silent stereo, export errors, missing Trim symbol and permission recovery.

Resolved in 1.2: main-actor autosave, unsafe cleanup after folder replacement, reversed shuttle direction loss, frame-rate-dependent SRT drift, disappearing search and zoom reset. See passes 035–042.
