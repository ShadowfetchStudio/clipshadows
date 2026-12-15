# Project profile

- **What**: ClipShadows, a native macOS 15+ video editor (SwiftUI, AppKit, AVFoundation, Core Image, Speech). No third-party dependencies.
- **Size**: about 10.6k lines of Swift in `Sources/ClipShadows` (one executable target) and `tests/` (Swift Testing, 27 suites, 131 tests of which 4 are opt-in).
- **Version**: 1.2.0 (build 3), 2026-12-15.
- **Toolchain verified**: Swift 6.4 (Xcode toolchain), arm64 macOS 27.2.1, on 2026-12-15.
- **Focus**: frame accuracy, export quality, encoding reliability, media workflows. Stability and correctness before visuals.
- **Workflow**: `AGENTS.md` defines the pass loop: `python3 scripts/pass.py plan`, a regression test first, then `pass.py record`. History lives in `docs/Passes.md`.
- **Data**: the library defaults to `~/Library/Application Support/ClipShadows/ClipData`. Set `CLIPSHADOWS_ROOT` for development and `CS_TEST_ROOT` to move test fixtures.
- **Remote**: GitHub `ShadowfetchStudio/clipshadows`, branch `main`.
