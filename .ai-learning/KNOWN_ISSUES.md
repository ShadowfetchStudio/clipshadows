# Known issues

Verified against code on 2026-12-15 at the end of the 1.1.0 cycle (passes 027 to 033). Ranked by user impact.

1. **Autosave writes JSON on the main thread.** `EditorStore.flush()` encodes and writes the project synchronously (debounced 350 ms, and on quit). Projects are small JSON files, so this has not been measured as a stall, but it is main-thread file I/O. Moving it off the main actor must keep the conflict check in `ProjectLibrary.save` and a synchronous save on quit.
2. **A picture track with an empty edit in the middle** (not only at the head) still inserts that gap. Pass 029 handles empty edits at the head and tail via the track's segment span. No such file has been seen yet.
3. **Reverse shuttle falls back to frame stepping** when `AVPlayerItem.canPlayReverse` is false. It is smooth at 1× but approximate at 8× and has no sound. Not checked on real long-form footage.
4. **Space estimate is an average.** `ExportFailure.estimatedBytes` uses the target bitrate plus 10 percent. A very complex picture can exceed it; the disk-full path during encoding still reports correctly (pass 031).
5. **Launch time** to first window is within noise of 1.0.0 but the sidebar and inspector columns add layout work; see PERFORMANCE_BASELINE.md.
6. **No notarized build.** Apple Development signing only; Developer ID and notarization are still release blockers (SESSION_HANDOFF.md).
7. **SwiftUI accessibility tree is not exposed to tests** without an assistive client, so accessibility checks scan source and model strings rather than the live AX tree. A VoiceOver pass by a person has not been done this cycle.

Resolved this cycle: orphaned staging after a crash (027), range ends off the export frame grid (028), late picture start untested and broken (029), picture-only exports without an audio track (030), raw errors for full disks and removed folders (031), missing `trim` symbol (032), speech denial without a route to Settings (033).
