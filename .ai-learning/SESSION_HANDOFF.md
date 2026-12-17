# Session handoff

**[Round 13 · 1.7.1 build 18](CRUCIBLE_2026-12-17_R13.md)** · File → Show Last Export in Finder restores the latest movie delivery for each project, including companion subtitles. Settings → Library can disable and clear local path history, enabled by default for up to 20 projects. Try the Finder shortcut by keyboard after disconnecting and remounting external storage. Verify the message with VoiceOver and confirm no stale substitute opens.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · 24 export, workflow and release checks passed, including cancellation, interrupted replacement and preserving a newer file. The test suite does not establish Finder retrieval after relaunch.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). If the earlier file cannot be put back after an exchange, ClipShadows keeps both files: the new export keeps the name and the other file is kept beside it as “name (previous)”. The Export sheet opens with the choices of the last export. Physical disconnect while the encoder holds the movie is still unmeasured. A displaced file on a volume that disappeared stays under a hidden name until the user moves it.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). When a volume cannot swap files atomically, ClipShadows asks for a new export name and leaves the existing export intact. The unsupported volume was simulated. Physical disconnect during encoding and failure of the APFS rollback itself still need coverage.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). On APFS, ClipShadows publishes an export in one atomic step and confirms that the file it replaced was the earlier export. If another file took that name during saving, it goes back and the export stops. Volumes without an atomic swap still have a short window before publication. A physical disconnect while the encoder holds the file and the earlier screenshot process crash remain open.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). ClipShadows verifies the destination folder before publishing a movie or subtitles. If the path now points to another folder, the export stops and tells you how to retry. A physical drive disconnect, a rename between the last check and publication and the earlier screenshot process crash remain open.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Both SRT and WebVTT exports compare the bytes on disk with the serialized captions before replacing a file. The initial signal 11 has no confirmed cause. Disconnected drives, relinking and the interval between verification and replacement still require testing.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 12 validates the video track length, decodes a frame at the end and rechecks file identity before replacement. One end-frame check cannot detect every corrupt sample. A disconnected volume during replacement and ambiguous relinks need further trials.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Cancellation tests now cover five points from startup through finalization. The exporter rejects incomplete staging files before replacement. A nonempty but truncated movie could still pass the file check. Power loss during replacement and ambiguous relinks remain unverified.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). Repeated project tests checked reopen, relink, export refusal and decoded tail frames across 13,333 clips.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

The release regression exercises five additional invalid staging cases. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**ClipShadows 1.7.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

Build scripts now stage the complete Mac app before replacing the previous output in one filesystem operation. A mismatched bundle identifier stops replacement.

## 1.7.1 build 9 · 2026-12-16

Merged `crucible/2026-12-16-r2` fast-forward into `main` and bumped version to `1.7.1` build `9` across `Resources/Info.plist`, `CHANGELOG.md`, and `README.md`. Packaged `ClipShadows-1.7.1.zip` (via `ditto -c -k --keepParent --norsrc --noextattr`) and `SHA256SUMS`, updated `/Applications/ClipShadows.app`, tagged `v1.7.1`, pushed `main` and `v1.7.1`, and published the GitHub release. Build remains Apple Development signed (team MJ53Q33F9P) and not notarized.

## Crucible Round 2 · 2026-12-16

Branch `crucible/2026-12-16-r2` from `main` at `0ce93ff` (1.7.0 build 8). Read [CRUCIBLE_2026-12-16_R2.md](CRUCIBLE_2026-12-16_R2.md) (Round 1 report `CRUCIBLE_2026-12-16.md` preserved untouched). Release Quality Standard **81 → 87 / 100**, readiness **Conditional**. Fixed: bounded waveform scan concurrency (cap 4) with cancellation-safe waiter deduplication and FIFO cache eviction (`AudioAnalysis.swift`), linked-caption validation integrity on negative `shiftFollowing` (`TimelineEditing.swift`), `BackgroundMovie` deleted-temp recovery (`MovieFrames.swift`), `AVAssetReader.startReading()` moved off the cooperative pool (`SampleReads.swift`) + shared `ReaderWatch` queue, D-06 dense-timeline optimization via O(1) `projectRevision` and single-`Canvas` `DenseClipLane` (5,000-clip open `3.50 s → 0.52 s`, seek median `171.4 ms → 22.5 ms`), and inspector/silence-review/shortcut accessibility polish. Verified 175 tests across debug, `CS_POOL_THREADS=3`, release `-warnings-as-errors`, TSan, ASan, 15 planner tests, 2,001-clip stress, 100-round fuzz, clean arm64 release bundle + 0-AppleDouble ZIP + isolated clean-home launch + `scripts/test-install.sh`. D-02 recurred once in stress testing and was caught cleanly by the 120s watchdog. Nothing was pushed, tagged, or installed outside scratch. Next: push to confirm hosted CI, Developer ID sign & notarize, and run human VoiceOver/endurance checks.

