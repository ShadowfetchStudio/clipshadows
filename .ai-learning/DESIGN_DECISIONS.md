# Design decisions

Most decisions are recorded per pass in [docs/Passes.md](../docs/Passes.md) and in [docs/Comparison.md](../docs/Comparison.md). Highlights:

- Times are `Double` seconds in the model and `CMTime` with timescale 60000 in compositions, exact for 24, 30 and 60 fps.
- Preview and export share one compositor and Rec. 709 pipeline.
- Exports never write the destination directly. They stage, decode-check, then commit, and refuse to replace a file that changed meanwhile.
- Projects are validated on every load and save. Packages contain only used media and are imported as fresh copies.
- Pass 024: a short picture track holds its nearest frame rather than being retimed, so sound and picture stay in sync. Gaps under 1 ms are still closed by scaling.
- Pass 025: an excerpt with no sound in range is delivered without an audio track rather than failing. **Superseded by pass 030:** every delivery preset expects audio, so such movies carry silent 48 kHz stereo. `includeSilentAudio: false` keeps the picture-only option for callers.
- Pass 027: staging is registered with pid and process start time in `ClipData/Staging`. Only strictly generated names are ever deleted, and user-chosen folders are never scanned. Unregistered `.import-` items in the media folder (1.0.0) are removed only after an hour.
- Pass 028: marks stay on the project grid; the exporter snaps them to the export grid. A timeline that itself ends mid-frame keeps that end.
- Pass 031: the space check uses average bitrates. It refuses only when the volume clearly cannot hold the movie; encoding-time disk-full is still caught and explained.
- Clip deletion is not confirmed. Every edit is one undo step, as in other Mac editors, so a confirmation would only slow editing. Destructive actions keep the destructive role in menus.
- The picture itself sits on black, as in any video player. The rest of the window uses system backgrounds.
- Bare-key shortcuts (I, O, J, K, L, M, N, X) stay in the menu bar. A probe showed AppKit gives a focused text field the key first, so typing captions is unaffected.
- One `Window` scene, so commands act on the store directly instead of through `FocusedValue`.

## Cycle 2 UI audit (2026-12-15)

Gap → fix → how it was verified. “Render” means the offscreen light and dark PNGs from `InterfaceTests.renderReviewScreenshots`.

### Structure and windows
- [x] Fixed `HSplitView` panes with custom show/hide → `NavigationSplitView` sidebar for the library (`List` rows, `.listStyle(.sidebar)`) and `.inspector(isPresented:)` for the inspector → render at 1040 × 620 and 1340 × 840.
- [x] Per-pane filter fields → `.searchable(placement: .sidebar)` with a workspace-specific prompt, focused by Edit › Find (⌘F) → build, render shows the field.
- [x] Pane visibility forgotten between launches → `@SceneStorage` for sidebar and inspector → code review (needs a relaunch by a person to see).
- [x] Minimum 920 × 600 clipped the inspector and timeline in the new layout → 1040 × 620 minimum, Compact preset updated → render.
- [x] Toolbar order → Projects (navigation), workspace picker (principal), Import, Export, Inspector toggle (trailing); all `Label` with `.help` → render.
- [ ] Liquid Glass on custom floating controls: not added. The system toolbar already uses it on macOS 26+; the transport is not floating. Backlog item.

### Menus, commands, keyboard
- [x] No J/K/L → Timeline › Play Backward (J), Stop (K), Play Forward (L), doubling to 8× → `InterfaceTests.jklDriveTheStoreAndKStops`, `shuttleSpeedsDoubleAndReverse`.
- [x] No Find → Edit › Find… (⌘F) → build; focus behaviour needs a person.
- [x] No keyboard cancel for export → Cancel button bound to ⌘. → build.
- [x] No pinch zoom → `MagnifyGesture` on the timeline scroll view → build; needs a trackpad to verify.
- [x] ⌘N, ⌘O, ⌘S, ⌘E, ⌘I, ⌘B, ⌘Z/⇧⌘Z, Delete/⌘Delete, Space, arrows, ⌘1–3, ⌘, and ⌘/ already existed → read in `EditorCommands.swift`.
- [x] Context menus on clips, media, markers and captions mirror menu actions (existing) → code review.

### Settings
- [x] One form with mixed sections → `TabView` of General, Editing and Library, each `Form { }.formStyle(.grouped)` with footnotes and a read-only `LabeledContent` library location → render.

### Visual language
- [x] Hard-coded symbol and text sizes → text styles (`IconButton.style(for:)`, ruler `.caption2.monospacedDigit()`, sheet header `.title`) → build; remaining fixed sizes: none in Sources.
- [x] Red playhead and yellow selection → label color with a window-background halo, accent color for selection and trim handles → render.
- [x] Forced-dark empty viewer with custom text → `ContentUnavailableView` with Import Media and Try a Sample → render (`main-empty-*`).
- [x] Missing `trim` symbol showed an empty Trim control → `arrow.left.and.line.vertical.and.arrow.right`; test checks every symbol literal exists → `InterfaceTests.everySymbolNameExists` failed before, passes after.
- [x] Narrow timeline toolbar truncated to “C…”, “M…” → `ViewThatFits` switches to icon-only and drops the zoom slider → render at minimum width.
- [x] Animations ignore Reduce Motion → banner transition and window resize check Reduce Motion → code review.
- [ ] Increase Contrast not rendered; needs a person or a system setting change.

### States and feedback
- [x] Empty library, timeline, search → `ContentUnavailableView` (with actions, `.search(text:)`) → render.
- [x] Export progress without estimate → “About N seconds/minutes left” → `InterfaceTests.exportTimeRemainingIsPlain`.
- [x] Raw AVFoundation errors → plain messages for full disk, removed folder and permission, plus Export Again → `ReliabilityTests`, real 4 MB disk image.
- [x] Speech denial without a route → Open Privacy Settings → `InterfaceTests.deniedPermissionOffersTheSettingsPane`.
- [x] Success: status text with Show in Finder already existed → code review.

### Accessibility
- [x] Clip descriptions spoke only lane, name, start and length → also speed, muted and animated, so color and symbols are never the only signal → `InterfaceTests.clipsAnnounceStateThatColorShows`.
- [x] Icon-only buttons → source scan asserts a name for every icon-only button and IconButton → `InterfaceTests.iconOnlyControlsHaveAccessibleNames`.
- [x] Decorative images hidden (banner symbol, sheet header symbol, drop overlay) → code review.
- [ ] Live VoiceOver order and Full Keyboard Access need a person (see FAILED_APPROACHES for why the AX tree is not testable here).

## 1.2 workspace

The editor uses native nested split views so the library and inspector borrow space from the viewer only. Preserve zoom on pane switches. Keep playback position outside the equatable lane content while selection, captions and edits remain inside. See [compact comparisons](../docs/StudioReview.md).

## 1.4.0 · Passes 044–048

The Projects picker scans both save names off the main actor. A validated previous revision may supply the row title and duration. Recovery always creates an independent edit. Transcript search emphasizes only visible snippets and retains the full accessible label.

## Unreleased · Passes 058–062

X follows Final Cut Pro: it marks the clip under the playhead and selects it, so the inspector and highlight match the marks. Overlapping clips are resolved as Split resolves them (selected clip, then the main video track, then any clip). Unlike Split, the clip's first frame counts, so at a cut the incoming clip is marked. The selection is used only when the playhead is over no clip. Find in Timeline treats words as an AND filter within each moment and keeps timeline order, because the sheet is a navigation list, not a relevance ranking. The last query is kept per project in memory only and never saved with the project.
