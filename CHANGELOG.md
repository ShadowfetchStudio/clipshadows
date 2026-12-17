# Changelog

## Unreleased

## 1.7.1 · Build 18 — 2026-12-17 (source candidate)

File → Show Last Export in Finder now finds a project's most recent movie delivery after relaunch, including its paired movie and subtitle file. A cancelled attempt with no completed files preserves the previous shortcut. Settings → Library lets you clear and disable local path history.

## 1.7.1 · Build 17 — 2026-12-17 (source candidate)

If another app takes an export's name while ClipShadows replaces it and the earlier file cannot be put back, the other file is kept beside the export as “name (previous)” instead of being removed with the work files. The Export sheet opens with the format, output and caption choices of the last export. [Round 12 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R12.md).

## 1.7.1 · Build 16 — 2026-12-17 (source candidate)

When a volume cannot swap files atomically, ClipShadows asks for a new export name and leaves the existing export intact. [Round 11 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R11.md).

## 1.7.1 · Build 15 — 2026-12-17 (source candidate)

On APFS, ClipShadows publishes an export in one atomic step and confirms that the file it replaced was the earlier export. If another file took that name during saving, it goes back and the export stops. [Round 10 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R10.md).

## 1.7.1 · Build 14 — 2026-12-17 (source candidate)

ClipShadows verifies the destination folder before publishing a movie or subtitles. If the path now points to another folder, the export stops and tells you how to retry. [Round 9 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R9.md).

## 1.7.1 · Build 13 — 2026-12-17 (source candidate)

Both SRT and WebVTT exports compare the bytes on disk with the serialized captions before replacing a file. [Round 8 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R8.md).

Repeated project tests checked reopen, relink, export refusal and decoded tail frames across 13,333 clips. [Round 5 results and open checks](.ai-learning/CRUCIBLE_2026-12-16_R5.md).

Added a [continuous review](.ai-learning/LEARNING_LOOP.md) with measured baselines, five prioritized experiments and automated checks for missing evidence and stale updates.

The release regression exercises five additional invalid staging cases. Incomplete staged apps are rejected before replacement. [Verification](.ai-learning/CRUCIBLE_2026-12-16_R4.md).

## 1.7.1 · Build 12 — 2026-12-17 (source candidate)

Build 12 validates the video track length, decodes a frame at the end and rechecks file identity before replacement. [Round 7 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R7.md).

Export checks that the final frame decodes and rejects changes to the staged movie before replacement.

## 1.7.1 · Build 11 — 2026-12-17 (source candidate)

Cancellation tests now cover five points from startup through finalization. The exporter rejects incomplete staging files before replacement. [Round 6 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R6.md).

Export now checks the temporary movie or subtitle file immediately before publishing. An empty file, directory or symbolic link fails that check and leaves the previous destination in place.

## 1.7.1 · Build 10 — 2026-12-16 (source candidate)

Build scripts now stage the complete Mac app before replacing the previous output in one filesystem operation. A mismatched bundle identifier stops replacement. See the [Crucible review](.ai-learning/CRUCIBLE_2026-12-16_R4.md).

## 1.7.1 · Build 9 — 2026-12-16

Reliability, large-timeline performance, and accessibility improvements from Project Crucible Round 2.

- **5,000-clip timeline performance**: Dense zoomed-out video, audio, and caption lanes (>120 visible items in the viewport) now render in a single `Canvas` with tap-to-focus, selection outlines, and summary VoiceOver labels, and timeline lane state diffing is O(1) via a monotonic project revision. In the release layout probe, opening 5,000 clips improved from 3.50 s to 0.52 s (layout 14.5× faster) and seeking improved from 171.4 ms to 22.5 ms median (7.6× faster).
- **Bounded, cancellation-safe waveform scans**: Timeline waveform scanning is now capped at 4 concurrent scans with waiter-count deduplication (cancelling one caller no longer breaks other waiters) and deterministic FIFO cache eviction.
- **Linked-caption validation integrity**: Shifting linked captions backward during edits now clamps both `startTime` and `endTime` to valid bounds and removes collapsed cues, preventing invalid captions from blocking project saves.
- **Reader & background movie hardening**: `AVAssetReader.startReading()` now runs off Swift’s cooperative thread pool, `ReaderWatch` shares a single utility dispatch queue, and `BackgroundMovie` safely recovers if its temporary file is removed externally.
- **Accessibility & UI polish**: Fixed VoiceOver double-announcements on inspector adjustment sliders, added explicit accessibility labels and tooltips to caption In/Out time fields and the Silence Review waveform preview, fixed singular/plural grammar in Silence Review, and completed the keyboard shortcut reference (`⌘S`, `⇧⌘S`, `⌘←`/`⌘→`, `Delete`, `⌘.`).
- The project format, the macOS 15 requirement and the permissions are unchanged. This Apple silicon build is signed for development (Apple Development, team MJ53Q33F9P) and is not notarized.

