# Architecture

| Layer | Files | Notes |
| --- | --- | --- |
| Model | `Models.swift`, `TimelineEditing.swift`, `ClipArrangement.swift`, `SubtitleFile.swift`, `ExportRange.swift` | `ClipProject` is a value type with times in `Double` seconds. `frame(_:)` rounds to the project fps. Linked captions remap through edits. |
| Persistence | `ProjectLibrary.swift`, `ProjectPackage.swift`, `ProjectLocation.swift` | JSON revisions with a `.previous` backup, conflict check on save, strict `validate`. Packages are copied in and validated before they become visible. |
| Store | `EditorStore.swift` and `Editor*.swift` extensions | `@MainActor` `ObservableObject`. Every edit is one undo snapshot. Autosave is debounced by 350 ms. |
| Render | `CompositionBuilder.swift`, `VideoCompositor.swift`, `StudioSupport.swift` (ColorPipeline, captions) | One `AVMutableComposition` with alternating video tracks per lane for dissolves. A custom `AVVideoCompositing` renders one `FrameInstruction` per edit interval. Times use a 60000 timescale. Preview and export share this path. |
| Export | `HardwareExporter.swift`, `EditorExport.swift` | AVAssetReader (composition and mix) to AVAssetWriter on one cooperative task. Writes to a hidden sibling staging file, validates size, duration and audio, then commits (replace only when approved and unchanged). |
| Media | `EditorImport.swift`, `AudioAnalysis.swift`, `MovieFrames.swift`, `SmartAutoTools.swift` | Imports copy into the library under UUID names. `MovieFrames` also generates fixtures and the black background movie. |
| UI | `ClipShadowsApp.swift`, `*Pane.swift`, `TimelineView.swift`, `WorkspaceSheets.swift` | SwiftUI with AppKit panels. |

Tooling: `scripts/pass.py` (planner, checks, pass log) with `scripts/test_pass.py`; `scripts/build-app.sh` builds and signs `dist/ClipShadows.app`.
