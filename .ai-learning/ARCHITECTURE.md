# Architecture

| Layer | Files | Notes |
| --- | --- | --- |
| Model | `Models.swift`, `TimelineEditing.swift`, `ClipArrangement.swift`, `SubtitleFile.swift`, `ExportRange.swift` | `ClipProject` is a value type with times in `Double` seconds. `frame(_:)` rounds to the project fps. Linked captions remap through edits. |
| Persistence | `ProjectLibrary.swift`, `ProjectPackage.swift`, `ProjectLocation.swift` | JSON revisions with a `.previous` backup, conflict check on save, strict `validate`. Packages are copied in and validated before they become visible. |
| Store | `EditorStore.swift` and `Editor*.swift` extensions | `@MainActor` `ObservableObject`. Every edit is one undo snapshot. Autosave is debounced by 350 ms. |
| Render | `CompositionBuilder.swift`, `VideoCompositor.swift`, `StudioSupport.swift` (ColorPipeline, captions) | One `AVMutableComposition` with alternating video tracks per lane for dissolves. A custom `AVVideoCompositing` renders one `FrameInstruction` per edit interval. Times use a 60000 timescale. Preview and export share this path. |
| Export | `HardwareExporter.swift`, `EditorExport.swift`, `ExportRange.swift` | AVAssetReader (composition and mix) to AVAssetWriter on one cooperative task. Marked ranges snap to the export frame grid. Movies without sound get `SilenceSource` stereo. Free space is checked first; failures pass through `ExportFailure.explain`. Writes to a hidden sibling staging file, validates size, duration and audio, then commits (replace only when approved and unchanged). |
| Staging | `StagingLedger.swift` | Hidden export, package and import staging is registered in `ClipData/Staging` with pid and start time; `EditorStore.init` sweeps dead owners' items in a detached task. |
| Media | `EditorImport.swift`, `AudioAnalysis.swift`, `MovieFrames.swift`, `SmartAutoTools.swift` | Imports copy into the library under UUID names. `MovieFrames` also generates fixtures and the black background movie. |
| UI | `ClipShadowsApp.swift`, `*Pane.swift`, `TimelineView.swift`, `TimelineTools.swift`, `WorkspaceSheets.swift` | `NavigationSplitView` (library sidebar, searchable) with a `VSplitView` of viewer and timeline as detail, and `.inspector` for clip, color and caption controls. Settings is a `TabView` of grouped forms. Playback (`EditorPlayback.swift`) owns J/K/L shuttle rates. AppKit panels for open and save. |

Tooling: `scripts/pass.py` (planner, checks, pass log) with `scripts/test_pass.py`; `scripts/build-app.sh` builds and signs `dist/ClipShadows.app`; `scripts/install.sh` builds Release, signs and swaps the app into `${INSTALL_DIR:-/Applications}`.
