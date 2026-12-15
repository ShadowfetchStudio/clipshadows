# ShadowCode Product Excellence • ClipShadows

## Starting assessment — 1.2.0 at 83c00e6

The shared workspace rubric applies here. [Previous visual and engineering evidence](StudioReview.md) supports the starting judgment. These are engineering assessments, not survey results. Feature count contributes zero. An unresolved data-loss or security defect blocks shipping regardless of score.

| Category | Cap | Before | Evidence for baseline |
| --- | ---: | ---: | --- |
| Workflow efficiency | 25 | 18 | M captures a moment. Naming it requires locating its row. Three search scopes compete for the same shortcut. |
| Usability | 20 | 16 | A sample and recovery actions help beginners. Media search cannot find a timeline marker. |
| Reliability | 15 | 12 | Recovery and conflict tests passed. Single writer, unresolved removable volume and physical disk-full checks. |
| Performance | 15 | 12 | Autosave heartbeat improved. Dense layout still exceeds a 60 Hz frame and long camera sources are unverified. |
| Visual craftsmanship | 10 | 9 | Verified compact toolbar, restrained lanes and two appearances. |
| Distinctive value | 10 | 6 | Editable local sample and range delivery work. Retrieving a spoken phrase takes a page switch. |
| Accessibility | 5 | 3 | Search focus and contrast covered. Human assistive technology pass still outstanding. |
| **Total** | **100** | **76** | No weight for additional controls. |

## Decision

In this video editor, capture means preserving a point in the cut during review. Retrieval means returning to the right frame without having to remember where a label came from. Use the timeline already in memory. Keep local Find, automatic marker placement, undo and existing files intact. No recording permission, cloud account, index service or new file format.

## What editors value

This round focuses on retrieval during a review session. The [wider comparison](Comparison.md) covers project transfer, rendering, trimming and grading. Documentation establishes product behavior. Reviews and discussions suggest problems to test, without establishing their prevalence.

