# Project profile

**[Round 13 · 1.7.1 build 18](CRUCIBLE_2026-12-17_R13.md)** · File → Show Last Export in Finder restores the latest movie delivery for each project, including companion subtitles. Settings → Library can disable and clear local path history, enabled by default for up to 20 projects.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). If the earlier file cannot be put back after an exchange, ClipShadows keeps both files: the new export keeps the name and the other file is kept beside it as “name (previous)”. The Export sheet opens with the choices of the last export.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). When a volume cannot swap files atomically, ClipShadows asks for a new export name and leaves the existing export intact.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). On APFS, ClipShadows publishes an export in one atomic step and confirms that the file it replaced was the earlier export. If another file took that name during saving, it goes back and the export stops.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). ClipShadows verifies the destination folder before publishing a movie or subtitles. If the path now points to another folder, the export stops and tells you how to retry.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Both SRT and WebVTT exports compare the bytes on disk with the serialized captions before replacing a file.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 12 validates the video track length, decodes a frame at the end and rechecks file identity before replacement.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Cancellation tests now cover five points from startup through finalization. The exporter rejects incomplete staging files before replacement.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). Repeated project tests checked reopen, relink, export refusal and decoded tail frames across 13,333 clips.

The release regression exercises five additional invalid staging cases. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**ClipShadows 1.7.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

- **What**: ClipShadows, a native macOS 15+ video editor (SwiftUI, AppKit, AVFoundation, Core Image, Speech). No third-party dependencies.
- **Test inventory** · Swift Testing reported 176 tests in 34 suites including opt-in probes.
- **Version**: 1.7.1 (build 10), 2026-12-16.
- **Toolchain verified**: Swift 6.4 (Xcode toolchain), arm64 macOS 27.2.1, on 2026-12-15.
- **Focus**: frame accuracy, export quality, encoding reliability, media workflows. Stability and correctness before visuals.
- **Workflow**: `AGENTS.md` defines the pass loop: `python3 scripts/pass.py plan`, a regression test first, then `pass.py record`. History lives in `docs/Passes.md`.
- **Data**: the library defaults to `~/Library/Application Support/ClipShadows/ClipData`. Set `CLIPSHADOWS_ROOT` for development and `CS_TEST_ROOT` to move test fixtures.
- **Remote**: GitHub `ShadowfetchStudio/clipshadows`, branch `main`.
