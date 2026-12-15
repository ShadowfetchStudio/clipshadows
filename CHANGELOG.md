# Changelog

## 1.0.0 — 2026-12-15

First public release of ClipShadows, a native video editor for macOS 15 and later. This build is signed with an Apple Development certificate but is not notarized.

### Fixed
- Clips from cameras whose sound runs longer than the picture no longer play the picture in slow motion. The picture keeps its recorded timing and holds its last frame, so it stays in sync with the sound in the viewer and in exports.
- Exporting a marked range that contains no sound, such as a stretch after the music ends, no longer fails with “The movie is missing its audio mix.” The excerpt is saved without an audio track.
