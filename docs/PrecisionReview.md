# Precision review • ClipShadows

Start from 73e2305 (1.3.0 build 4). This cycle uses the engineering brief's weights. Do not compare its totals directly to the [product rubric](ProductExcellence.md). Scores are reviewer judgments, with no credit for feature count.

| Category | Cap | Baseline | Evidence |
| --- | ---: | ---: | --- |
| Workflow and usability | 20 | 16 | Efficient review shortcuts. Missing primary files make the recovery action unreachable. |
| Reliability and correctness | 20 | 15 | Revisions and save-a-copy work. The check before replacement races another writer. |
| Performance and efficiency | 15 | 12 | Fast small searches. Text folding and all filtering occur on the UI thread. |
| Engineering and maintainability | 15 | 12 | Native package, no dependencies, reusable fixtures. Directory failures are treated as empty lists. |
| Visual craftsmanship | 15 | 13 | Good compact editor. Project picker lacks loading and damaged-save detail. |
| Product usefulness | 10 | 8 | Frame retrieval and local exports are established strengths. |
| Accessibility | 5 | 3 | Keyboard navigation and named results verified. Full assistive review pending. |
| **Total** | **100** | **79** | |

### Priorities

1. Protect the check and write as one operation between cooperating writers. Test actual contention and preserve recovery material.
2. Find orphaned previous revisions. Distinguish an inaccessible library from an empty one and recover to a new project.
3. Measure large text searches and avoid blocking editing. Test superseded requests and sustained editing.
4. Check keyboard paths, readable results and recovery actions in light and dark windows.
5. Review a fresh signed installation, replacement and package contents. Retain the existing format and permissions.

## Investigation and changes

The review used the Swift source inventory, architecture and failure notes, the previous release's visual checks, the [workflow comparison](ProductExcellence.md) and the current tests. It prioritized data loss, expensive user interactions and recovery. The following table distinguishes code and fixture review from live checks. The previous [screen and subsystem review](StudioReview.md) remains historical evidence.

| Boundary | Evidence and action |
| --- | --- |
| Library, file locations, packages, autosave, undo and cleanup | Followed creation, replacement, revision activation, recovery and stale writes. Eight competing saves all claimed success against one baseline. The fix locks the current file without waiting, compares bytes inside the lock and writes the previous revision before atomic publication. One successful writer per round in ten rounds of eight. A held lock leaves both files untouched. Changed data still goes through conflict handling. The same pointer no longer incurs a replacement for every edit. |
| Project picker and app lifecycle | Reproduced a missing primary with a valid earlier save. The picker listed nothing. Truncating the primary instead lost its name. Now it shows the previous title, date and duration, requires confirmation and recovers into a new project. It rejects a recovery link or mismatched project identity. Enumeration failures surface separately from an empty library. A cancelled scan stops between entries. |
| Timeline, viewer, workspace and settings | Matched compact and standard windows, settings, shortcut help, empty editor and export sheet captured. Kept native controls, existing shortcuts, layout and playback conventions. Reviewed trim, marker, seek, track and undo tests. No new toolbar item. |
| Marker capture, text entry and caption search | Repeated a 20,000-cue workload, tested cancellation and verified the keyboard path in a hosted window. A single transient index is prepared separately from each query. Results carry a query identity and superseded tasks cannot commit a jump. Match excerpts retain original accents, avoid splitting a grapheme and preserve full help and spoken text. |
| Media, speech, audio analysis, subtitles, effects and delivery | Retained local processing, format support, existing compositor and export pipeline. Checked generated audiovisual fixtures, cancellation, timing, project bounds, offline media and package tests. No account, server or app networking layer to exercise. Speech authorization unchanged. No claim of testing every camera format. |
| Distribution and integration | Same Swift tools 6.0 package, MIT license, native frameworks, macOS 15 target, no dependency additions or extra entitlements. Use the existing package and SRT/WebVTT interchange across independent applications. No new shared service. |

## Five workflows

| Task | First use | Frequent use |
| --- | --- | --- |
| Start an edit | Try a Sample or Import, unchanged | Existing last-project pointer stays in place on ordinary saves |
| Recover work | Previously the missing file had no row. Projects now identifies a previous save and offers Recover Copy | ⌘O, type part of the title, Return. Hosted test restored a separate project from a missing primary |
| Name and find a frame | Marker commands remain on the timeline. A word in a long result is now emphasized in context | ⇧M then ⇧⌘F. Search keeps the same controls while work runs off the main actor |
| Refine a cut | Viewer and inspector retain their layout | Split, undo and redo exercised in repeated mixed work |
| Share a range | Existing range summary and Export stay visible | X and ⌘E unchanged. Decode and duration checks remain in the release suite |

## Measurements

