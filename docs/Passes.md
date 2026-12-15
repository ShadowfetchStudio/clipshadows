# Improvement passes

Run `python3 scripts/pass.py plan` before editing. The most recent follow-up and earlier tests for changed files guide the next check.

## 001 · Portable and private starting point · 2026-12-15 · PASS

- **Problem** The starter build embedded a machine path and allowed speech requests to use the network. There were no regression tests.
- **Change** Use per-user storage with a legacy library check, validate file names and require local speech support. Drop the unused executable memory entitlement.
- **Evidence** The baseline built with four sendability warnings in the writer callbacks. Inspection confirmed that the original speech request only conditionally required local recognition.
- **Checks** focused 2 tests passed (1.4s), full 2 tests passed (1.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** LocationTests
- **Files** Package.swift, Resources/AppIcon.icns, Resources/AppIcon_1024.png, Resources/ClipShadows.entitlements, Resources/Info.plist, Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/ProjectLocation.swift, Sources/ClipShadows/RenderEngine.swift, Sources/ClipShadows/TimelineView.swift, scripts/build-app.sh, scripts/pass.py, tests/LocationTests.swift
- **Next** Introduce project recovery, a real edit history and deterministic timeline operations. Address the writer warnings in the export pass.

## 002 · Protect project revisions and make timeline edits reversible · 2026-12-15 · PASS

- **Problem** Speed changes could overlap neighboring clips, splits duplicated fades, and each adjustment silently overwrote the only save.
- **Change** Added versioned shared-media projects, previous-save recovery as a new copy, conflict checks and a debounced undoable store. Added bounded trims, non-overwriting moves, snapping, markers and retime-aware splitting.
- **Evidence** Old JSON reloads, malformed and externally edited saves survive, slider events coalesce, and a split restores its selection and source bounds through undo and redo.
- **Checks** focused 12 tests passed (1.3s), full 12 tests passed (0.8s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** HistoryTests, LibraryTests, TimelineTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorPlayback.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/TimelineEditing.swift, tests/Fixtures.swift, tests/HistoryTests.swift, tests/LibraryTests.swift, tests/TimelineTests.swift
- **Next** Verify rendered pixels and audio with real media. Use the same composition for preview and export.
