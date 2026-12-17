<p align="center">
  <img src="Resources/AppIcon_1024.png" width="92" height="92" alt="ClipShadows app icon">
</p>

# ClipShadows

**1.7.1 build 18** · [Round 13 comparison and tests](.ai-learning/CRUCIBLE_2026-12-17_R13.md). Certification remains blocked. Existing downloads are unchanged.

A native video editor for macOS 15 and later. Cut a sequence, mix voice and music, animate a picture-in-picture shot and edit captions in one Mac window. The app uses SwiftUI, AppKit, AVFoundation, Core Image and Speech. Projects stay on your Mac.

![ClipShadows editing the Blue Valley shot from Alpine Light in dark mode](docs/screenshots/editor.png)

*The 1.2 editor with a four-second range selected. This content-area capture uses a frame from the sample composition in place of the hardware video layer. [Compare the compact workspace in both appearances](docs/StudioReview.md).*

The source tree contains **1.7.1 build 18**. See the [Crucible Round 2 release review](.ai-learning/CRUCIBLE_2026-12-16_R2.md) (and [Round 1](.ai-learning/CRUCIBLE_2026-12-16.md)) for reliability, performance and release-build checks, and the [startup and accessibility review](.ai-learning/1.6-ProductExcellence.md) for earlier measurements.