## 1.7.0 · Build 8 — 2026-12-16

The first published build since 1.3.0. It also includes 1.4.0, 1.5.0 and 1.6.0 below, which were built and tested locally but never published.

- **X** marks the shot under the playhead and highlights it, as in Final Cut Pro. Previously it marked the selected clip, which after opening a project was the first shot. At a cut it marks the incoming shot. When the playhead is over no clip, such as at the very end, X still marks the selected clip.
- **Find in Timeline** matches every word you type in any order, so “river fox” finds “The fox crossed the river”. Each word must appear in the same marker, clip name or caption. Case and accents are still ignored, and results stay in timeline order. Long captions emphasize each matching word.
- Reopening **Find in Timeline** (⇧⌘F) shows your last query for the project with its text selected, as in Spotlight. Press Return to repeat it or start typing to replace it. Queries are kept until you quit and are not saved in the project.
- Continuous integration runs the debug tests and the release check with warnings as errors on every push and pull request.
- Exports, timeline waveforms and **Find Silence** keep working when many run at once. Each read used to hold one of the system's shared Swift threads, one per processor core, while AVFoundation needed a free one to deliver it. A timeline showing as many sound sources as the Mac has cores could stop them all, and continuous integration hung this way. Reads now wait on their own queues.
- An export can no longer wait forever. If the movie stops receiving frames for two minutes, it stops and explains, and **Cancel** now ends an export even while it waits for a frame. Previously both could be stuck until you quit. No partial movie is left behind.
- **Save a Copy**, **New Project** and package import write a project completely or not at all. A full disk used to leave an empty project listed as “Unreadable project”.
- After a crash during a save, the next launch removes the hidden temporary copy once it is an hour old. Previously it stayed in the library for good.
- Opening a very large timeline is about three times faster. In the optimized layout probe, 5,000 clips took 5–6 seconds instead of 15–19.
- In the inspector, the Transition, Keyframe and Framing controls line up with the sliders above and below them, and the caption Style menu uses the same label column.
- A hung test now fails within minutes and names itself, locally and in continuous integration. A camera test fixture that could stall on long footage was fixed. `scripts/soak.sh` runs the endurance test for up to eight hours.
- The project format, the macOS 15 requirement and the permissions are unchanged. This Apple silicon build is signed for development (Apple Development, team MJ53Q33F9P) and is not notarized.

## 1.6.0 · Build 7 — 2026-12-15

- Start an empty project without initializing the playback clock or drawing unused tracks. Add a caption, import subtitles or open an existing project from the timeline strip.
- In **Find in Timeline**, press **⌘E** to review an export of the selected result. Check timing and settings before choosing a destination. Return still seeks and ⌘R sets marks without opening export.
- Project and timeline searches expose the active result to assistive technology while typing. Timeline markers and captions include timing. The editor uses solid backgrounds when Reduce Transparency is on.
- The library format, deployment target and permissions are unchanged. This Apple silicon build is signed for local development. It has no Apple notarization.

## 1.5.0 · Build 6 — 2026-12-15

- Find a named section, clip or caption with **⇧⌘F** and press **⌘R** to mark its range. Check the duration before choosing it. Return still goes to the frame.
- Export a range even when unrelated footage is offline. A dissolve still requires both participating shots. Full project exports still check the whole edit.
- Undo can recover marks shortened or removed by an edit. Newer manual marks take priority.
- Check output timecodes, frame count and estimated space before saving. The estimate includes both movies for Landscape + Vertical. Export now reports finishing and validation separately.
- The library format and permissions are unchanged. This build has been tested locally on Apple silicon. Public notarization remains outstanding.

## 1.4.0 · Build 5 — 2026-12-15

