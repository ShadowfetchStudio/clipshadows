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