[Download · ClipShadows 1.7.1 for Apple silicon](https://github.com/ShadowfetchStudio/clipshadows/releases/tag/v1.7.1) · [Release notes](CHANGELOG.md) · [Keyboard shortcuts](#keyboard-shortcuts)

## What’s new in 1.7.1

- **Much faster dense timelines**: Zoomed-out lanes with over 120 visible clips or captions now render in a single `Canvas` with O(1) lane-state diffing — opening 5,000 clips drops from 3.50 s to 0.52 s and seeking drops from 171.4 ms to 22.5 ms median.
- **Safer edits and background I/O**: Linked-caption shifts stay valid after ripple deletes, waveform scans are capped at 4 concurrent readers with cancellation-safe deduplication, `AVAssetReader.startReading()` runs off the cooperative pool, and `BackgroundMovie` recovers if its temp file is removed.
- **Accessibility and shortcut polish**: Eliminated VoiceOver double-announcements on inspector sliders, added accessibility labels to caption time fields and Silence Review, fixed Silence Review grammar, and completed the shortcut sheet.

The [release notes](CHANGELOG.md) list every change.

## Download and install

The download requires macOS 15 or later on a Mac with Apple silicon.

1. From the [1.7.1 release](https://github.com/ShadowfetchStudio/clipshadows/releases/tag/v1.7.1), save `ClipShadows-1.7.1.zip` and `SHA256SUMS` in the same folder.
2. In Terminal, run `shasum -a 256 -c SHA256SUMS` in that folder. It should print `ClipShadows-1.7.1.zip: OK`.
3. Double-click the ZIP and move **ClipShadows** to your Applications folder.

The app is signed for development (Apple Development, team MJ53Q33F9P) and is **not notarized** by Apple, so Gatekeeper may block it on other Macs. To open it anyway, Control-click the app and choose **Open**. If macOS still refuses, as macOS 15 and later usually do, try to open it once, then go to **System Settings → Privacy & Security**, click **Open Anyway** beside the message about ClipShadows and confirm. Only do this for a ZIP whose checksum matched. You can also build the app from source, as described below.

On first launch the window offers **Import Media…** and **Try a Sample**. Drop files anywhere in the window to import them. Speech recognition is requested only when you first choose **Transcribe Clip**.

## Build and run

Use a Mac with Swift 6 and the macOS 15 SDK or newer. There are no third-party package dependencies.

```sh
git clone https://github.com/ShadowfetchStudio/clipshadows.git
cd clipshadows
swift test
CODESIGN_IDENTITY=- ./scripts/build-app.sh release
open dist/ClipShadows.app
```

The command builds an ad-hoc signed copy for local use. The public release includes the source and an Apple Development signed ZIP. The ZIP has no Apple notarization.

### Install into Applications

```sh
./scripts/install.sh            # build Release, sign, verify and install /Applications/ClipShadows.app
INSTALL_DIR=~/Desktop/Test ./scripts/install.sh   # install somewhere else
```

The installer looks for the configured team’s Apple Development identity. It falls back to ad hoc signing if the identity is unavailable. Set `CODESIGN_IDENTITY` to choose your own signing identity. It assembles the new copy under a hidden name in the same folder and swaps it in, keeping the previous copy until the swap succeeds, so a Dock icon keeps working after updates. It refuses to replace a copy that is running unless you pass `--force`. It never touches your projects or settings. The old application is removed after signature verification. Set `KEEP_ROLLBACK=1` to retain it temporarily for a manual launch check. To install an existing build of the same revision, set `INSTALL_BUNDLE` to the full path of a trusted, signed app. Verify its origin and digest first. Local signature validity alone cannot identify the publisher.

## Try the editor

1. Choose **Try a Sample** in an empty project. Press **Space** to play the 12-second sequence.
2. Click the middle shot, press **⌘B** to split it at the playhead and **⌘Z** to undo.
3. Control-click a photo in Media and choose **Add Picture in Picture at Playhead**. Use **Transform** in the inspector to place it. Turn on **Animate** to adjust the start and end frames.
4. Open **Color** to apply a look to the selected picture or the entire timeline. Open **Captions** to edit a line or find and replace text.
5. Move the playhead into a shot and press **X** to mark it, or press **I** and **O** to mark your own range. Press **⌘E** to export the selection or the entire project.

In **Captions**, Delete affects the selected caption. Clip commands are disabled until you select a clip or return to **Edit**. Transcribe uses the source of a linked caption or the previously selected clip if it has sound. Check the source name in the transcription sheet before starting.

Use **View → Workspace Size** for Compact or Standard. The timeline spans the window, even with the library and inspector open. Hide any of the three panes for a larger viewer. The sliders menu beside Snapping controls thumbnails and waveforms separately. Press **⌘F** to search the current pane and Escape to clear it. Appearance follows macOS by default and can be changed in Settings.

## Save a moment without stopping playback

Press **M** for an instant marker, or **⇧M** to name the current frame. The time stays fixed while you type. Using ⇧M on an existing marker renames it. The arrow beside Marker offers the same commands.

Use **⇧⌘F** from any editing page to find a marker, clip name or caption in the current timeline. Type part of a name or words from a caption in any order, use ↑ and ↓, then press Return or click a result to pause on that frame. Choose **Mark Range** (⌘R) or secondary-click a result to set both export marks. Clips and captions use their own duration. A marker extends to the next marker, even one hidden by the filter, or to the end. To go straight from a result to export settings, choose **Export…** (⌘E) while the search is still open. Review the range before saving. While browsing, the search field provides the current result, position and timing to assistive technology. Escape closes the search without seeking. Your current selection stays in place. Reopening the search shows your last query for that project, already selected, so you can repeat it or type over it. Long captions show the matching words in context. Indexing runs in the background while you type. Use **⌘F** for the existing sidebar search, including unused media.

[Workflow assessment and verification](docs/ProductExcellence.md)

## Editing tools

| Area | What you can do |
| --- | --- |
| Media | Drop movies, audio and stills into the window. Search media, relink missing files or append a video’s audio alone. |
| Timeline | Trim edges, reorder adjacent shots, split, retime from 0.25× to 4×, close track gaps and snap to edits, markers or the playhead. Adjust photo duration in seconds or by the frame. |
| Picture | Combine two video lanes. Choose Fit or Fill, animate scale, position, rotation and opacity, and add dissolves, fades and zoom transitions. |
| Color | Start from seven looks and adjust exposure, contrast, shadows, highlights, temperature, tint, saturation, vibrance, sharpness and vignette. Bypass adjustments to compare. |
| Sound | Inspect waveforms, detach sound, mix Voice and Music, adjust fades and review silence cuts before applying them. |
| Captions | Type captions, import or export plain-text SRT and WebVTT, or request on-device transcription. Generated text follows its source through edits. Manual and imported cues keep their timeline positions. |
| Playback | Play, step frames, shuttle backward and forward at up to 8× with J, K and L, scrub the ruler and pinch to zoom. |
| Delivery | Export H.264 or HEVC MP4, or Apple ProRes 422 HQ MOV. Choose landscape, vertical, portrait or square at 24, 30 or 60 fps. Paired export creates a 4K landscape movie and an HD vertical movie. Every movie has a stereo track, silent when the edit has no sound. Marked ranges snap to whole frames of the export rate. The Export sheet opens with the format, output and caption choices of your last export. Canvas and frame rate follow the project. |

Choose **File → Show Last Export in Finder** or **Show in Finder** in the timeline status bar. Reopening a project restores its latest movie delivery, including paired outputs and any accompanying subtitle file. If a file moved, changed or became unavailable, ClipShadows reports that and reveals only the unchanged files. A failed or cancelled attempt with no finished outputs keeps the previous shortcut. Standalone subtitles and project packages have session-only shortcuts.

**Settings → Library → Remember latest movie exports** is on by default. ClipShadows keeps paths and file metadata in local preferences for up to 20 projects. Turning it off clears those saved shortcuts without removing any exports. Project packages exclude this history.

Press **⌘.** to cancel an export. The app estimates free space before starting and shows time remaining as encoding progresses. A launch sweep retries cleanup of registered work files after interruption. An unavailable or replaced drive can prevent cleanup. It never scans your export folders for other files. If another app saves over an export's name while ClipShadows is replacing it and the earlier name cannot be restored, the new export keeps the name and the other file is kept beside it as “name (previous)”.

Playback and export share a Rec. 709 compositor. The 720p and 1080p preview settings affect the viewer only. Viewer guides never appear in the movie. Check the crop when changing aspect ratios. You can burn captions into the movie, save an SRT alongside it, or export SRT and WebVTT separately. Range exports shift subtitle times to the start of the excerpt.

## Keyboard shortcuts

| Action | Keys |
| --- | --- |
| Play or pause · Step one frame | Space · ← or → |
| Play backward · Stop · Play forward (press again for 2×, 4×, 8×) | J · K · L |
| Go to start or end | ⌘← or ⌘→ |
| New project · Open project · Save | ⌘N · ⌘O · ⌘S |
| Import media · Import subtitles | ⌘I · ⇧⌘I |
| Export movie · Cancel export | ⌘E · ⌘. |
| Split · Trim start or end | ⌘B · ⌥[ or ⌥] |
| Move earlier or later · Duplicate | ⌥⌘← or ⌥⌘→ · ⌘D |
| Delete leaving a gap · Ripple delete | Delete · ⌘Delete |
| Add marker · Jump between markers | M · ⌥← or ⌥→ |
| Toggle snapping · Zoom in or out · Zoom to fit | N · ⌘= or ⌘− (or pinch) · ⇧Z |
| Add caption · Switch workspaces | ⌘T · ⌘1, ⌘2, ⌘3 |
| Mark range · Mark clip under playhead · Clear range | I then O · X · ⌥X |
| Name marker at playhead · Find in timeline | ⇧M · ⇧⌘F |
| Find in the sidebar | ⌘F |
| Show or hide library · Inspector · Timeline | ⌥⌘1 · ⌥⌘2 · ⌥⌘3 |
| Undo · Redo · Settings · Keyboard help | ⌘Z · ⇧⌘Z · ⌘, · ⌘/ |

## Projects and privacy

- **Save and recover.** Edits autosave. Press **⌘O** and search by title. Use the arrow keys and Return. When the primary file is missing or damaged, look for **Previous save** and choose **Recover Copy**. A valid earlier revision opens under a new identity. The original files stay untouched. **Save a Copy** makes an independent edit using the same library media.
- **Move one project.** Choose **File → Save Project Package**. The `.clipshadows` package includes the timeline, captions and **complete source files** used by the edit, including footage outside the cuts. Unused library items stay behind. Drop the package onto ClipShadows or use **File → Open Project Package** to import a fresh copy. Use Export Movie when recipients should see only the finished cut.
- **Check save status.** Edits autosave in the background after a short pause. If the status bar shows Unsaved changes, use Retry Save or Save a Copy. If another copy is saving the same project, retry after it finishes. Use Save a Copy if the on-disk version changed. For predictable results, work in one editor at a time.
- **Library location.** Imported media are copied into `~/Library/Application Support/ClipShadows/ClipData` by default. Back up the entire folder. Set `CLIPSHADOWS_ROOT` to change its parent. Builds in `dist/` also recognize an existing project-root `ClipData/project.json` from earlier versions.
- **Transcribe locally.** Speech recognition requires permission and a language supported on the device. The app requires on-device recognition. If unavailable, use typed captions or a subtitle file. Subtitle interchange carries timing and plain text. Keep a project package to preserve styles and animation.

## Development and verification

Read the [workflow comparison](docs/Comparison.md), [pass log](docs/Passes.md) and [contributor workflow](AGENTS.md). Each pass records the observed problem, change, evidence, checks, regression suites and next task. The local planner uses that history to recommend checks for files you intend to edit. The app collects no usage data for this process.

```sh
python3 scripts/pass.py plan --file Sources/ClipShadows/RenderEngine.swift
python3 scripts/pass.py check --release
```

`pass.py` and continuous integration run `swift test` through `scripts/ci-test.sh`. Each suite has a time limit (`CS_TEST_MINUTES`, default 3). When a run exceeds `CS_TEST_TIMEOUT` seconds or prints nothing for `CS_STALL_SECONDS`, the script names the tests that never finished, samples the test process and stops it. Set `CS_POOL_THREADS=3` to leave only three Swift cooperative threads for the whole run, as on a hosted runner; `PoolTests` checks that exports, waveforms and silence detection still finish.

The optimized tests decode every frame of the practice movie. To keep the rendered MP4, a poster frame, SRT and WebVTT subtitles and the editable project package, choose an unused output folder.

```sh
CLIPSHADOWS_PROOF_DIR="$PWD/dist/Sample" swift test -c release --filter DeliveryTests
```

### Optional checks

Run these separately with generated media and fresh directories. The endurance test requires a new empty log file. `scripts/soak.sh SECONDS` runs it for up to eight hours in an optimized build, samples memory and CPU, and prints the footprint slope.

```sh
proof=$(mktemp -d)
CLIPSHADOWS_SCREENSHOT_DIR="$proof/screens" swift test --filter renderReviewScreenshots
CS_LAYOUT_PROBE=1 swift test -c release --filter editingWhileFitted
touch "$proof/cycles.csv"
CS_SOAK_SECONDS=3600 CS_SOAK_LOG="$proof/cycles.csv" swift test -c release --filter EnduranceTests
bash scripts/test-install.sh
CS_STRESS=1 CS_STRESS_CLIPS=20000 swift test --filter StressTests
```

The stress suite is off by default. With `CS_STRESS_CLIPS=20000` it builds an 11-hour project of 26,666 clips and checks saving, rapid edits with Undo and Redo, X, Find, an export decoded near the end, and missing and relinked media. [StressTests](tests/StressTests.swift) describes its other probes.

The opt-in `CLIPSHADOWS_DISK_TESTS=1 swift test --filter ReliabilityTests` checks mount a temporary 4 MB disk image with `hdiutil` or, where that is refused, `diskutil image`. Keep them off if the host cannot mount images.

## License

ClipShadows is free and open source, released under the [MIT License](LICENSE).

## Continuous quality review

[Testing history and next experiments](.ai-learning/LEARNING_LOOP.md) · [Round 12 findings](.ai-learning/CRUCIBLE_2026-12-17_R12.md). Run `python3 -B .ai-learning/loop.py` to review open risks before contributing.