- Three isolated debug launches of the same generated transcript workload measured a 2 ms main-actor heartbeat. Worst scheduling gaps were 113.37, 106.40 and 99.28 ms before, then 3.10, 3.06 and 3.06 ms. Median total preparation plus lookup was about 104.5 ms before and 107.1 ms after. Moving work improved responsiveness with a small wall-time cost. A parallel run with window construction reached 174.75 ms. The model probe excludes SwiftUI drawing. Reproduce with the TranscriptTests largeTranscriptHeartbeat filter.
- Matched optimized executables in ad hoc test bundles with isolated empty libraries were timed from process start to the first visible layer-zero window at least 900 points wide. Five alternating warm launches per build gave medians 484 → 493 ms, ranges 454–517 and 433–560 ms. Treat this as inconclusive. First observed launches were 5.01 s and 0.62 s under different build loads. There was no system cache purge or controlled cold boot.
- A baseline process sample during export caught AVAssetWriter ending a session in a media processor flush. It completed without intervention. Do not attribute concurrent encoding variability to UI changes. No new GPU or energy-use claim.

## Appearance

| Recoverable project | Timeline match |
| --- | --- |
| ![Recovery in light mode](screenshots/1.4-projects-light.png) | ![Emphasized matches in dark mode](screenshots/1.4-match-dark.png) |

These are hosted AppKit captures of generated fixtures. The old picker omitted the missing project entirely. The earlier [timeline search](screenshots/1.3-search-dark.png) used middle truncation for every title.

## Verification and limits

- Passes [044–048](Passes.md) include the regressions and fixes. The final pass ran 12 planner checks and 28 focused tests. Both default Swift test runs passed with 146 tests discovered in 31 suites, four gated separately. Swift execution took 63.60 s debug and 51.45 s optimized with warnings treated as errors. An additional capture run produced 18 light and dark images in 17.74 s. Generated media only.
- An optimized engine test ran for 180.003 seconds with 26 edit, undo, caption, save, reopen, audio and composition cycles on a 180-edit project. Three cycles also exported one second of HD H.264. Median non-export cycle 26.74 ms, median save in these cycles 3.36 ms. The 32 samples showed 67,616–80,704 KiB resident and a final 1.55 s of process CPU. The harness runs without live preview. Three minutes cannot establish all-day stability.
- Export cycles took 17.03, 16.06 and 10.75 seconds during overlapping build and media work. A separate 20.07-second run with four cycles after the full tests completed took 299 ms for its export cycle. The baseline also saw long media waits. This difference warrants isolated codec profiling. Attribution to a particular competing process would be speculative.
- Verified the development signature and team on an extracted ZIP, installed into an empty folder and launched against an isolated library where only the older revision of Morning lake existed. The app offered Open Projects. Typing “lake” and pressing Return recovered a new editable project. Searching “water” reached 00:00:04:16. Split changed four clips to five. Undo and Save restored four. The original previous revision retained its SHA-256 and the absent primary stayed absent.
- The 1.3.0 → 1.4.0 application update matched that clean installation byte for byte. A separate launch reached a visible window in 617 ms. The local ZIP digest is 2f79fd01c4b153b68346c6316771e15c24be7bafcc539706f8b11be63113d663. Application disk usage increased from 8,416 to 8,560 KiB. No Developer ID Application identity was available. This is an Apple Development build without notarization. Public consumer distribution remains pending.

## Final judgment

| Category | Before → after | Reason |
| --- | ---: | --- |
| Workflow and usability | 16 → 18 / 20 | Missing originals now have an actionable recovery path. |
| Reliability and correctness | 15 → 18 / 20 | Verified contention, damaged files, surviving revisions and wrong-project rejection. |
| Performance and efficiency | 12 → 13 / 15 | Dramatically shorter scheduling gaps, unchanged launch within observed variation, some extra memory and filtering cost. |
| Engineering and maintainability | 12 → 13 / 15 | Observable directory failures, cancellable work and explicit save coordination. |
| Visual craftsmanship | 13 → 14 / 15 | Readable excerpts and distinct loading, recovery and error states. |
| Product usefulness | 8 → 8 / 10 | Protects existing work without expanding scope. |
| Accessibility | 3 → 3 / 5 | Keyboard recovery and spoken search results verified. Human VoiceOver testing remains open. |
| **Total** | **79 → 87 / 100** | Same reviewer using the engineering weights in both assessments. |

Repeat large-library opening tests before adding more metadata. Checking both saves costs additional reads in Projects. Avoid persistent indexing without measuring that cost. Advisory locks protect cooperating local writers, not uncoordinated external tools. Next investigate slow concurrent encoding, sleep/wake, physical media removal and the blocked full-volume scenario. Other machines, live speech permission, all accessibility settings and every individual UI action were not independently exercised in this cycle.