- If a project is missing or unreadable, Projects can find a valid previous save by its title. Choose **Recover Copy** to open it as a separate edit. Loading problems now offer a retry.
- Press **⌘O**, type part of a project name, use the arrow keys and press Return to open or recover it.
- Search long transcripts without waiting for indexing on the interface thread. Matching words are emphasized with surrounding text. Full titles remain available to assistive technology.
- Competing ClipShadows saves now refuse a busy revision. Keep your unsaved work with **Retry Save** or **Save a Copy**. Ordinary autosaves no longer replace an unchanged project pointer.

## 1.3.0 · Build 4 — 2026-12-15

- Press **⇧M** while reviewing video to name the frame under the playhead. Playback can continue as you type. At an existing marker this renames it.
- Press **⇧⌘F** to search markers, timeline clips and captions together. Arrow through results and press Return to jump. Escape leaves playback and your workspace alone.
- Automatically numbered markers avoid name collisions after deletion.

## 1.2.0 · Build 3 — 2026-12-15

### A wider editing workspace

- See five tracks across the entire window. Shot names, quieter track colors, high-contrast trim handles and a coral playhead make cuts easier to follow.
- Hide or restore the timeline with **⌥⌘3**. Use **Timeline Appearance** to toggle thumbnails and waveforms independently.
- Keep Export visible in the compact workspace. Use the native search field with **⌘F** and clear it with Escape. Selected looks and transcript lines now carry checkmarks.
- Retry unavailable previews from the viewer. After a save failure, Retry Save and Save a Copy stay available in the status bar.

### Editing and delivery

- Seeking through dense timelines reuses unchanged tracks.
- Autosave runs off the main thread. Switching projects and quitting wait for pending changes.
- Reverse shuttle retains direction across preview rebuilds. Playback waits for a usable preview. Markers at frame zero are visible.
- Export duration, audio and subtitle summaries use the movie’s frame-aligned range. SRT times follow the exported movie when changing frame rates.
- Keep clips, still sources and captions inside project limits. Preserve files that only fit in the library when the timeline is full.
- Check staging ownership before cleanup and protect unrelated files when installing an update.


## 1.1.0 — 2026-12-15

### New
- **J, K and L** play backward, stop and play forward. Press J or L again to go 2×, 4× or 8×.
- **Pinch** on a trackpad to zoom the timeline. ⌘= and ⌘− still work.
- **Find (⌘F)** jumps to the search field at the top of the sidebar. It searches media, the edit index, looks or caption text, depending on the workspace.
- Export shows **time remaining** next to the progress, and **⌘.** cancels.
- **Install script.** `scripts/install.sh` builds, signs and installs the app, keeping the same path so the Dock icon stays valid.

### Changed
- The library is now a standard Mac sidebar and the inspector a standard inspector column. Both remember whether they were open.
- Settings has General, Editing and Library tabs, with a note under each option explaining what it changes.
- Empty libraries, timelines and searches explain what to do next and offer a button to do it.
- Movies without sound, and marked ranges where nothing is playing, now carry a **silent stereo track**. Upload sites and editing apps that expect sound accept them.
- The playhead and selected clip use your accent color instead of red and yellow.
- The window’s smallest size is now 1040 × 620 so the sidebar, viewer, timeline and inspector all fit.

### Fixed
- Exporting at a different frame rate from the project no longer ends a marked range partway through a frame. Marking a sped-up or slowed-down clip with X marks whole frames.
- Camera files whose picture starts a moment after their sound now play and export. The first frame is held until the picture begins, and dissolves into and out of such clips work.
- Hidden work files left behind by a crash or Force Quit, from exports, project packages and imports, are removed the next time ClipShadows opens. Only files ClipShadows created are touched.
- An interrupted import no longer leaves a half-copied file in the library.
- If the disk fills up, the export explains which disk is full before it starts or as soon as it happens. If the destination folder is moved, renamed or disconnected during an export, the message says so. In every case no partial movie is left behind.
- The Trim button in the timeline shows its icon again.

## 1.0.0 — 2026-12-15

First public release of ClipShadows, a native video editor for macOS 15 and later. This build is signed with an Apple Development certificate but is not notarized.

### Fixed
- Clips from cameras whose sound runs longer than the picture no longer play the picture in slow motion. The picture keeps its recorded timing and holds its last frame, so it stays in sync with the sound in the viewer and in exports.
- Exporting a marked range that contains no sound, such as a stretch after the music ends, no longer fails with “The movie is missing its audio mix.” The excerpt is saved without an audio track.
