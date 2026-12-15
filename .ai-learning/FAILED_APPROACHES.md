# Failed approaches

- Building a camera-style fixture (picture plus longer sound) with `AVMutableComposition` and `AVAssetExportSession` passthrough to `.mov` failed with OSStatus -12780 for both LPCM and AAC sound. Writing the file with `AVAssetWriter` worked (`tests/MediaFixtures.swift`, `Fixture.camera`).
- Earlier failed passes (003, 014, 019, 021) are reproduction passes. Each is followed by its fix in `docs/Passes.md`.
- **Trusting `AVAssetTrack.timeRange` for a late picture start (pass 029).** A recorder that starts sound first writes an empty edit at the head of the picture track and `timeRange` still starts at zero, so pass 024's held-head logic never ran and rendering failed with “No video frame”. Use the span of non-empty `segments`.
- **Walking the SwiftUI accessibility tree in tests (cycle 2).** `NSHostingView.accessibilityChildren()` exposed only three menu labels for the whole viewer and timeline, even in a visible (alpha 0) window. Buttons are not materialised without an assistive client. Accessibility is now checked by scanning source for icon-only buttons and by testing model strings.
- **Matching a signing identity by the text in parentheses.** In `Apple Development: Name (XXXXXXXXXX)` the parenthetical is the certificate's user ID, not the team. Read the certificate's OU (`security find-certificate -p | openssl x509 -subject`).
- **Matching running processes by path text.** `ps -o comm` reports the path a process was launched with (`/tmp/...`), not the resolved path (`/private/tmp/...`). Resolve both sides before comparing.
- **A copied `/bin/sleep` as a fake running app** is killed at launch (exit 137) outside its system location. Compile a tiny C program instead.
- **Keeping the 920 × 600 minimum window with a sidebar, viewer, timeline and inspector.** Offscreen renders showed the inspector clipped and the sidebar shifted. The minimum is now 1040 × 620.
- **Deferring the inspector one frame to speed up launch.** It moved first-window time by less than the run-to-run noise and makes the layout reflow as the window opens, so it was not adopted.
- A failed mount could leave the tiny-volume test running on ordinary storage. Require mount success, distinct volume identity and bounded size before writing. A denied mount means no result for that scenario.
- A path alone cannot establish ownership after a folder is replaced. Check device and inode on both live cleanup and relaunch. See passes 035–037.

## 1.4.0 · Passes 044–048

Counting successful writes hid silent overwrites. Start eight saves against one revision and compare every claimed success against the bytes that remain. The unguarded version reported eight winners.