- The [Final Cut Pro index](https://support.apple.com/id-id/guide/final-cut-pro/ver4e30596/12.4/mac/26.6) supports more metadata, roles and organization than this editor. A [working editor's timeline demonstration](https://www.youtube.com/watch?v=Fnu6FiZ_Vd0&t=292s) places indexing directly in the editing sequence. A [Mac App Store review](https://apps.apple.com/us/app/final-cut-pro/id424389933?mt=12&platform=mac&see-all=reviews) specifically values retrieving clips from a large collection accumulated over years. Here the useful unit is one cut. Keep project scope obvious. No library-wide search claim.
- [Premiere's marker search](https://helpx.adobe.com/premiere/desktop/organize-media/apply-labeling/find-move-and-delete-markers.html) handles comments and color. For a quick return to a named frame, requiring a marker filter adds a decision. Search all three text sources together and show the kind and precise time of each hit.
- [ScreenFlow's guide, page 66](https://www.telestream.net/pdfs/user-guides/ScreenFlow-10-User-Guide.pdf#page=66) offers a marker window, time scale menu and keyboard navigation. Keep sequential travel with Option-arrows alongside direct lookup. The existing bookmark control can expose both paths without another toolbar button.
- Editors describe [unintended playhead movement after transcript work](https://www.reddit.com/r/premiere/comments/19e01wf). Browsing results must never seek. A deliberate click or Return pauses and moves to the frame without selecting another object. Preserve the page and inspector. Escape dismisses.
- [Apple's keyboard guidance](https://developer.apple.com/design/human-interface-guidelines/keyboards) informs preserving ordinary Find and native text composition. The input delegate handles navigation commands only outside marked text. Existing caption editing and replacement remain in the transcript.

## Five everyday workflows

Counts describe deliberate commands in the specified starting state. Typing a phrase counts as one action. Waiting, scrolling and asset browsing are reported separately. These are reproducible walkthroughs, not timed user studies.

| Job | First encounter | Returning user | Change |
| --- | --- | --- | --- |
| Start editing | Choose the practice edit in the empty window. | Open the last edit automatically or use ⌘I for footage. | One sample action or automatic resume in both. Sample creation still waits for generated footage. |
| Preserve a named frame | Use the menu beside Marker and choose Name Marker at Playhead. | ⇧M, type, Return. | From Edit with Media visible, M, Index, locate and focus the row, replace the label and confirm took at least five actions plus scrolling. Now three keyboard actions and no pane change. |
| Locate a line during color review | Edit → Find in Timeline, type, click the result. | ⇧⌘F, type, Return on the first match. | From Color, switching to Captions, Find, type, click, restore Color took five actions and two page changes. Now three actions and zero page changes. Extra matches cost arrow presses. |
| Refine a cut | Position the playhead, choose Split, then Undo to compare. | ⌘B and ⌘Z at the target. | Two keyboard actions in both. Finding a frame does not replace the selected edit. |
| Deliver an excerpt | Select a shot, use Range, then Export. | X, ⌘E, confirm output settings and destination. | Existing range and encoding workflow preserved. Encoding time depends on media. |

## Verification — 1.3.0 build 4

### Engineering

[Pass 043](Passes.md) reproduced a collision after deleting Marker 1 and adding a marker beside Marker 2. The automatic name now skips existing labels. The captured time is bounded to the timeline. A marker draft is checked against its original project and marker before committing. A search hit resolves its source ID again on confirmation. Renames use one undo step and a metadata-only save. Search is temporary and stays in process. No new permission, service, stored history, dependency, license change or migration. The project remains MIT licensed.

The 1.2 default optimized run reported 131 tests. Both 1.3 default runs passed with 136 discovered in 28 suites, including four opt-in checks. The planner passed 12 tests. Separate optimized UI and lookup checks passed 15 tests in 19.3 s, including 14 captures. Tests cover a stale draft, removed hit, undo, redo, reopen, accent folding and native search keyboard commands. See [the benchmark fixture](../tests/MomentTests.swift).

On this Apple M6, 1,000 clips plus 1,000 captions and 20 repetitions of five ASCII queries took 175.8 ms using the two existing localized filters, compared with 1.57 ms to prepare the new index and 39.6 ms for 100 lookups. Counts matched. This measures string matching with generated titles, excluding sheet presentation, drawing and video seek. The sidebar filters are unchanged. Long caption text, very large projects and lower-memory machines need separate profiling. The installed app grew from 8,160 to 8,416 KiB. The index is built synchronously once per presentation. Keep an eye on first-open latency before adding more sources.

### Product and design

| Light | Dark |
| --- | --- |
| ![Find in Timeline, light](screenshots/1.3-search-light.png) | ![Find in Timeline, dark](screenshots/1.3-search-dark.png) |

Checked the minimum width of 1040 points in both appearances. The marker split button keeps the one-click action. Each result has a type symbol, accessible name and frame time. The selected row has a return glyph in addition to its background. The empty state suggests a shorter query and disables Go to Frame. An explicit arrow-key test focused the native search field, moved to another row without seeking and landed at five seconds on Return.

### Fresh installation

Installed the signed build in an empty folder with an isolated library on a physical Mac. Existing system preferences were not erased. From Try a Sample, captured “Morning glow” at 00:00:02:17 during playback. Found it from Color by typing “glow” and confirmed the exact time with Color still active. Checked no results, Escape, then searched “water” to reach the caption at 00:00:04:16. Split Blue Valley and saw five clips. Undo restored four. Exported the four-second range from 4 to 8 seconds. Frame counting reported 96 H.264 frames at 1920 × 1080 and 188 AAC frames. The verified ZIP contents matched the installed app.

After installation in Applications, reopening the isolated project restored Morning glow. Typing “glow” gave one selected result. Its accessibility description included marker type, name and time. Return moved the playhead to exactly 00:00:02:17. Process CPU time held at 1.18 s between 5 and 15 seconds after launch. Resident memory was 223,920 then 215,552 KiB. This short idle sample cannot establish long-term memory behavior.

### Revised assessment

| Category | Before → after | Reason |
| --- | ---: | --- |
| Workflow efficiency | 18 → 22 / 25 | Two recurring jobs now take three keyboard actions each in the first-match case. |
| Usability | 16 → 17 / 20 | One query covers three types. The secondary marker menu still takes discovery. |
| Reliability | 12 → 13 / 15 | Reproduced and fixed duplicate numbering. Added stale-result and persistence checks. |
| Performance | 12 → 12 / 15 | Faster repeated filtering measured. First-open cost and larger footprint offset confidence in an overall increase. |
| Visual craftsmanship | 9 → 9 / 10 | Compact editing area preserved. |
| Distinctive value | 6 → 8 / 10 | One local workflow connects marking during playback to retrieving a frame across pages. Competitors still offer deeper metadata. |
| Accessibility | 3 → 3 / 5 | Keyboard and accessible names covered. VoiceOver and Full Keyboard Access need a person. |
| **Total** | **76 → 84 / 100** | Subjective, evidence-based review. No points for the number of features. |

These are separate checks by the same reviewer. No participating customer study. The previous endurance results apply to 1.2. No new hour-long soak, GPU power trace, physical full-volume test or separate Intel and macOS 15 verification was performed. Signing is Apple Development only. Developer ID and notarization remain necessary for dependable public installation on other Macs.

## 1.4 investigation

[Precision review](PrecisionReview.md) uses the seven engineering weights for this cycle. Keep the original product scores above as a separate series.
