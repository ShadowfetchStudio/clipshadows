# Known issues

Verified against code on 2026-12-15. Ranked by user impact.

1. **Orphaned staging after a crash.** Export staging (`.clipshadows-<UUID>.<ext>` beside the destination), package writes (`.package-<UUID>`) and package imports (`ClipData/media/.import-<UUID>`) are removed by `defer` only. A crash or force quit leaves hidden, possibly multi-gigabyte copies. See `HardwareExporter.swift:32`, `ProjectPackage.swift:26` and `:68`.
2. **Range ends are not snapped to the export frame rate.** Marks snap to the project fps (`ExportRange.swift:8`, `:15`) and `markSelectedClip` uses raw clip bounds. Exporting at a different fps, or a retimed clip, can end on a partial frame. The output validates within one frame.
3. **Held head frame is untested.** Pass 024 handles a picture track that starts after the clip's source start, but no fixture covers it yet.
4. **Silent excerpts have no audio track** (pass 025). Some platforms may prefer a silent stereo track.
5. **No license file, no notarized build.** See SESSION_HANDOFF.md.
