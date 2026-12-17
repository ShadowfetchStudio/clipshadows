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

## 003 · Reproduce misplaced frames · 2026-12-15 · FAIL

- **Problem** Fitting a landscape image into a square and rotating a square by 90 degrees produced black pixels at the canvas center.
- **Change** Add red and green pixel probes to exercise transform order before modifying the renderer.
- **Evidence** Three pixel expectations failed with the original affine matrix.
- **Checks** focused 3 tests failed (1.0s)
- **Regression** RenderTests
- **Files** tests/RenderTests.swift
- **Next** Translate to the destination center before rotating, scaling and subtracting the source center. Verify the result through the actual AVFoundation compositor.

## 004 · Composite two video lanes and preserve frame geometry and color · 2026-12-15 · PASS

- **Problem** V2 was ignored, fades substituted for dissolves, transforms could move the source offscreen and missing assets vanished without errors.
- **Change** Use one AVFoundation compositor with explicit Rec. 709 color, source orientation, half-open frame instructions, a timed background for stills and gaps, and an outgoing handle or held last frame for dissolves.
- **Evidence** Decoded synthetic shots at exact edit frames. Untagged red and blue initially had green values of 32 and 33. With explicit color properties both measured zero, and the midpoint contained both red and blue. Checked picture in picture, portrait fit, sound with stills and offline errors.
- **Checks** focused 10 tests passed (4.4s), full 20 tests passed (3.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CompositionTests, RenderTests
- **Files** Sources/ClipShadows/CompositionBuilder.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/MovieFrames.swift, Sources/ClipShadows/RenderEngine.swift, Sources/ClipShadows/SmartAutoTools.swift, Sources/ClipShadows/VideoCompositor.swift, tests/CompositionTests.swift, tests/MediaFixtures.swift, tests/RenderTests.swift
- **Next** Protect existing destinations, check codec and audio outputs, cancel work cleanly, and remove the original sendability warnings.

## 005 · Validate movie output before replacing any destination · 2026-12-15 · PASS

- **Problem** The previous exporter deleted an existing file up front, ignored append errors, had no cancellation and passed non-Sendable streams to independent callbacks.
- **Change** Keep both streams on one cooperative task, stage beside the destination, validate the completed tracks, and replace only after confirmation. Choose fresh batch filenames, report partial successes and support cancellation.
- **Evidence** Encoded, reopened and sampled H.264, 4K 60 fps HEVC and ProRes 422 HQ with audio. Cancelling during a replacement preserved the original bytes and cleared the temporary movie. Silent source output contained no spurious audio track. All four compiler warnings were removed.
- **Checks** focused 13 tests passed (3.6s), full 23 tests passed (3.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CompositionTests, ExportTests
- **Files** Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Import files in selection order without blocking the UI. Add efficient waveform data and preview silence edits before committing.

## 006 · Import media in order and review silence edits before applying · 2026-12-15 · PASS

- **Problem** Import ran synchronously, mislabeled unreadable files as audio and inflated short clips. Silence analysis held the entire recording and applied cuts immediately.
- **Change** Inspect and copy media asynchronously, preserve order with one undo, support images and relinking, cache thumbnails and peaks, stream audio windows and review a proposed edit before changing the timeline. Clean up a new capture warning in export progress reporting.
- **Evidence** A 0.2-second movie remained 0.2 seconds. Rejected invalid files left the library empty. Generated tones confirmed a 0.6-second gap was found at a 0.55-second threshold, short gaps stayed intact, and stale results were rejected.
- **Checks** focused 17 tests passed (3.8s), full 30 tests passed (3.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** AudioTests, HistoryTests, ImportTests
- **Files** Sources/ClipShadows/AudioAnalysis.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/SmartAutoTools.swift, tests/AudioTests.swift, tests/ImportTests.swift
- **Next** Implement round-trip subtitle interchange and adjust generated word times for retimed and trimmed sources.

## 007 · Round-trip subtitles and keep generated cues in sync · 2026-12-15 · PASS

- **Problem** The original SRT writer lost a second on rounding. There was no import path, speech ignored speed and long requests could run without a timeout.
- **Change** Add plain-text SRT and WebVTT codecs with validation, editing and replacement. Chunk local transcription, cancel it safely, and map generated cues through clip splits, trims, retiming, moves and silence removal.
- **Evidence** Verified UTF-8 BOM, non-English text, multiline cues, timestamp carries, malformed input, clips at double speed and linked versus manual timing. Decoded title-only exports to verify visible text and a clean alternative of equal duration. Live speech permission was not requested.
- **Checks** focused 23 tests passed (4.0s), full 36 tests passed (3.9s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExportTests, SubtitleTests, TimelineTests
- **Files** Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorSubtitles.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/SmartAutoTools.swift, Sources/ClipShadows/SubtitleFile.swift, Sources/ClipShadows/TimelineEditing.swift, tests/ExportTests.swift, tests/SubtitleTests.swift
- **Next** Bring the new capabilities into a native Mac window with accessible commands and inspect the result at multiple sizes.

## 008 · Build the native Mac workspace and a local practice project · 2026-12-15 · PASS

- **Problem** The editor had one fixed dark layout, a decorative title bar and controls for unavailable actions. Projects, overlays and subtitle workflows needed discoverable entry points.
- **Change** Use a native window, toolbar, split panes, project settings, accessible commands, transcript, media index, thumbnails and track controls. Generate original practice footage and a score on this Mac.
- **Evidence** On a 1340 × 840 Mac window the sample played, a split changed four clips to five, Undo restored four, and selecting a cue opened the matching transcript and picture. Automated checks cover viewport bounds and selection changes.
- **Checks** focused 19 tests passed (43.2s), full 39 tests passed (40.8s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CompositionTests, HistoryTests, WorkspaceTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorPlayback.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/SampleProject.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/ViewerPane.swift, Sources/ClipShadows/WorkspaceSheets.swift, scripts/build-app.sh, tests/WorkspaceTests.swift
- **Next** Correct initial search focus, excessive slider ticks, default zoom and the hidden waveform on compact lanes. Reduce the roughly one-minute debug sample build and inspect both appearances.

## 009 · Animate shots and keep the Mac workspace in sync · 2026-12-15 · PASS

- **Problem** A pre-rendered sample took close to a minute. Search captured Space, compact tracks hid audio, and switching pages could leave a hidden caption selected for deletion.
- **Change** Generate three stills and a score locally. Interpolate editable transform endpoints through splits and silence edits. Focus the timeline on launch, keep fitted zoom through window changes and choose the picture at the playhead for color changes.
- **Evidence** Sample generation, saving and reopening took 0.29 seconds in a debug test. Checked Space, split, trim, move, markers and Undo in the editor. Verified the waveform in a 920-point dark window and sampled decoded opacity frames. Four selection assertions failed before the page fix and now pass.
- **Checks** focused 15 tests passed (4.2s), full 44 tests passed (2.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** MotionTests, WorkspaceTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/MovieFrames.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/SampleProject.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/VideoCompositor.swift, Sources/ClipShadows/ViewerPane.swift, tests/MotionTests.swift, tests/WorkspaceTests.swift
- **Next** Protect pending edits during project duplication and test independent Undo for adjacent controls. Check still duration changes and adjacent shot ordering.

## 010 · Protect unsaved edits and recheck destinations before export · 2026-12-15 · PASS

- **Problem** Saving a copy during the autosave interval skipped an edit in the original. Undo combined unrelated controls. Cached URL metadata and a direct subtitle write could replace a newer file.
- **Change** Flush the original before copying while retaining conflict recovery. Only merge changes to the same continuous control. Duplicate linked speech with its clip. Stage subtitle writes and refresh file metadata immediately before committing an approved replacement.
- **Evidence** Reproduced nine failing assertions for project copies, linked captions and adjacent controls, plus four for a changed movie and an unexpected subtitle file. The same checks now preserve the new bytes, the distinct undo steps and both project revisions.
- **Checks** focused 21 tests passed (3.6s), full 49 tests passed (2.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExportTests, HistoryTests
- **Files** Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/SampleProject.swift, Sources/ClipShadows/UndoCoalescing.swift, tests/ExportTests.swift, tests/HistoryTests.swift
- **Next** Make still duration adjustable independently of the asset and support moving shots earlier or later without disturbing other tracks.

## 011 · Adjust photo timing, exchange shots and detach audio · 2026-12-15 · PASS

- **Problem** A photo was limited to its initial length. Touching shots could not trade places, and separating sound required a manual reimport and realignment.
- **Change** Give stills adjustable duration and free trim handles. Move adjacent shots earlier or later while retaining their gap. Detach sound to a free lane at the same source offset, speed and gain and move linked speech with it.
- **Evidence** Tests extended a photo to 20 seconds on the ruler, preserved a 7.5-second edit through relink and reopen, swapped unequal clips around a gap, and detached double-speed sound to Music when Voice was occupied. Two busy lanes prevented the edit.
- **Checks** focused 26 tests passed (1.3s), full 53 tests passed (2.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ArrangementTests, ImportTests, TimelineTests
- **Files** Sources/ClipShadows/ClipArrangement.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/ArrangementTests.swift
- **Next** Add in and out points for exporting a portion of a project. Verify picture, timing, audio, transitions and resynchronized sidecar text.

## 012 · Export a marked range with synchronized sound and subtitles · 2026-12-15 · PASS

- **Problem** Checking or sharing an excerpt required a destructive cut or a full-length render.
- **Change** Add I and O marks, X to select a shot and Option-X to clear. Show the active range on the ruler and in the export sheet. Read only the marked time span and trim and rebase subtitle sidecars.
- **Evidence** A decoded one-second range began halfway through a red-to-blue dissolve, ended blue and contained the expected tone. Another export began exactly at a movie cut. In the compact editor the ruler and export sheet agreed on 00:00:05:09 through 00:00:08:00. Checked picture in picture, six-second photo timing, two undos, shot exchange and fit on window resize.
- **Checks** focused 26 tests passed (4.2s), full 57 tests passed (2.6s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExportTests, RangeTests, SubtitleTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/RangeTests.swift
- **Next** Run the complete sample through the release pipeline, reopen the delivered media and verify the regression planner against its actual history.

## 013 · Learn from failed passes and decode the complete release sample · 2026-12-15 · PASS

- **Problem** A new test could miss the focused run and a clean tree gave little guidance. Short codec fixtures did not prove the whole sample was deliverable.
- **Change** Rank edited test files and prior failures, explain relevant history for proposed files and check the planner itself. Require evidence in each record. Verify every presentation timestamp, sound levels and both subtitle formats on optimized builds.
- **Evidence** Seven planner tests cover recency, failure weighting, new files, stale suites, sensitive notes and the actual log. FFprobe independently counted 288 H.264 frames at 1920 × 1080 and 24 fps over 12.00 seconds with BT.709 and 48 kHz stereo AAC. Both subtitle files round-tripped all three lines.
- **Checks** planner 7 tests passed (0.0s), focused 8 tests passed (4.7s), full 58 tests passed (2.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 58 tests passed (11.7s)
- **Regression** DeliveryTests, ExportTests
- **Files** scripts/pass.py, scripts/test_pass.py, tests/DeliveryTests.swift
- **Next** Check the smallest overlay size against the renderer and make the practice artwork sharp at HD output. Then verify the public checkout and packaged app.

## 014 · Reproduce undersized controls and caption collisions · 2026-12-15 · FAIL

- **Problem** The inspector permits a 10 percent scale but the renderer stops at 20 percent. Simultaneous captions can share a box, and sample photos are smaller than their output.
- **Change** Add pixel probes for actual overlay extent and simultaneous cue coverage. Check that generated sources cover the HD canvas throughout the zoom.
- **Evidence** A red pixel remained outside the requested bounds, a second subtitle occupied the same rows, and each photo was 1024 by 576.
- **Checks** planner 7 tests passed (0.1s), focused 13 tests failed (1.3s)
- **Regression** MotionTests, RenderTests
- **Files** tests/MotionTests.swift, tests/RenderTests.swift
- **Next** Respect the selected scale, separate overlapping text inside the canvas and raise the sample resolution.

## 015 · Match small overlay sizes and separate simultaneous subtitles · 2026-12-15 · PASS

- **Problem** Two subtitles could obscure each other and the smallest overlay was twice the requested size. The sample showed soft edges when zoomed in.
- **Change** Respect the inspector’s scale, measure long lines before drawing, choose a nearby free row for overlapping cues and render original landscapes with extra room for the camera move.
- **Evidence** Both failing pixel probes passed. The sample now uses 2304 by 1296 stills. Its new release movie decoded 288 frames and the poster comes from frame 30. The same experiment covered a split, a fade and subtitle round trips.
- **Checks** planner 7 tests passed (0.1s), focused 14 tests passed (7.1s), full 60 tests passed (3.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** DeliveryTests, MotionTests, RenderTests
- **Files** Sources/ClipShadows/RenderEngine.swift, Sources/ClipShadows/SampleProject.swift, tests/MotionTests.swift, tests/RenderTests.swift
- **Next** Support moving a single edit between Macs without exposing the rest of the library. Verify recovery with absent or invalid package media.

## 016 · Transfer one editable project as a native Mac package · 2026-12-15 · PASS

- **Problem** A project could move to another Mac only by copying the whole library, including unrelated work.
- **Change** Declare the ClipShadows package type. Add commands, Finder handling and drop support. Include only timeline sources and import an independently validated copy with new on-disk names. Keep the source package unchanged.
- **Evidence** Saved the four-source Alpine Light package and reopened it during a release render. A separate test imported twice with an unused fifth source excluded. Missing, invalid and linked files, a cancelled write and an occupied destination left other work intact. Opening a package saved the previous edit before switching.
- **Checks** planner 7 tests passed (0.1s), focused 14 tests passed (4.3s), full 65 tests passed (3.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 65 tests passed (17.8s)
- **Regression** DeliveryTests, LibraryTests, PackageTests
- **Files** Resources/Info.plist, Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorPackage.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/ProjectPackage.swift, tests/DeliveryTests.swift, tests/PackageTests.swift
- **Next** Confirm the earlier renderer failure informs planning even when only the implementation changes. Audit the public source and run a clean release build.

## 017 · Connect failures to later fixes and document the verified Mac build · 2026-12-15 · PASS

- **Problem** A failing pass that only added tests was invisible when planning a later change to the implementation. The public setup guide did not explain the full editing workflow.
- **Change** Follow regression suites from a source change back to the original failure and show both the problem and the correction. Document the practice edit, controls, package contents, export options and local verification.
- **Evidence** A planner test failed before the change. Planning a renderer edit now recalls passes 014 and 015. A clean public clone passed 65 debug and 65 optimized tests and produced a verified app. Opened the editable package through the macOS file picker, switched projects and undid a frame-one split in the release app.
- **Checks** planner 8 tests passed (0.1s), focused 18 tests passed (6.2s), full 65 tests passed (4.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 65 tests passed (28.7s)
- **Regression** DeliveryTests, PackageTests, RenderTests
- **Files** scripts/pass.py, scripts/test_pass.py
- **Next** Profile playback with long mixed-format projects before deciding whether proxy media would help. Test live on-device Speech with permission on a supported Mac.

## 018 · Resolve only active media when preparing large timelines · 2026-12-15 · PASS

- **Problem** A six-minute timeline with three sources and a thousand unused library entries spent a median 61.4 milliseconds preparing paths on the main thread and looked up sources once per edit.
- **Change** Snapshot path names for used assets, check each source once per build and reuse loaded video and audio track information. Index the current media and defer thumbnail and waveform path checks to their loading tasks.
- **Evidence** The old build failed both lookup assertions. Across five alternating debug pairs, setup medians fell from 160.25 to 38.65 ms, path preparation from 61.41 to 0.28 ms and source resolutions from 360 to 3. Separate tests confirm relink, Undo, reopen and project changes refresh the index.
- **Checks** planner 8 tests passed (0.1s), focused 21 tests passed (3.3s), full 67 tests passed (4.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 67 tests passed (47.1s)
- **Regression** CompositionTests, ImportTests, ScaleTests
- **Files** Sources/ClipShadows/CompositionBuilder.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/TimelineView.swift, tests/ScaleTests.swift
- **Next** Test live speech on supported offline languages with the owner’s consent. Evaluate proxy media against real long-form 4K sources on additional Macs.

## 019 · Reproduce clip edits behind a caption selection · 2026-12-15 · FAIL

- **Problem** Opening Captions while a cue was at the playhead left the previous clip active. A second Delete could remove video without another selection.
- **Change** Add regressions for repeated Delete, Undo, Redo and media commands at a gap in the transcript.
- **Evidence** In the packaged editor the status bar still named Daybreak with a caption highlighted. Two new workspace tests reproduced twelve failed assertions, including a changed clip list after a second Delete.
- **Checks** planner 8 tests passed (0.1s), focused 15 tests failed (3.0s)
- **Regression** WorkspaceTests
- **Files** tests/WorkspaceTests.swift
- **Next** Preserve a clip as the transcription source and restore it on return to Edit. Limit editing commands to the visible selection.

## 020 · Keep clip commands separate from transcript selections · 2026-12-15 · PASS

- **Problem** Caption mode retained a hidden clip selection. The second Delete and other clip commands could change the underlying timeline.
- **Change** Keep the previous clip for a return to Edit or transcription. Restrict editing to the visible selection, name the caption in the status bar and remember transcript focus through Undo and Redo. Prefer a linked caption’s actual source for transcription.
- **Evidence** The two failing workspace tests now pass. A third checks switching sources and projects. In the Mac app, Delete twice left four clips and two captions. Undo restored the caption and Redo removed only that caption. Checked compact light and dark windows, ripple delete and a cancelled transcription sheet showing Lake Bells.
- **Checks** planner 8 tests passed (0.1s), focused 31 tests passed (6.8s), full 70 tests passed (6.6s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 70 tests passed (62.8s)
- **Regression** ArrangementTests, HistoryTests, SubtitleTests, WorkspaceTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/WorkspaceTests.swift
- **Next** Evaluate long 4K playback with real-world codecs on more Macs. Verify live speech with permission on a supported device.

## 021 · Reproduce an omitted regression on a clean checkout · 2026-12-15 · FAIL

- **Problem** With four regression suites in pass 020, the default plan showed only the first three alphabetically. WorkspaceTests was missing even though it found the failure in pass 019.
- **Change** Test the command output on a clean tree, with an explicit file, with old records and after planner edits.
- **Evidence** The default plan skipped WorkspaceTests while a plan for StudioSupport.swift ranked it first. Two command tests failed before the change.
- **Checks** planner 11 tests failed (0.1s)
- **Regression** WorkspaceTests
- **Files** scripts/test_pass.py
- **Next** Apply evidence ranking to clean checkouts and show the Python test command for planner changes.

## 022 · Rank checks from the last pass on clean checkouts · 2026-12-15 · PASS

- **Problem** The default plan could drop an important regression after its fix was committed because it took three suites in alphabetical order.
- **Change** Use files from the most recent record for a clean plan, keep the earlier behavior for records without filenames and include a direct Python check for planner work. Keep explicit file plans independent and use only actual changes when recording.
- **Evidence** Replayed the unmodified pass 020 log from Git on a clean tree. WorkspaceTests moved from omitted to first place, and both the failure and its fix appeared. Three new command tests cover this scenario, explicit paths, older records and planner commands.
- **Checks** planner 11 tests passed (0.1s), focused 14 tests passed (9.6s), full 70 tests passed (5.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 70 tests passed (32.3s)
- **Regression** RenderTests, WorkspaceTests
- **Files** scripts/pass.py, scripts/test_pass.py
- **Next** Measure sustained 4K playback with multiple real codecs on additional Macs. Verify live speech only with permission on a supported device.

## 023 · Show accurate durations and motion values for short shots · 2026-12-15 · PASS

- **Problem** After splitting a 24 fps clip one frame in, the accessibility label said the first piece lasted 0.0 s and the remaining piece still lasted 4.0 s. Interpolated positions displayed negative zero.
- **Change** Round once to milliseconds before formatting durations. Keep fractional seconds through minute and hour boundaries. Share localized percentage and angle labels between visible and accessible inspector controls and normalize zero.
- **Evidence** Eight duration assertions failed before the fix. Compact light and dark windows now report 0.042 s and 3.958 s after a first-frame split. The inspector reads 100.13 percent scale with offsets of −0.05 and −0.04 percent. Undo restores four seconds and zero offsets. Tests cover 24, 30 and 60 fps, decimal commas and time rollovers.
- **Checks** planner 11 tests passed (0.1s), focused 28 tests passed (1.6s), full 72 tests passed (3.8s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 72 tests passed (25.8s)
- **Regression** MotionTests, TimelineTests, WorkspaceTests
- **Files** Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/WorkspaceTests.swift
- **Next** Check sustained 4K playback with real long-form sources on additional Macs. Test live local speech only with permission on a supported device.

## 024 · Keep picture timing when a camera file's sound outlasts its video · 2026-12-15 · PASS

- **Problem** A clip whose source sound ran longer than its picture was slowed to fill the clip. With 0.4 s of picture beside 0.8 s of sound, timeline frames 6, 9 and 11 showed source frames 3, 4 and 5, drifting away from the sound.
- **Change** Place the picture at its recorded offset and speed within the clip, and hold the first or last frame over any uncovered head or tail instead of scaling the whole source range. Differences under a millisecond still close by scaling so ordinary clips are unchanged.
- **Evidence** A new composition test with a generated camera movie failed three frame assertions before the change. Afterwards every sampled frame matches its source, the held frame covers the tail, and an H.264 export keeps 0.8 s of sound with frame 4 red and frame 9 blue when decoded.
- **Checks** planner 11 tests passed (0.1s), focused 14 tests passed (8.5s), full 73 tests passed (3.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 73 tests passed (39.2s)
- **Regression** CompositionTests
- **Files** Sources/ClipShadows/CompositionBuilder.swift, tests/CompositionTests.swift, tests/MediaFixtures.swift
- **Next** Add a fixture whose picture starts after its sound to exercise the held head frame, and audit dissolve handles for sources with short picture tracks.

## 025 · Export a marked range that contains no sound · 2026-12-15 · PASS

- **Problem** Marking a range after the voice ended and before the music began failed every export with the message that the movie was missing its audio mix, although the timeline had picture there.
- **Change** Read only audio tracks with media in the marked span. A silent excerpt becomes a picture-only movie, and an excerpt that reaches sound keeps its leading silence and the correct duration.
- **Evidence** The new range test failed with the audio-mix error before the change. Afterwards a 0.6 to 1.4 s excerpt decodes as 0.8 s of red picture with no audio track, and a 1.2 to 1.8 s excerpt is silent for its first 0.3 s and then carries the music.
- **Checks** planner 11 tests passed (0.1s), focused 15 tests passed (6.1s), full 74 tests passed (2.7s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 74 tests passed (27.0s)
- **Regression** ExportTests, RangeTests
- **Files** Sources/ClipShadows/HardwareExporter.swift, tests/RangeTests.swift
- **Next** Decide whether paired social exports should always carry a silent stereo track for platforms that expect one.

## 026 · Package the 1.0.0 release · 2026-12-15 · PASS

- **Problem** The first public release needed a dated changelog section, first-launch guidance for an unnotarized download and a verified local package.
- **Change** Turned Unreleased into 1.0.0 dated 2026-12-15 and added a First launch section to the README. Version 1.0.0 build 1 was already set in Info.plist. No source changed.
- **Evidence** build-app.sh release built an arm64 app signed with an Apple Development identity, team MJ53Q33F9P, hardened runtime. Strict deep codesign verification passed before and after unzipping the ditto archive, plist reads 1.0.0 build 1 and SHA256SUMS verifies. spctl rejects it as expected without notarization.
- **Checks** planner 11 tests passed (0.1s), focused 1 tests passed (3.7s), full 74 tests passed (34.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 74 tests passed (50.4s)
- **Regression** DeliveryTests
- **Next** Sign with Developer ID and notarize before publishing, then decide on a universal binary for Intel Macs.

## 027 · Remove staging left by a crash or force quit · 2026-12-15 · PASS

- **Problem** Export staging (.clipshadows-<UUID>), package writes (.package-<UUID>) and package imports (media/.import-<UUID>) were removed only by defer, so a crash or force quit left hidden, possibly multi-gigabyte copies forever. Validated in HardwareExporter, ProjectPackage and EditorImport at 5fa43c6: no other code removed them. Media imports also copied straight to their final library name, so an interrupted copy left a truncated library file.
- **Change** Register every staging item with its owning pid and process start time in ClipData/Staging before creating it and unregister after commit or removal. At launch a detached sweep removes items whose owner no longer runs, only when the name matches a strict generated pattern; folders the user chose are never scanned. Unregistered .import- items in the media folder (from 1.0.0) are removed once older than an hour. Media imports copy to a hidden registered name and rename when complete.
- **Evidence** New CleanupTests: crashed export and package staging from a dead pid and a recycled pid are removed, a running import is kept, a record naming a user file never deletes it, old unregistered .import- folders go while fresh ones and ordinary media stay, EditorStore removes an orphan at launch, and finished, cancelled and imported work leaves no staging or records.
- **Checks** planner 11 tests passed (0.1s), focused 15 tests passed (15.4s), full 79 tests passed (6.4s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CleanupTests
- **Files** Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/ProjectPackage.swift, Sources/ClipShadows/StagingLedger.swift, tests/CleanupTests.swift
- **Next** Snap export ranges to the export frame grid.

## 028 · Snap marked ranges to whole export frames · 2026-12-15 · PASS

- **Problem** Marks snap to the project rate, so a 30 fps range exported at 24 fps (frames 3 to 14 = 2.4 to 11.2 export frames) began and ended partway through a frame. Mark Clip Range on a retimed clip used raw clip bounds that fall between frames. Validation accepted the result within one frame.
- **Change** ExportRange.snap rounds both ends to whole frames of the export rate, keeps at least one frame and stays inside the timeline; HardwareExporter applies it to every marked range. Mark Clip Range snaps to whole project frames.
- **Evidence** Before the change the 30-to-24 fps export failed its frame-count, movie-duration and track-duration checks and the retimed clip marked a bound 0.43 frames off the grid. Afterwards the excerpt decodes as exactly 9 frames spaced 1/24 s apart with a 0.375 s duration, the retimed clip marks whole frames, and edge cases keep one frame and stay inside the timeline.
- **Checks** planner 11 tests passed (0.1s), focused 18 tests passed (12.8s), full 82 tests passed (3.7s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** RangeTests
- **Files** Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/HardwareExporter.swift, tests/RangeTests.swift
- **Next** Cover a clip whose picture starts after its sound.

## 029 · Hold the first frame when a camera's picture starts after its sound · 2026-12-15 · PASS

- **Problem** Pass 024's held head frame was untested. A new fixture whose picture starts 0.2 s after its sound showed that such files carry an empty edit at the head of the picture track while its timeRange still starts at zero. The composition inserted the empty edit and every render failed with 'No video frame for late'.
- **Change** CompositionBuilder takes the picture span from the track's non-empty segments, so the existing hold logic covers the head with the first real frame and dissolves into and out of the clip have media throughout. The camera fixture can now delay its picture.
- **Evidence** Before the change the new test failed with 'No video frame for late'. Afterwards timeline frames 0, 3, 5 and 6 show the held green first frame, 7 and 14 red, 15 and 23 blue; an H.264 export decodes green at frame 3 with sound across 90 percent of the clip; a dissolve from white into the clip and from its held last frame into black both blend.
- **Checks** planner 11 tests passed (0.1s), focused 15 tests passed (10.0s), full 83 tests passed (4.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CompositionTests
- **Files** Sources/ClipShadows/CompositionBuilder.swift, tests/CompositionTests.swift, tests/MediaFixtures.swift
- **Next** Give excerpts and picture-only projects a silent stereo track.

## 030 · Give movies without sound a silent stereo track · 2026-12-15 · PASS

- **Problem** A project or marked range with no sound exported with no audio track (pass 025). Upload services and editing applications expect a stereo track in MP4 and ProRes deliveries, and a paired social export could be rejected or show no sound controls.
- **Change** Every delivery preset declares expectsAudio. When no audio has media in the exported span, the exporter writes timed 48 kHz 16-bit stereo silence from start to end through the same AAC or 24-bit PCM encoder, and validation requires the audio track. Callers can still request a picture-only movie. The export sheet says Silent stereo track.
- **Evidence** Before the change the quiet 0.6 to 1.4 s excerpt and an H.264 export of footage without sound had no audio track. Afterwards H.264 and ProRes exports of a still carry a 2-second 48 kHz stereo track whose decoded peaks are all below 0.001, the quiet excerpt carries 0.8 s of silence, the excerpt that reaches music is unchanged, and includeSilentAudio false still omits the track.
- **Checks** planner 11 tests passed (0.1s), focused 24 tests passed (10.1s), full 84 tests passed (3.4s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExportTests, RangeTests
- **Files** Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/Models.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/ExportTests.swift, tests/RangeTests.swift
- **Next** Explain disk-full, removed-destination and cancelled exports in plain words.

## 031 · Explain full disks and removed folders during export · 2026-12-15 · PASS

- **Problem** Removing the destination folder during an export failed with the raw AVFoundation text 'The operation could not be completed ... An unknown error occurred (-17913)'. A full disk was discovered only when the encoder failed, also with a raw error, and nothing checked free space first.
- **Change** HardwareExporter wraps every failure except cancellation in ExportFailure.explain: out-of-space (Cocoa, POSIX ENOSPC/EDQUOT and AVError.diskFull anywhere in the underlying chain), a destination folder that no longer exists, and missing write permission each get a plain message with the next step. Before encoding, the estimated size (codec bitrate, or 220 Mb/s ProRes 422 HQ scaled by pixels and rate, plus 10 percent) is compared with the volume's available capacity. Staging cleanup already guarantees no partial file.
- **Evidence** Before the change the removed-folder test caught the raw -17913 error. Afterwards it reports that the folder Drive is no longer available and leaves no staging or ledger records. With CLIPSHADOWS_DISK_TESTS=1 a real 4 MB HFS+ disk image refuses a 4-second ProRes export up front and, with the estimate disabled, fills during encoding and reports there isn't enough free space on CSFull with no file left on the volume. Mapping tests cover nested POSIX errors, permission and unknown errors.
- **Checks** planner 11 tests passed (0.1s), focused 23 tests passed (7.8s), full 88 tests passed (3.6s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CleanupTests, ReliabilityTests
- **Files** Sources/ClipShadows/HardwareExporter.swift, tests/ReliabilityTests.swift
- **Next** Move the editor to a sidebar and inspector layout with J/K/L shuttle and pinch zoom.

## 032 · Native window layout, J/K/L shuttle and plain feedback · 2026-12-15 · PASS

- **Problem** The editor used fixed HSplitView panes with custom toggles, a forced-dark empty viewer, per-pane filter fields and a single-form settings window. There was no J/K/L shuttle or pinch zoom, export progress had no time estimate, errors offered no next step, the Trim menu showed no icon because the symbol 'trim' does not exist, look thumbnails were graded and the project list was decoded on the main thread, and the playhead and selection used red and yellow.
- **Change** Library is a NavigationSplitView sidebar with a searchable field (Find, Command-F) and the inspector uses .inspector with SceneStorage restoration. Empty states use ContentUnavailableView with actions. J, K and L play backward, stop and play forward, doubling to 8x, with a frame-stepping fallback when reverse decoding is unavailable; pinch zooms the timeline. Export shows time remaining and Command-period cancels; failures offer Export Again. Settings is a TabView of grouped forms (General, Editing, Library). Symbols use text styles, the playhead uses the label color and selection the accent color, animation respects Reduce Motion, a narrow timeline toolbar becomes icon-only, and the minimum window is 1040 by 620 so sidebar, viewer, timeline and inspector all fit.
- **Evidence** New InterfaceTests cover shuttle speeds and store state, time-remaining text, recovery actions, a source scan that every icon-only button has a name, clip descriptions that speak speed, mute and animation, and that every SF Symbol literal exists (it failed on 'trim' before the fix). Offscreen renders at 1040x620 and 1340x840 in light and dark showed the old 920x600 minimum clipped the inspector and timeline with the new layout, which led to the larger minimum. The SwiftUI accessibility tree is only partly exposed without an assistive client, so labels are checked in source and model rather than through AX.
- **Checks** planner 11 tests passed (0.1s), focused 24 tests passed (13.6s), full 96 tests passed (7.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, WorkspaceTests
- **Files** Sources/ClipShadows/AudioAnalysis.swift, Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorPlayback.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/ViewerPane.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift
- **Next** Add an install script and measure launch, idle CPU and memory against the 1.0.0 build.

## 033 · Open the Speech Recognition pane when permission is denied · 2026-12-15 · PASS

- **Problem** When speech permission was denied, Transcribe showed a banner telling people to find the setting themselves, with no way to get there.
- **Change** EditorError can carry a recovery action, tool failures pass it to the banner, and a denied speech permission offers Open Privacy Settings, which opens Privacy & Security > Speech Recognition. The message says what is needed and what to do next.
- **Evidence** New InterfaceTests.deniedPermissionOffersTheSettingsPane runs a failing tool and checks the banner text, the openSpeechSettings recovery and its button title. Live permission denial was not exercised because it needs a person to answer the system prompt.
- **Checks** planner 11 tests passed (0.1s), focused 25 tests passed (8.6s), full 97 tests passed (66.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests
- **Files** Sources/ClipShadows/EditorSmartTools.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/SmartAutoTools.swift, tests/InterfaceTests.swift
- **Next** Bump to 1.1.0 and update the README, changelog and project notes.

## 034 · Release 1.1.0 · 2026-12-15 · PASS

- **Problem** Cycle 2 changes (passes 027 to 033) needed a version, user-facing notes, install instructions and updated project notes.
- **Change** Version 1.1.0 build 2 in Info.plist; changelog entry; README features, shortcuts, first launch and install.sh usage; .ai-learning audit checklist, performance before and after, test history, known issues, backlog, failed approaches and reusable learnings.
- **Evidence** check --release before recording: 97 tests passed in debug and release with warnings as errors. Launch measured over 9 alternating runs: 369 ms (1.0.0) vs 437 ms (1.1.0) first window, idle CPU 0.03 % both, footprint 55.9 vs 58.5 MB. install.sh tested only in the scratch folder.
- **Checks** planner 11 tests passed (0.1s), focused 41 tests passed (4.3s), full 97 tests passed (3.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 97 tests passed (16.1s)
- **Regression** CleanupTests, ExportTests, InterfaceTests, RangeTests, ReliabilityTests
- **Files** Resources/Info.plist
- **Next** Move autosave off the main actor, and have a person check the new layout on screen with VoiceOver, Increase Contrast and Full Keyboard Access.

## 035 · Protect media, playback and export boundaries · 2026-12-15 · FAIL

- **Problem** Linked staging folders could redirect cleanup, invalid imports could leave files, a failed install lost the old copy, reverse playback changed direction and subtitle times drifted.
- **Change** Validate ownership and stage installs, release player observers, retain shuttle direction, and share frame-snapped delivery bounds with the sheet and sidecars.
- **Evidence** Isolated baseline reproductions failed 11 data and 9 playback assertions. A simulated final signature failure lost the previous installation. Verified recovery by inode.
- **Checks** planner 11 tests passed (0.1s), focused 20 tests passed (14.8s), full 107 tests failed (4.6s)
- **Regression** DataProtectionTests, PlaybackDeliveryTests, ReliabilityTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorPlayback.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/StagingLedger.swift, Sources/ClipShadows/ViewerPane.swift, Sources/ClipShadows/WorkspaceSheets.swift, scripts/install.sh, scripts/test-install.sh, tests/DataProtectionTests.swift, tests/PlaybackDeliveryTests.swift
- **Next** Check delivery controls at minimum width and with a filtered library.

## 036 · Guard live cleanup and retry missing drives · 2026-12-15 · FAIL

- **Problem** A replacement directory at a reused path lost a same-named file. The export test expected a retry record to disappear before remount.
- **Change** Check parent device and inode on both live and deferred removal, route cleanup through one path and verify retry on reconnection.
- **Evidence** liveCleanupRefusesReplacedFolder reproduced deletion before fix. Simulate disappearance at 30% and verify the journal after a new launch.
- **Checks** planner 11 tests failed (0.1s)
- **Regression** CleanupTests, DataProtectionTests, ReliabilityTests
- **Files** Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/ProjectPackage.swift, Sources/ClipShadows/StagingLedger.swift, tests/DataProtectionTests.swift, tests/ReliabilityTests.swift
- **Next** Recheck interrupted exports on physical removable media.

## 037 · Respect targeted regressions after failures · 2026-12-15 · PASS

- **Problem** An unrelated failure occupied all three recommendations and broke the check runner.
- **Change** Rank the latest failure unconditionally only when no paths are given. Verify the guarded cleanup from pass 036.
- **Evidence** Two planner test failures with an unrelated three-suite record, plus live folder replacement and simulated drive loss.
- **Checks** planner 12 tests passed (0.1s), focused 16 tests passed (11.9s), full 108 tests passed (4.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CleanupTests, DataProtectionTests, ReliabilityTests
- **Files** Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/ProjectPackage.swift, Sources/ClipShadows/StagingLedger.swift, scripts/pass.py, scripts/test_pass.py, tests/DataProtectionTests.swift, tests/ReliabilityTests.swift
- **Next** Recheck UI layout and contrast at both sizes.

## 038 · Widen editing space and keep project work responsive · 2026-12-15 · PASS

- **Problem** Search vanished on empty results, export overflowed and timeline labels disappeared at 1040 points. Autosaves stalled the main actor and edge edits could become unsaveable.
- **Change** Use nested native split views, adaptive playback, persistent search and save recovery, clearer labels and selections, bounded edits and serialized background saves.
- **Evidence** At 1040 points the timeline now has 924 usable points. Split and undo produced five then four clips. Three optimized 1000-cut probes reduced the median peak gap from 49.6 to 3.6 ms. First-frame marker and track contrast tests initially failed.
- **Checks** planner 12 tests passed (0.1s), focused 36 tests passed (7.5s), full 125 tests passed (3.5s), resources passed (0.0s), diff passed (0.1s), index passed (0.0s)
- **Regression** AutosaveTests, InterfaceTests, ProjectBoundsTests, StudioTests, WorkspaceTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/ProjectSave.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/ViewerPane.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/AutosaveTests.swift, tests/EnduranceTests.swift, tests/ProjectBoundsTests.swift, tests/StudioTests.swift
- **Next** Fix Find focus after timeline clicks, resize focus ring and inspect light appearance.

## 039 · Native search and adjustable workspace · 2026-12-15 · PASS

- **Problem** Find stayed on the timeline and its large focus ring overlapped the resized timeline. Long sessions need a way to simplify busy tracks.
- **Change** Use NSSearchField with a durable focus request, indicate timeline focus at its edge, make shortcuts scrollable and expose panel, thumbnail and waveform controls.
- **Evidence** Hosted test initially failed to locate a native search field. After the fix it focused from a hidden sidebar and restored the list. Live Command-F filtered the library, Escape restored four items and Option-Command-3 hid tracks.
- **Checks** planner 12 tests passed (0.1s), focused 28 tests passed (4.1s), full 126 tests passed (4.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, StudioTests, WorkspaceTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift
- **Next** Inspect decoded preview captures and export paths.

## 040 · Preserve zoom, recover previews and clean unusual filenames · 2026-12-15 · PASS

- **Problem** At frame zero, hiding and showing the timeline reset 180 points per second to 87.8. Two export names left staging behind, and a failed preview stayed black after dismissal.
- **Change** Reset zoom on project activation. Limit temporary suffixes independently of final names. Offer preview retry, disable inactive Trim, enlarge adjustment values and require a verified tiny volume for the opt-in disk test.
- **Evidence** Reproduced both leftover files. Restoring a missing still rebuilt the preview. The opt-in disk mount returned permission denied and the corrected test stopped before writing. Captures use a real composition frame because cacheDisplay omits video.
- **Checks** planner 12 tests passed (0.1s), focused 36 tests passed (5.7s), full 128 tests passed (4.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** DataProtectionTests, ExportTests, ImportTests, InterfaceTests, PlaybackDeliveryTests, ReliabilityTests
- **Files** Sources/ClipShadows/EditorImport.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/InspectorPane.swift, Sources/ClipShadows/LibraryPane.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/ViewerPane.swift, tests/DataProtectionTests.swift, tests/InterfaceTests.swift, tests/PlaybackDeliveryTests.swift, tests/ReliabilityTests.swift
- **Next** Repeat the full-volume check on a Mac that permits temporary disk images.

## 041 · Reuse unchanged timeline lanes and verify build metadata · 2026-12-15 · PASS

- **Problem** Seeking forced layout for every visible clip. The changelog omitted the build identifier.
- **Change** Give SwiftUI an equatable snapshot for track content, keep gestures live, and require a matching version and build in the release notes.
- **Evidence** At 1000 visible edits the middle of 12 optimized seek and layout samples fell from 102.2 ms to 22.7 ms. A new test checks that seeking keeps the snapshot stable and edits, selections and captions update it.
- **Checks** planner 12 tests passed (0.1s), focused 20 tests passed (6.8s), full 131 tests passed (4.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, PlaybackDeliveryTests, ReleaseTests, StudioTests
- **Files** Resources/Info.plist, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/TimelineView.swift, tests/ReleaseTests.swift, tests/StudioTests.swift
- **Next** Recheck controls on the optimized app, compare the matching frame captures and verify the release archive.

## 042 · Verify ClipShadows 1.2.0 build 3 · 2026-12-15 · PASS

- **Problem** The dense timeline optimization required a new signed archive and another complete release check.
- **Change** Build the arm64 release with the established team, verify extracted signature and executable, and run optimized tests including full sample decoding.
- **Evidence** The package and extracted executable match. Capture tests substitute a decoded composition frame only in the test host. Disk-image mounting remains unavailable.
- **Checks** planner 12 tests passed (0.1s), focused 41 tests passed (4.2s), full 131 tests passed (4.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 131 tests passed (30.1s)
- **Regression** AutosaveTests, DataProtectionTests, DeliveryTests, ExportTests, InterfaceTests, PlaybackDeliveryTests, ReleaseTests, StudioTests
- **Next** Check installed launch, range export and remote artifact digest.

## 043 · Name a frame during playback and find it across the timeline · 2026-12-15 · PASS

- **Problem** Two default markers could share a label after deletion. Finding a phrase while grading required leaving Color.
- **Change** Avoid default label collisions, snapshot the marker frame and search one transient index. Seek only on confirmation.
- **Evidence** Duplicate label reproduced. Hosted arrow and Return test reached five seconds. Inspected light and dark captures. On 2000 rows 100 queries took 39.6 ms with 1.57 ms setup versus 175.8 ms for separate filters.
- **Checks** planner 12 tests passed (0.1s), focused 31 tests passed (20.7s), full 136 tests passed (7.2s), resources passed (0.0s), diff passed (0.1s), index passed (0.1s), release 136 tests passed (71.7s)
- **Regression** InterfaceTests, MomentTests, ReleaseTests, TimelineTests
- **Files** Resources/Info.plist, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift, tests/MomentTests.swift
- **Next** Test long transcripts with assistive input and verify the first search after project switching.

## 044 · Serialize competing project saves · 2026-12-15 · PASS

- **Problem** All eight simultaneous writers reported success against one revision. Every autosave rewrote the launch pointer.
- **Change** Use a nonblocking exclusive lock during comparison and replacement. Leave the current pointer untouched when its contents match.
- **Evidence** The held-lock test previously advanced both revision files. Ten rounds with eight writers now preserve one winning edit and the original recovery data. Pointer inode stayed unchanged.
- **Checks** planner 12 tests passed (0.1s), focused 33 tests passed (6.2s), full 139 tests passed (53.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.1s)
- **Regression** AutosaveTests, LibraryTests, RevisionTests
- **Files** Sources/ClipShadows/ProjectLibrary.swift, tests/RevisionTests.swift
- **Next** Check a missing primary file and a damaged recovery revision.

## 045 · Recover orphaned saves in Projects · 2026-12-15 · PASS

- **Problem** A missing primary disappeared from Projects. Damaged edits lost their searchable title and an unavailable folder appeared empty.
- **Change** List both revision filenames, validate previous saves, present loading and retry states, and recover a readable prior edit under a new identity.
- **Evidence** Both recovery cases failed before. A missing primary now restores the previous title with the original bytes untouched. Wrong IDs, links and an inaccessible folder have tests.
- **Checks** planner 12 tests passed (0.1s), focused 34 tests passed (6.8s), full 142 tests passed (18.3s), resources passed (0.0s), diff passed (0.1s), index passed (0.5s)
- **Regression** HistoryTests, LibraryTests, PackageTests, RecoveryTests
- **Files** Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ProjectLibrary.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/AutosaveTests.swift, tests/HistoryTests.swift, tests/InterfaceTests.swift, tests/LibraryTests.swift, tests/PackageTests.swift, tests/ProjectBoundsTests.swift, tests/RecoveryTests.swift
- **Next** Inspect the picker with mixed healthy and missing primary files.

## 046 · Move transcript lookup off the main actor · 2026-12-15 · PASS

- **Problem** A 20000-cue build and lookup blocked the main actor for about 106 ms in isolated debug runs.
- **Change** Prepare one index off the main actor. Cancel superseded queries and publish only the requested text. Hold Return until its results arrive.
- **Evidence** Three isolated debug probes measured gaps of 3.10, 3.06 and 3.06 ms. One mixed run with window creation reached 175 ms. A cancelled query cannot publish incomplete results.
- **Checks** planner 12 tests passed (0.1s), focused 17 tests passed (5.4s), full 144 tests passed (56.7s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, MomentTests, TranscriptTests
- **Files** Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, tests/TranscriptTests.swift
- **Next** Check a long middle match, keyboard search, recovery and release layout in each appearance.

## 047 · Reveal matching words and support keyboard recovery · 2026-12-15 · PASS

- **Problem** Middle truncation hid long caption matches. Project search needed an end-to-end keyboard check.
- **Change** Show an emphasized excerpt for visible hits, retain full spoken text, and scroll the project selection into view.
- **Evidence** Checked light and dark compact windows, both result types and recovery metadata. A hosted search followed by Return recovered High tide into a new project. Unicode excerpt and multiline checks passed.
- **Checks** planner 12 tests passed (0.1s), focused 22 tests passed (18.3s), full 146 tests passed (53.3s), resources passed (0.0s), diff passed (0.1s), index passed (0.3s)
- **Regression** InterfaceTests, RecoveryTests, TranscriptTests
- **Files** Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift, tests/TranscriptTests.swift
- **Next** Recheck the signed package and available distribution credentials.

## 048 · Validate ClipShadows 1.4.0 build 5 · 2026-12-15 · PASS

- **Problem** Recovery, search and concurrent save changes require optimized validation and a distribution permission check.
- **Change** Update release metadata and guard against debug access and disabled library validation in the signing configuration.
- **Evidence** All changes retain the project format and use native frameworks. The release check includes full sample decoding. No Developer ID identity is available on this Mac.
- **Checks** planner 12 tests passed (0.1s), focused 28 tests passed (17.6s), full 146 tests passed (64.5s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 146 tests passed (89.1s)
- **Regression** DeliveryTests, InterfaceTests, RecoveryTests, ReleaseTests, RevisionTests, TranscriptTests
- **Files** Resources/Info.plist, tests/ReleaseTests.swift
- **Next** Check the signed installation, checksum and distribution limitations before public release.

## 049 · Isolate excerpt dependencies and recover marks · 2026-12-15 · PASS

- **Problem** A half-second render resolved all 100 assets and failed on an unrelated offline shot. Deleting the last shot erased marks across Undo.
- **Change** Filter by timed intersection including outgoing dissolve tails. Preserve original timestamps. Restore automatically bounded marks unless the user has since changed them.
- **Evidence** Both failures reproduced on 7885168. ExcerptTests now resolves one asset, checks a real movie duration and rejects an offline transition input.
- **Checks** planner 12 tests passed (0.1s), focused 28 tests passed (2.6s), full 149 tests passed (6.6s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExcerptTests, RangeTests, RenderTests
- **Files** Sources/ClipShadows/CompositionBuilder.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/HardwareExporter.swift, tests/ExcerptTests.swift
- **Next** Exercise filtered marker selection and preserve ordinary navigation.

## 050 · Mark a found clip, caption or section · 2026-12-15 · PASS

- **Problem** Setting both marks after finding a named section required leaving search and navigating to the next boundary.
- **Change** Add Mark Range with Command-R and a secondary-click action. Preserve Return and use the full timeline for the next marker.
- **Evidence** MomentTests covers a hidden next boundary, captions, clips, the timeline end and a different project. The same five-job fixture now invokes one selection command.
- **Checks** planner 12 tests passed (0.1s), focused 20 tests passed (9.9s), full 150 tests passed (5.8s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExcerptTests, InterfaceTests, MomentTests
- **Files** Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, tests/ExcerptTests.swift, tests/MomentTests.swift
- **Next** Check cancellation between the last encoded frame and file replacement.

## 051 · Make finalization visible and test late cancellation · 2026-12-15 · PASS

- **Problem** The last encoding callback jumped to saved, so threshold probes at 99 and 99.5 percent could only cancel after publication. Frame math could also trap on extreme values.
- **Change** Report finishing and checking before commit, check cancellation, ignore older progress, keep frame arithmetic in floating point and reject disjoint ranges.
- **Evidence** All three cancellation thresholds retain original bytes. Six overlapping debug deliveries in three isolated editors succeeded with one resolution per movie (73–275 ms).
- **Checks** planner 12 tests passed (0.1s), focused 18 tests passed (3.3s), full 151 tests passed (5.9s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ExcerptTests, ExportTests, RangeTests
- **Files** Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/HardwareExporter.swift, tests/ExcerptTests.swift, tests/ExportTests.swift, tests/RangeTests.swift
- **Next** Show the user how much storage and how many frames they are about to deliver.

## 052 · Preview section boundaries, frame count and disk budget · 2026-12-15 · PASS

- **Problem** Search did not explain the endpoint of a marker and the export sheet reported project timecodes even after changing output rate.
- **Change** Announce the unfiltered span, use output timecodes, display frames and estimated space, and share encoder bitrate targets with preflight.
- **Evidence** Nine decoded video samples match the 24 fps summary. RangeTests checks both batch sizes. A 75-second soak completed 13 edit/save/reopen cycles on 180 clips including two exports.
- **Checks** planner 12 tests passed (0.1s), focused 29 tests passed (30.3s), full 151 tests passed (7.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, MomentTests, RangeTests
- **Files** Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/MomentTests.swift, tests/RangeTests.swift
- **Next** Verify the signed build from an empty library, switch back to the project and check the public source.

## 053 · Validate ClipShadows 1.5.0 build 6 · 2026-12-15 · PASS

- **Problem** Source version, packaging and user instructions must agree before replacing the installed build.
- **Change** Update the release notes and build number. Verify the README and bundled icon alongside permissions and identity.
- **Evidence** Compared compact windows and both sheets in both appearances. Optimized validation includes the full sample decode. Signing and launch results are tracked separately in the scorecard.
- **Checks** planner 12 tests passed (0.1s), focused 23 tests passed (8.2s), full 151 tests passed (6.7s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 151 tests passed (49.3s)
- **Regression** DeliveryTests, ExcerptTests, ReleaseTests
- **Files** Resources/Info.plist, tests/ReleaseTests.swift
- **Next** Repeat isolated and parallel exports with long GOP camera material before generalizing the measured savings.

## 054 · Avoid initializing an empty editing timeline · 2026-12-15 · PASS

- **Problem** Six alternating launches per version reproduced a 12 ms median gap. An empty store created a periodic player observer and the UI laid out five unused tracks.
- **Change** Defer the player and observer until a timeline exists. Keep starting actions, save status and progress available in a compact empty timeline.
- **Evidence** The empty launch test failed on the previous implementation and now passes, including first setup and repeat rebuild. Check alternating process launches again on the signed candidate.
- **Checks** planner 12 tests passed (0.1s), focused 32 tests passed (7.5s), full 152 tests passed (7.5s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, PlaybackDeliveryTests, StudioTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorPlayback.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/TimelineTools.swift, tests/PlaybackDeliveryTests.swift
- **Next** Verify spoken search navigation, empty project actions and non-color cues on the signed app.

## 055 · Give focused searches the selected result and recovery action · 2026-12-15 · PASS

- **Problem** After arrow browsing, accessibilityHelp on the focused search field was nil even as the visual cursor changed.
- **Change** Update the native field, coalesce VoiceOver announcements, add a named Mark Range action, expose marker timing and caption duration, respect transparency preferences and strengthen selection outlines.
- **Evidence** Focused hosted tests failed before the fix and now verify the second result, exact timecode and Recover Copy. Keep key focus and input composition intact.
- **Checks** planner 12 tests passed (0.1s), focused 27 tests passed (24.2s), full 152 tests passed (7.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, MomentTests, StudioTests
- **Files** Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/StudioSupport.swift, Sources/ClipShadows/TimelineView.swift, Sources/ClipShadows/ViewerPane.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift
- **Next** Check immediate export from a filtered result and guard stale selections.

## 056 · Review a matched range directly from search · 2026-12-15 · PASS

- **Problem** An editor had to leave search after marking and open a separate export command. A stale match must never fall back to a full movie.
- **Change** Route Command-E, the button and accessibility action through a validated selection. Keep Return and Command-R. Add an opt-in continuous stress workload.
- **Evidence** MomentTests confirms the exact span, stale next-marker rejection and busy export behavior. The hosted layout probe reached 1000 clips.
- **Checks** planner 12 tests passed (0.1s), focused 19 tests passed (6.4s), full 153 tests passed (7.5s), resources passed (0.0s), diff passed (0.0s), index passed (0.1s)
- **Regression** EnduranceTests, InterfaceTests, MomentTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, tests/EnduranceTests.swift, tests/InterfaceTests.swift, tests/MomentTests.swift
- **Next** Run repeated editing with no delay, launch the signed app and confirm keyboard routing in a real sheet.

## 057 · Verify 1.6.0 build 7 metadata and delivery · 2026-12-15 · PASS

- **Problem** Empty startup, spoken feedback and direct review need a single distribution check.
- **Change** Update the changelog and first-use instructions and validate the executable name alongside app identity and icon.
- **Evidence** All first three passes cleared their full debug suites. The signed comparison, launch results and opt-in stress evidence belong in the versioned review.
- **Checks** planner 12 tests passed (0.2s), focused 24 tests passed (22.5s), full 153 tests passed (7.8s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 153 tests passed (54.8s)
- **Regression** DeliveryTests, InterfaceTests, PlaybackDeliveryTests, ReleaseTests
- **Files** Resources/Info.plist, tests/ReleaseTests.swift
- **Next** Compare idle and contended startup, and repeat with a large returning library on a second Mac.

## 058 · Mark the clip under the playhead with X · 2026-12-15 · FAIL

- **Problem** After opening a project the first clip stays selected, so playing into shot 3 and pressing X marked shot 1.
- **Change** X now marks the clip under the playhead, preferring the selected clip and then the main video track as Split does, includes the incoming clip at a cut, highlights the marked clip and falls back to the selection only when no clip is under the playhead.
- **Evidence** The new RangeTests case failed five expectations with the old selection-based command, including shot 3 and the retimed shot, and now passes.
- **Checks** planner 12 tests passed (0.1s), focused 23 tests passed (6.4s), full 154 tests failed (6.6s)
- **Regression** ExcerptTests, RangeTests, ReleaseTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/ExcerptTests.swift, tests/RangeTests.swift, tests/WorkspaceTests.swift
- **Next** Check X during playback in the signed app and decide whether the captions page should mark the linked clip.

## 059 · Allow unreleased notes above the current build · 2026-12-15 · PASS

- **Problem** Pass 058 failed ReleaseTests because the changelog's first heading was Unreleased rather than the 1.6.0 build 7 release.
- **Change** ReleaseTests skips an Unreleased heading and still requires the first versioned heading to match Info.plist, so changes can be described before a version bump.
- **Evidence** The full suite failed two ReleaseTests expectations with the Unreleased heading and passes after the change.
- **Checks** planner 12 tests passed (0.1s), focused 14 tests passed (3.2s), full 154 tests passed (6.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** RangeTests, ReleaseTests
- **Files** Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/ExportRange.swift, Sources/ClipShadows/TimelineEditing.swift, Sources/ClipShadows/TimelineTools.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/ExcerptTests.swift, tests/RangeTests.swift, tests/ReleaseTests.swift, tests/WorkspaceTests.swift
- **Next** Rename the Unreleased heading when the next build is assigned.

## 060 · Match search words in any order · 2026-12-15 · PASS

- **Problem** Find in Timeline compared the whole typed phrase, so river fox found nothing for the caption The fox crossed the river.
- **Change** Split the folded query into words and require each in the same marker, clip name or caption, testing the longest first. Keep folding, cancellation checks and timeline order. Excerpts emphasize the phrase or else each word near the first match.
- **Evidence** The new MomentTests case failed seven expectations before the change. measureRepeatedLookup took 65-78 ms for 100 queries over 2000 rows before and 70-88 ms after in debug builds.
- **Checks** planner 12 tests passed (0.1s), focused 23 tests passed (9.8s), full 155 tests passed (6.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** MomentTests, TranscriptTests
- **Files** Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, tests/MomentTests.swift
- **Next** Consider ranking exact phrase matches above scattered words if long transcripts return too many results.

## 061 · Reopen Find in Timeline with the last query · 2026-12-15 · PASS

- **Problem** Each Find in Timeline sheet started empty, so returning to the same shot or caption meant retyping the query.
- **Change** Keep the last query per project in the editor for the session and pass it to the sheet. The native field selects it on focus, so typing replaces it as in Spotlight. Nothing is written to the project.
- **Evidence** The hosted InterfaceTests case failed five expectations before the change and now confirms the restored text, full selection, replacement by typing and an empty field for another project.
- **Checks** planner 12 tests passed (0.1s), focused 23 tests passed (7.2s), full 156 tests passed (8.0s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests, MomentTests
- **Files** Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/MomentSheets.swift, Sources/ClipShadows/Moments.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/InterfaceTests.swift
- **Next** Check the restored query with a person using VoiceOver and Full Keyboard Access.

## 062 · Run tests and the release check in continuous integration · 2026-12-15 · PASS

- **Problem** Nothing ran the suites or the warnings-as-errors release build outside a developer's Mac, so a push could break the build unnoticed.
- **Change** Add a GitHub Actions workflow on the xcode-27 image that selects Xcode 27.1, runs swift test and then pass.py check --release with an isolated test root and no secrets.
- **Evidence** The same commands pass locally with Xcode 27.1 and an isolated CS_TEST_ROOT. The workflow has not run on GitHub yet.
- **Checks** planner 12 tests passed (0.1s), focused 30 tests passed (11.6s), full 156 tests passed (9.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 156 tests passed (76.0s)
- **Regression** InterfaceTests, MomentTests, RangeTests, ReleaseTests
- **Next** Push the branch when the owner agrees and confirm the hosted run, especially window-hosted and hardware export tests.

## 063 · CI hangs name themselves and fail fast · 2026-12-16 · PASS

- **Problem** Hosted CI run 49809824110 hit the 45-minute job limit in Debug tests. Piped test output stopped at a 16 KB buffer boundary, so the log named tests that were merely running, and the test helper was left orphaned. The camera fixture also waited forever on footage longer than two seconds because it appended all picture before any sound.
- **Change** Tests run through scripts/ci-test.sh, which uses a pseudo-terminal so every line is flushed, and after five silent minutes lists unfinished tests, samples the test process and stops the whole process tree. Every suite has a 3-minute time limit. pass.py checks use the harness and stop the whole tree on timeout. The camera fixture feeds both tracks by readiness and fails after 30 seconds without progress.
- **Evidence** cameraFixtureInterleavesLongFootage exceeded its 60-second limit before the fixture change and passed in 2.9 s after. New HangTests failed before and passed after. A deliberately hung package was named, sampled and stopped in 32 s with no orphan. The exact hosted hang site is not visible in the old log.
- **Checks** planner 15 tests passed (6.5s), focused 36 tests passed (13.4s), full 157 tests passed (27.8s), resources passed (0.0s), diff passed (0.1s), index passed (0.0s)
- **Regression** CleanupTests, CompositionTests
- **Files** scripts/ci-test.sh, scripts/pass.py, scripts/test_pass.py, tests/ArrangementTests.swift, tests/AudioTests.swift, tests/AutosaveTests.swift, tests/CleanupTests.swift, tests/CompositionTests.swift, tests/DataProtectionTests.swift, tests/DeliveryTests.swift, tests/EnduranceTests.swift, tests/ExcerptTests.swift, tests/ExportTests.swift, tests/HistoryTests.swift, tests/ImportTests.swift, tests/InterfaceTests.swift, tests/LibraryTests.swift, tests/LocationTests.swift, tests/MediaFixtures.swift, tests/MomentTests.swift, tests/MotionTests.swift, tests/PackageTests.swift, tests/PlaybackDeliveryTests.swift, tests/ProjectBoundsTests.swift, tests/RangeTests.swift, tests/RecoveryTests.swift, tests/ReleaseTests.swift, tests/ReliabilityTests.swift, tests/RenderTests.swift, tests/RevisionTests.swift, tests/ScaleTests.swift, tests/StudioTests.swift, tests/SubtitleTests.swift, tests/TimeLimits.swift, tests/TimelineTests.swift, tests/TranscriptTests.swift, tests/WorkspaceTests.swift
- **Next** Rerun hosted CI. A stall now names the test and prints its stack.

## 064 · Stalled exports end, and Cancel works while waiting · 2026-12-16 · PASS

- **Problem** Once, a one-second export at the end of an 11-hour, 26,666-clip timeline waited forever inside copyNextSampleBuffer with every reader thread idle. Cancel only flagged the task, and the two-minute stall check sat in the same blocked loop, so nothing could end it short of quitting.
- **Change** A watchdog task and the cancellation handler cancel the reader from outside, which releases the blocked call. The loop then reports the stall or the cancellation and the hidden partial movie is removed. Tests can hold compositor requests for a registered caption to reproduce a reader that never delivers.
- **Evidence** stalledReaderEndsByWatchdogOrCancel hung with the original exporter until the harness stopped it after 70 silent seconds, with the same stack as the original stall. With the change both cases pass in 3.6 s and leave nothing behind. 54 export-related tests passed. The stall did not recur in a 20,000-clip rerun or nine deep-timeline probes up to 11.1 hours.
- **Checks** planner 15 tests passed (6.8s), focused 29 tests passed (27.8s), full 163 tests passed (16.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/VideoCompositor.swift, tests/ExportTests.swift
- **Next** Find what stops the reader. If the stress test stalls again, keep the project with CS_STRESS_KEEP and shrink it with replayExport.

## 065 · Crashes and full disks leave no partial or stray project files · 2026-12-16 · PASS

- **Problem** Killing the app during a save left the hidden temporary copy beside the project for good (6 of 24 SIGKILL trials). Creating a project (New, Save a Copy, package import) wrote in place, so a full disk left a 0-byte file listed as Unreadable project, and a crash during the write could leave a truncated one.
- **Change** Create writes a hidden sibling and publishes it with an exclusive rename, removing it on failure. Launch cleanup removes temporary copies of project files and the launch pointer once they are an hour old, and leaves recent ones, links and other names alone.
- **Evidence** launchRemovesSaveLeftoversFromACrash failed before (nothing removed). fullDiskCopyLeavesNoPartialProject on a real 4 MB volume failed before with an unreadable project and passes after. Leftovers from the real crash trials, aged past an hour, were removed and every project reopened. Six kills during repeated copies all reopened valid projects.
- **Checks** planner 15 tests passed (6.4s), focused 18 tests passed (22.5s), full 166 tests passed (13.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** CleanupTests, LibraryTests, RecoveryTests, ReliabilityTests
- **Files** Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ProjectLibrary.swift, tests/LibraryTests.swift, tests/RecoveryTests.swift, tests/ReliabilityTests.swift
- **Next** Repeat the copy-mode kill trials until one lands inside a write.

## 066 · Open large timelines without a quadratic menu check · 2026-12-16 · PASS

- **Problem** Every clip's context menu asked neighbor(of:) whether Move Earlier and Move Later apply, scanning the whole timeline per clip. Opening 5,000 clips spent 15-19 s in layout in the optimized build, a quarter of it in that check.
- **Change** The lanes compute each track's earliest and latest start once and pass the two flags to each clip. neighbor(of:) still runs when the command is chosen.
- **Evidence** Alternating optimized layout probes at 5,000 clips: first layout 18.67, 19.21, 15.24 s before and 5.60, 6.30, 5.24 s after. Seek plus layout median 311-328 ms before, 246-299 ms after (within noise). startBoundsAgreeWithNeighbors checks the flags against neighbor(of:) on random tracks.
- **Checks** planner 15 tests passed (6.3s), focused 36 tests passed (13.3s), full 167 tests passed (8.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ArrangementTests, InterfaceTests, TimelineTests
- **Files** Sources/ClipShadows/ClipArrangement.swift, Sources/ClipShadows/TimelineView.swift, tests/TimelineTests.swift
- **Next** Seeks still cost about 300 ms at 5,000 clips in SwiftUI updates across sub-pixel clip views. Draw dense lanes without a view per clip.

## 067 · Inspector controls line up with their rows · 2026-12-16 · PASS

- **Problem** At the minimum window width the Transition menu and the Keyframe and Framing segmented controls sat centered in the inspector, away from the label column the sliders use. The caption Style menu used the same layout.
- **Change** Menus and segmented controls share the 66-point label column of the slider rows, and inspector sections align leading. Each picker keeps its own title for VoiceOver.
- **Evidence** Offscreen renders at 1040 x 620 and the standard size, light and dark, show Transition, Keyframe and Framing aligned with Duration, Length and Scale. The caption inspector is not in the render set. InterfaceTests passed (13 tests).
- **Checks** planner 15 tests passed (6.6s), focused 36 tests passed (15.3s), full 167 tests passed (10.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** InterfaceTests
- **Files** Sources/ClipShadows/InspectorPane.swift
- **Next** A person checks the caption inspector and the VoiceOver reading order.

## 068 · Probe long timelines, crashes, relinking and endurance up to eight hours · 2026-12-16 · PASS

- **Problem** Nothing exercised timelines beyond about a thousand clips, a kill during save, export or project copy, a relink of thousands of shots, or an endurance run longer than an hour. The soak's time limit was fixed at 70 minutes and its sampling lived outside the repository.
- **Change** Opt-in StressTests (with the probes from 7c25b54) relink every shot of a long timeline after moving its source, keep the edited project with CS_STRESS_KEEP and replay its export with replayExport, write sparse long fixtures, and kill a child while it copies projects. EnduranceTests takes CS_SOAK_SECONDS up to 28,800 with a time limit that follows it. scripts/soak.sh runs the soak at nice 10, samples memory, footprint, CPU time and load, and prints the footprint slope.
- **Evidence** 26,666 clips over 11.1 h: offline export refused in 0.037 s, one relink of 20,000 shots in 0.050 s, relinked export and reopen passed, peak footprint 771 MiB. 5,000-clip run passed in 8.5 s. Six copy-mode kills left 0 unreadable projects. Endurance at nice 10: 30 min of 288 cycles and 1 h of 583 cycles passed, footprint median 29.5 and 29.8 MiB, slope -3.1 and -3.4 MiB/h, 0.68 and 0.56 percent of one core, under shared load with median 21 and 15.
- **Checks** planner 15 tests passed (6.4s), focused 13 tests passed (7.2s), full 168 tests passed (11.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 168 tests passed (57.8s)
- **Regression** EnduranceTests, ReleaseTests, StressTests
- **Files** scripts/soak.sh, tests/EnduranceTests.swift, tests/StressTests.swift
- **Next** Run scripts/soak.sh 28800 on an idle Mac, and repeat the 20,000-clip stress run until the export stall recurs with CS_STRESS_KEEP set.

## 069 · Blocking reads leave the cooperative pool · 2026-12-16 · PASS

- **Problem** Hosted CI run 49882418172 stopped after 300 silent seconds in Debug tests. AVFoundation's readers need a free Swift cooperative thread to deliver a buffer, and the runner has three. Two audio scans and one export each blocked one inside copyNextSampleBuffer, so nothing could advance, and the export watchdog and the test time limits, being tasks, never ran. The timeline starts one waveform scan per source it draws, so the app could stall the same way.
- **Change** SampleReads performs each blocking copyNextSampleBuffer on a serial dispatch queue and resumes the waiting task, so no cooperative thread waits on AVFoundation. ReaderWatch replaces the task-based ReaderStall with a dispatch timer that cancels a stalled or cancelled reader even when the pool is full, and audio scans gain the same two-minute guard. Test readers use SampleReads. PoolTests park all but three cooperative threads, run one more reader than that, and pass only if the work finishes while the threads stay parked. CS_POOL_THREADS limits the pool for a whole run. Serializing suites was rejected because the app can reach the same hang.
- **Evidence** Hosted stack: three cooperative threads, two in AudioAnalysis.scan and one in HardwareExporter.render, all in copyNextSampleBuffer. On a 12-core Mac a reader on a plain thread got no buffer for 13 s while every cooperative thread was blocked; 12 concurrent scans, or 12 waveforms through MediaPreviews, hung while 11 finished in 0.07 s; the full suite with CS_POOL_THREADS=3 hung with the hosted stack. Before the fix all 4 PoolTests failed after 120-124 s. After: PoolTests pass in 0.01-2.3 s, the full suite passed 172 tests with the default pool twice and with CS_POOL_THREADS=3 and 1, 12 and 48 waveforms took 0.07 and 0.11 s, Thread and Address Sanitizer passed 172 with no reports, and optimized scan and export times did not change.
- **Checks** planner 15 tests passed (7.4s), focused 37 tests passed (66.5s), full 172 tests passed (68.3s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 172 tests passed (117.2s)
- **Regression** AudioTests, ExportTests, PoolTests, RangeTests
- **Files** Sources/ClipShadows/AudioAnalysis.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/SampleReads.swift, tests/DeliveryTests.swift, tests/Fixtures.swift, tests/MediaFixtures.swift, tests/PoolTests.swift, tests/RangeTests.swift, tests/StressTests.swift
- **Next** Push and read the next hosted CI log. If it passes, consider capping concurrent waveform scans for timelines with hundreds of sources.

## 070 · Prepare ClipShadows 1.7.0 build 8 · 2026-12-16 · PASS

- **Problem** The last GitHub release is 1.3.0 build 4. Builds 1.4.0 to 1.6.0 and the Unreleased notes since 1.6.0 were never published, and the README still pointed to the 1.3.0 download.
- **Change** Info.plist names 1.7.0 build 8. The Unreleased notes become the 1.7.0 section, which states that it includes the unpublished 1.4.0 to 1.6.0 builds, and an empty Unreleased heading stays. The README gives the 1.7.0 download, checksum and Gatekeeper steps for this development-signed, unnotarized build, summarizes what changed since 1.3.0 and links the Crucible review.
- **Evidence** ReleaseTests checks the plist version and build against the first versioned changelog heading and the README. Before recording, scripts/ci-test.sh passed 172 tests in 34 suites in debug, and again with CS_POOL_THREADS=3.
- **Checks** planner 15 tests passed (6.4s), focused 21 tests passed (8.2s), full 172 tests passed (8.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 172 tests passed (44.8s)
- **Regression** DeliveryTests, ReleaseTests
- **Files** Resources/Info.plist
- **Next** Push, confirm that the hosted CI run finishes, then sign with Developer ID and notarize.

## 071 · Replace staged app without a missing output interval · 2026-12-16 · PASS

- **Problem** Interrupted two-step moves could leave the build output absent.
- **Change** Use exclusive rename or atomic swap after checking bundle identity.
- **Evidence** Missing helper failed the focused test. A synthetic interruption left the old path absent between moves.
- **Checks** planner 15 tests passed (6.3s), focused 22 tests passed (12.2s), full 176 tests passed (10.2s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 176 tests passed (52.7s)
- **Regression** ReleaseTests
- **Files** Resources/Info.plist, scripts/build-app.sh, scripts/promote.swift, tests/ReleaseTests.swift
- **Next** Test distribution with Developer ID and notarization.

## 072 · Preserve the prior app when the staged executable is invalid · 2026-12-17 · PASS

- **Problem** A matching property list alone was accepted for replacement.
- **Change** Validate the executable before replacing the bundle.
- **Evidence** The original helper swapped a metadata-only stage into place. Invalid stages now leave the existing fixture intact.
- **Checks** planner 15 tests passed (6.3s), focused 2 tests passed (13.2s), full 176 tests passed (30.4s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s)
- **Regression** ReleaseTests
- **Files** scripts/promote.swift
- **Next** Exercise a downloaded app upgrade in a clean account.

## 073 · Protect existing movies from incomplete staged exports · 2026-12-17 · FAIL

- **Problem** A zero-byte file or directory could replace a prior movie at commit.
- **Change** Recheck that the staged file is regular, nonempty and not a symlink before committing.
- **Evidence** Five failed expectations or errors across three invalid stages before the change. Added start and midpoint cancellation to late-stage coverage.
- **Checks** planner 15 tests passed (6.4s), focused 24 tests failed (28.0s)
- **Regression** CleanupTests, ExportTests, RangeTests, ReleaseTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Measure destination changes between validation and atomic replacement on removable volumes.

## 074 · Verify build 11 export integrity and release metadata · 2026-12-17 · PASS

- **Problem** The new guard passed but the release test caught two stale build references.
- **Change** Match the README and changelog to build 11 and keep the incomplete staging guard.
- **Evidence** All three staging regressions passed after the change. Repeat the cancellation matrix and full release decode.
- **Checks** planner 15 tests passed (6.4s), focused 24 tests passed (10.2s), full 177 tests passed (34.7s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 177 tests passed (76.2s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Check finalization under concurrent destination edits on removable volumes.

## 075 · Verify the end of a movie before replacing an export · 2026-12-17 · PASS

- **Problem** A nonempty MP4 header passed the file commit guard.
- **Change** Require movie verification, decode near the video end and compare the staged file identity at commit.
- **Evidence** The header-only regression initially failed two assertions. Test malformed media, same-size file replacement, cancellation and output codecs.
- **Checks** planner 15 tests passed (6.4s), focused 24 tests passed (17.2s), full 179 tests passed (32.6s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 179 tests passed (80.9s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Exercise a removable drive disconnection during final validation.

## 076 · Verify subtitle contents before replacement · 2026-12-17 · FAIL

- **Problem** A swapped SRT or VTT passed the nonempty staging check and replaced the original.
- **Change** Compare staged bytes to serialized cues, then recheck file identity before committing.
- **Evidence** The original test failed four checks. Cover identical-size substitutions and correct retries for both formats.
- **Checks** planner 15 tests passed (6.3s), focused 25 tests passed (20.3s), full failed (9.1s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Disconnect an external test volume during validation and verify relink and cleanup.

## 077 · Separate screenshot rendering from subtitle validation · 2026-12-17 · PASS

- **Problem** A swapped SRT or VTT passed the nonempty staging check and replaced the original.
- **Change** Compare staged bytes to serialized cues, then recheck file identity before committing.
- **Evidence** The first full run exited with signal 11 during interface testing. Standalone rendering passed in 22.197 seconds. Cover identical-size substitutions and correct retries for both formats.
- **Checks** planner 15 tests passed (6.4s), focused 25 tests passed (8.1s), full 180 tests passed (9.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 180 tests passed (56.0s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Disconnect an external test volume during validation and verify relink and cleanup.

## 078 · Verify the export folder identity at publication · 2026-12-17 · PASS

- **Problem** A detached folder replaced at the same path accepted the export.
- **Change** Remember the original folder device and inode and check both before publication.
- **Evidence** Three checks failed on the previous implementation. The new test refuses the replacement and permits a retry after the original returns.
- **Checks** planner 15 tests passed (6.3s), focused 26 tests passed (28.4s), full 181 tests passed (10.1s), resources passed (0.0s), diff passed (0.1s), index passed (0.0s), release 181 tests passed (55.9s)
- **Regression** CleanupTests, ExportTests, RangeTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Exercise a physical disconnect while the encoder still has an open handle.

## 079 · Verify the replaced file after an atomic swap · 2026-12-17 · FAIL

- **Problem** A destination renamed and recreated after the final check was overwritten by the export
- **Change** Publish with an exclusive rename or an atomic swap, verify the swapped-out file is the confirmed earlier export and swap back otherwise
- **Evidence** Three checks failed on the previous implementation. The newer file now survives and the staged export remains for a retry.
- **Checks** planner 15 tests passed (6.3s), focused 31 tests passed (60.8s), full 186 tests failed (99.2s)
- **Regression** ExportTests, ReleaseTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Close the same window on exFAT and HFS+ volumes, which cannot swap names atomically.

## 080 · Update release notes for build 15 · 2026-12-17 · PASS

- **Problem** Pass 079 stopped because the README and changelog still named build 14
- **Change** Name build 15 in the README and changelog alongside the atomic publication change
- **Evidence** ReleaseTests failed two checks in pass 079. The export changes from that pass are unchanged apart from one error message.
- **Checks** planner 15 tests passed (6.3s), focused 28 tests passed (93.4s), full 186 tests passed (93.6s), resources passed (0.0s), diff passed (0.2s), index passed (0.1s), release 186 tests passed (95.4s)
- **Regression** ExportTests, ReleaseTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Close the same window on exFAT and HFS+ volumes, which cannot swap names atomically.

## 081 · Keep earlier exports on volumes without atomic swap · 2026-12-17 · FAIL

- **Problem** Unverified replacement was allowed without swap support
- **Change** Require a new file name on these volumes
- **Evidence** Two assertions failed under forced unsupported swap
- **Checks** planner 15 tests passed (6.3s), focused 29 tests failed (13.2s)
- **Regression** ExportTests, ReleaseTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Test a physical drive during export and failed rollback

## 082 · Verify build 16 and preserve exports on unsupported volumes · 2026-12-17 · PASS

- **Problem** The version in the release guide still named build 15
- **Change** Synchronize the guide and rerun replacement coverage
- **Evidence** ReleaseTests caught the stale build and the simulated volume regression now passes
- **Checks** planner 15 tests passed (6.3s), focused 29 tests passed (11.2s), full 187 tests passed (34.5s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 187 tests passed (106.1s)
- **Regression** ExportTests, ReleaseTests
- **Files** Resources/Info.plist, Sources/ClipShadows/HardwareExporter.swift, tests/ExportTests.swift
- **Next** Test a physical drive during export and failed rollback

## 083 · Keep displaced files and remember export choices · 2026-12-17 · PASS

- **Problem** Cleanup deleted another app's file after an interrupted restore; every export reset its format
- **Change** Retain or rename the displaced file and release its ledger record; start the Export sheet from the last choices
- **Evidence** Three assertions failed under a locked restore and one after detaching an APFS image; returning export took 9 steps
- **Checks** planner 15 tests passed (6.6s), focused 32 tests passed (8.1s), full 191 tests passed (9.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 191 tests passed (51.6s)
- **Regression** DataProtectionTests, ExportTests, WorkflowTests
- **Files** Resources/Info.plist, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/HardwareExporter.swift, Sources/ClipShadows/StagingLedger.swift, Sources/ClipShadows/WorkspaceSheets.swift, tests/ExportTests.swift, tests/WorkflowTests.swift
- **Next** Time the five jobs by AX in an isolated app copy

## 084 · Restore the last movie delivery after project reopening · 2026-12-17 · PASS

- **Problem** Reopening lost the movie and subtitle shortcuts, and cancelling the next export cleared the last result.
- **Change** Remember the most recent finished batch per project locally, validate identity on request and allow clearing in Library settings.
- **Evidence** A real MP4 export with an SRT sidecar failed both new checks before the change. The relaunch and cancellation now pass. Replacements and symbolic links are excluded. Inspected minimum-width and settings renders in light and dark.
- **Checks** planner 15 tests passed (6.3s), focused 23 tests passed (9.2s), full 193 tests passed (10.1s), resources passed (0.0s), diff passed (0.0s), index passed (0.0s), release 193 tests passed (34.7s)
- **Regression** ExportHistoryTests, InterfaceTests, PlaybackDeliveryTests, WorkflowTests
- **Files** Resources/Info.plist, Sources/ClipShadows/ClipShadowsApp.swift, Sources/ClipShadows/EditorCommands.swift, Sources/ClipShadows/EditorExport.swift, Sources/ClipShadows/EditorPackage.swift, Sources/ClipShadows/EditorStore.swift, Sources/ClipShadows/ExportReceipt.swift, Sources/ClipShadows/TimelineTools.swift, tests/ExportHistoryTests.swift, tests/InterfaceTests.swift, tests/PlaybackDeliveryTests.swift
- **Next** Repeat on removable storage after unplug and remount. Check with VoiceOver.
