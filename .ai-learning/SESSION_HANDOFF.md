# Session handoff

**2026-12-15. Claude Code, one improvement cycle.**

- Baseline at `10498ee`: planner 11, debug 72 and release 72 tests passed, 0 warnings.
- Pass 024 (`39c6ff1`) keeps picture timing when a source's sound outlasts its video (`CompositionBuilder.swift`). Pass 025 (`b0b6464`) exports a marked range that contains no sound (`HardwareExporter.swift`).
- After: planner 11, debug 74 and release 74 tests passed, 0 warnings.
- Nothing was pushed. `dist/` was not touched.
- Next: IMPROVEMENT_BACKLOG.md items 1 to 3.

Release blockers:
- No LICENSE file. The README says the repository distributes source, but no terms are granted.
- `build-app.sh` signs ad hoc or with an Apple Development identity. There is no Developer ID signing, notarization or stapling.
- Version is `1.0.0` (build 1) in `Resources/Info.plist`. No tags. CHANGELOG.md was started in this session.
- Entitlements are empty. The app is not sandboxed, which is acceptable outside the Mac App Store.