## 1.7.0 build 8 · pass 070 · 2026-12-16

Branch `release/1.7.0` from main `fb0375b`. Info.plist, the changelog and the README name 1.7.0 build 8, the first build published since 1.3.0. The 1.7.0 changelog section states that it includes the unpublished 1.4.0–1.6.0 builds, and an empty `## Unreleased` heading stays for the next changes. Release assets keep the 1.3.0 names with the new version: `ClipShadows-1.7.0.zip` and `SHA256SUMS`. Package with `ditto -c -k --keepParent --norsrc --noextattr`: without the last two options the ZIP carries `._` entries for `com.apple.provenance`, and a plain `unzip` then breaks `codesign --verify --deep --strict` (“file added”). The build is Apple Development signed (team MJ53Q33F9P) and not notarized; the README explains Open Anyway. A coordinating session publishes the release. Next: confirm the hosted CI run after pushing, then sign with Developer ID and notarize.

## Crucible · passes 063–068 · 2026-12-16

Branch `crucible/2026-12-16` from main `2e3e5a3`, version unchanged at 1.6.0 build 7. Read the [certification report](CRUCIBLE_2026-12-16.md) first. Tests run through `scripts/ci-test.sh`, which names and stops a hung test. Exports and audio scans read through `SampleReads`, which keeps blocking `copyNextSampleBuffer` calls off Swift's cooperative threads (pass 069: AVFoundation needs a free one, and the hosted runner has three), and `ReaderWatch` cancels a stalled or cancelled reader from a dispatch timer. `PoolTests` and `CS_POOL_THREADS=3` reproduce a small runner locally. Projects are created through a hidden sibling and an exclusive rename, and launch removes hour-old save leftovers. The lanes compute move bounds once instead of per clip. Opt-in StressTests cover 26,666 clips over 11 hours, deep ranges, fuzzing, kills mid-export, mid-save and mid-copy, and replay of a saved project; `scripts/soak.sh` runs endurance for up to eight hours. Release Quality 72 → 81, readiness conditional: push the branch and read the next hosted CI log (run 49882418172 hung before pass 069), then sign with Developer ID and notarize. The candidate ZIP and its SHA-256 in `scratch/crucible/artifacts/clipshadows/` (Apple Development signature only) predate pass 069; rebuild before release. Next engineering steps: draw dense lanes without a view per clip (5,000-clip seek about 250–300 ms), and repeat the 20,000-clip stress run with `CS_STRESS_KEEP` until the export stall recurs. The 4- and 8-hour soaks were not run; use `scripts/soak.sh 28800` on an idle Mac. Nothing was pushed, tagged or installed outside scratch.

## Unreleased · passes 058–062 · 2026-12-15

Branch `improve/first-batch`, version unchanged at 1.6.0 build 7. X marks the clip under the playhead (`EditorStore.clipRangeTarget`, `ClipProject.clipUnderPlayhead`), Find in Timeline matches every word in any order and reopens with the last query for the project. `.github/workflows/ci.yml` runs `swift test` and `pass.py check --release` on the `xcode-27` image; it has not run on GitHub yet. Run RangeTests, MomentTests, TranscriptTests and InterfaceTests before changing marks or search. ReleaseTests skips an `## Unreleased` changelog heading; rename it when the next build is assigned. Nothing was installed, pushed or tagged.

## 1.6.0 build 7 · 2026-12-15

Start with [startup, stress and accessibility results](1.6-ProductExcellence.md) and passes 054–057. Keep fresh and returning launches separate. Run PlaybackDeliveryTests, InterfaceTests and MomentTests before changing search or preview setup. Protect stale matches and the empty player lifecycle. Recheck the slow save and fitted seek tail on an idle Mac. Run a spoken VoiceOver session before claiming end-to-end screen reader validation.

## 1.5.0 build 6 · 2026-12-15

Read [the excerpt review](1.5-ProductExcellence.md) and passes 049–053. Run ExcerptTests, MomentTests, RangeTests, RenderTests and ExportTests. Keep transition tails when narrowing dependencies. Preserve explicit marks across Undo. Match sample counts to the selected output rate. Use CS_PARALLEL=1 with --filter concurrentDelivery to stress three isolated editors. Separate first-use setup from returning exports. Next, profile long camera files and filter-to-action latency under load. Developer ID, notarization and assisted accessibility testing remain open.

## 1.4.0 build 5 · 2026-12-15

Start with [passes 044–048](../docs/Passes.md) and [the precision review](../docs/PrecisionReview.md). Repeat RevisionTests, RecoveryTests, TranscriptTests and InterfaceTests on relevant changes. Protect orphaned saves and shared media. Verify first-open latency before adding more indexing. Developer ID and notarization remain open.

## 1.3.0 build 4 · 2026-12-15

Read [the ShadowCode assessment](../docs/ProductExcellence.md) and pass 043 before changing retrieval. Test the instant marker and the named path separately. Check arrow browsing without seeking, Return, cancellation, accent folding and native input composition. Prioritize first-open cost on lengthy transcripts and human accessibility testing.

## 1.2.0 build 3 · 2026-12-15

Passes 035–042. Read the [review and evidence](../docs/StudioReview.md), [pass history](../docs/Passes.md) and [known issues](KNOWN_ISSUES.md). Start with `git status` and `python3 scripts/pass.py plan`. The installed Apple silicon build from `0d7b6e3` opened a previous sample, edited, saved and exported correctly. No installer rollback retained. Distribution still needs Developer ID and notarization. Next verify accessibility with a person, physical media removal, full-volume errors and long-form camera performance. Use only disposable libraries for development.

## Previous handoff

**2026-12-15. Claude Code, flagship cycle 2 (passes 027 to 034), version 1.1.0 build 2.**

- Baseline at `5fa43c6` (1.0.0): planner 11, debug 74 and release 74 tests passed, 0 warnings. First window 369 ms median, idle CPU 0.03 %, footprint 55.9 MB.
- After: planner 11, debug 97 and release 97 tests passed (95 run by default; the disk-image and screenshot tests are opt-in and were run separately), 0 warnings. First window 437 ms, idle CPU 0.03 %, footprint 58.5 MB. The launch cost comes from the required `NavigationSplitView` plus `.inspector` layout (PERFORMANCE_BASELINE.md).
- Fixed: crash staging cleanup (027), export-rate range snapping (028), late picture start (029), silent stereo track (030), plain disk-full and removed-folder errors with a space preflight (031), missing Trim symbol (032), Speech Recognition settings route (033).
- UI: sidebar library and inspector, searchable sidebar with ⌘F, ContentUnavailableView empty states, tabbed Settings, J/K/L shuttle, pinch zoom, export time remaining and ⌘. cancel, recovery buttons in banners, text-style symbols, accent selection, accessibility and symbol checks. Minimum window 1040 × 620.
- `scripts/install.sh` was tested only with `INSTALL_DIR` in the session scratch folder: fresh install, update, refusal while running, `--force`, `/tmp` vs `/private/tmp` paths, signature verification with the team MJ53Q33F9P Apple Development identity. Nothing was installed into /Applications and the Dock was not touched.
- Nothing was pushed or tagged. `dist/` was not touched.
- Next: IMPROVEMENT_BACKLOG.md items 1 and 2 (autosave off the main actor; a person checks the new layout on screen, with VoiceOver, Increase Contrast and Full Keyboard Access).

Release blockers (unchanged):
- Licensed under MIT.
- Apple Development signing only. No Developer ID signing, notarization or stapling.
- Entitlements are empty. The app is not sandboxed, which is acceptable outside the Mac App Store.
