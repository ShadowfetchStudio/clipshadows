# ClipShadows 1.2 studio review

The starting point was e995e3a, version 1.1.0 build 2, on macOS 27.2.1 arm64. The installed app ran against a disposable library with the generated Alpine Light project. The earlier workspace bundle was 1.0.0. Review scores are judgments from inspecting and operating the editor, not a user study.

| Perspective | Before /10 | Acceptance criteria |
| --- | --- | --- |
| First project | 6 | One clear starting action, optional sample and a way out of every empty search |
| Working editor | 7 | Legible shots, one-click export and tool names with both panes open |
| Keyboard and accessibility | 5 | Predictable focus, selected states with shapes and labels, clear text on every track |
| All-day Mac use | 6 | Native controls, a neutral preview surround, uncluttered grouping and quiet idle behavior |

## Inspection plan

1. Capture light and dark windows at 1040 and 1340 points. Exercise Edit, Color, Captions, Export, search, new project and window resizing.
2. Reproduce defects in targeted tests. Review filesystem boundaries, playback lifecycle, export timing, project limits and save latency alongside the visual work.
3. Check the same flows on the revised editor. Require at least 900 points of usable timeline at minimum width, 5.5 to 1 white-label contrast on video and audio lanes, and no hidden primary action. Keep 1000-cut edits responsive during save. Watch resident memory, repeated exports and idle CPU.
4. Run optimized checks with warnings as errors, verify bundle metadata, signature, replacement and launch, then check the public source and downloadable assets.

See [the pass ledger](Passes.md) for each reproduction, failed attempt and corrective run.

## Results on 1.2.0 build 3

| Perspective | Before → after /10 | What changed | What still needs evidence |
| --- | --- | --- | --- |
| First project | 6 → 9 | A clear import action and optional sample lead to the same workspace. An empty search keeps the field, so Escape restores the library. | Observe a new editor importing an unfamiliar camera format. |
| Working editor | 7 → 9 | The timeline spans the window. Export stays in the compact toolbar. Hiding tracks preserves manual zoom, including at frame zero. | Check sustained scrubbing on a long external 4K source. |
| Keyboard and accessibility | 5 → 8 | Native Find focus, a visible focus edge, checkmarks for looks and transcript lines, labeled states, stronger trim handles and an alternative to color alone. | Check focus order with VoiceOver and Full Keyboard Access. |
| All-day Mac use | 6 → 9 | The system controls appearance and accent. Neutral space surrounds the picture. Muted blue, teal, green and purple distinguish track roles. Sand captions and a coral playhead stay distinct. | Validate fatigue over a working shift and with display accessibility settings. |

### Matched compact windows

| 1.1 | 1.2 |
| --- | --- |
| ![Old compact editor in light appearance](screenshots/1.1-compact-light.png) | ![New compact editor in light appearance](screenshots/1.2-compact-light.png) |
| ![Old compact editor in dark appearance](screenshots/1.1-compact-dark.png) | ![New compact editor in dark appearance](screenshots/1.2-compact-dark.png) |

With both panels open in 1040 × 620 points of content, usable timeline width grew **397 → 924 pt** and picture width **343 → 456 pt**. At 1340 × 840 the picture grew **504 → 756 pt**. See the [larger editor](screenshots/editor.png) and [empty library](screenshots/start.png).

The test host captured the content rectangle of real AppKit windows with the same generated project at five seconds. AppKit omits the hardware video surface in this capture path, so the test supplies a decoded frame from the composition in the viewer. Inactive glass controls and sidebars can appear darker in the captures. The native title bar is excluded. Toolbar overflow, focus, movement and transport were checked separately in running apps.

### What informed the design

The [earlier comparison](Comparison.md) covers trimming, effects, caption exchange, packaging and proxies. This round focused on everyday screen space. These are comparisons with documentation, not head-to-head benchmarks.

- [Final Cut Pro’s window controls](https://support.apple.com/en-euro/guide/final-cut-pro/ver2a27194eb/mac) and the single-viewer workflow in the [Resolve manual](https://documents.blackmagicdesign.com/UserManuals/DaVinci_Resolve_21.1_Reference_Manual.pdf) informed a resizable upper workspace with one preview and an independently collapsible timeline. Use ⌥⌘3 to inspect a frame.
- [iMovie audio waveforms](https://support.apple.com/en-asia/guide/imovie/mov6db33963c/mac) and [Kdenlive’s sequence controls](https://docs.kdenlive.org/en/user_interface/menu/sequence_menu.html) suggested independent thumbnail and waveform switches. Editors can quiet the timeline without changing the movie.
- Apple’s guidance on [toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars), [color](https://developer.apple.com/design/human-interface-guidelines/color) and [Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode) informed the compact Export action, semantic controls and restrained surrounding chrome. The track test requires at least 5.5∶1 for white text against solid video and audio fills. This does not measure every composited pixel.

## Component and workflow checks

All destructive scenarios used disposable fixtures. The working library, speech permission and system appearance settings stayed untouched.

| Area | Finding and response | Verification and scope |
| --- | --- | --- |
| Launch, sample, settings, shortcuts | The old compact toolbar hid Export. Reduced competing actions, made shortcut help scrollable and kept the native toolbar. | **Passed** in live windows and 12 hosted light/dark captures covering empty, compact, regular, settings, shortcuts and export. |
| Library, search, media, relink | Zero matches hid the control. Native search survives a hidden sidebar. Rejected imports and stale relinks release copied files. | **Passed** ⌘F, no matches, Escape, four items restored. Interface, Import, Location and DataProtection tests cover focus, cancellation and path boundaries. |
| Project and package lifecycle | Offload autosave, retain the newest edit, drain on switch and quit, preserve the revision after a pointer write fails. Keep Retry Save and Save a Copy available. | **Passed** Autosave, Library, History, Package tests and reopening a 1.0 sample. A conflict is recoverable. Two processes editing the same project simultaneously remain unsupported. |
| Timeline and inspector | Preserve selection on rejected edits, constrain retiming and still extensions, keep imported assets when lanes fill, show the first marker, disable unavailable Trim and retain zoom. | **Passed** Arrangement, Timeline, ProjectBounds, Workspace and Studio tests. Live split/undo, 150% zoom through timeline toggles and waveform switches. |
| Playback, rendering and color | Wait for a ready preview, detach observers, retain reverse direction on rebuild, allow retry after missing media. | **Passed** PlaybackDelivery, Motion, Render and Composition tests including restored media, transforms, transitions and decoded pixels. Live Edit, Color and Captions. |
| Music, voice, silence and speech | Keep shared mix and scan paths. Permission denial offers Settings. Recognition requests require on-device processing. | **Partial** Audio and Interface tests plus non-silent decoded output. Denial simulated. Granted speech and installed language models unverified. |
| Captions and delivery | Use the same frame-aligned movie window for summary, sound and sidecars. Bound late cues. Validate output before replacing files. | **Passed** Subtitle, Range, Delivery and Export tests including H.264, HEVC 4K60, ProRes 422 HQ, timing, cancellation, destination changes and full sample decode. |
| Saving under failure | Guard cleanup against symlinks, stale owners and replaced directories. Retry after simulated drive loss. | **Partial** Cleanup, DataProtection and Reliability tests passed for simulated errors, low space and removed folders. The host denied the temporary image mount. Real ENOSPC and physical disconnection remain open. |
| Scale and recovery | Reuse unchanged track content and limit the resolver to referenced assets. | **Passed** Scale tests with 360 edits and 1,003 assets resolving three sources, plus the 1,000-edit probes below. Sleep/wake unverified. |
| Install and release | Stage a verified replacement. Preserve the previous app until verification succeeds. | **Passed locally** Release tests and installer scenarios covering fresh install, replacement, retained and discarded rollback, injected signature failure with original restored, invalid bundle and unrelated or linked target refusal. |
| Network services and accounts | No app server, network client, account, remote database, updater or external package dependency. | **Not applicable** for API failures, authentication, service migrations and network retries. Local file permissions and system speech services remain relevant. |

## Toolchain and security

This is a Swift tools 6.0 package compiled with Swift 6.4 and Xcode 27.1 on an Apple M6 running macOS 27.2.1. Reviewed [Swift 6.4](https://www.swift.org/blog/swift-6.4-released/), the [migration guide](https://www.swift.org/migration/documentation/migrationguide/), [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_1-release-notes) and [Apple’s macOS security bulletin](https://support.apple.com/en-us/149521). There were no third-party dependencies to upgrade. Retained the compiler, macOS 15 minimum and project format. The new save coordinator uses Swift’s Synchronization.Mutex to share a single write result with a racing close. The native AppKit search field gives explicit first responder control. A newer-only rendering stack would require a second path on older systems. Revisit after profiling real long-form media.

The highest-impact finding was file deletion after a staging directory was replaced or redirected. Live cleanup and crash recovery now check parent identity, ownership and expected names before acting. An inaccessible folder can leave a hidden partial file until a safe retry. The installer stages on the same volume, refuses unrelated destinations and restores the original on failed verification. Use a trusted bundle and verify the expected signing team and published hash separately. A locally valid signature alone cannot establish provenance.

The review covered imports, packages, project bounds, conflicts, permissions, runtime services, changed source and release contents. No credentials were found in those checks. The archive contains the executable, icon, property list and signature. No private fixtures, log files or embedded libraries. The app has hardened runtime, no additional entitlements and no App Sandbox. It runs with the user's file access. The public ZIP is **Apple Development signed, without Developer ID or notarization**. Gatekeeper may block downloads on a different Mac. Follow [Apple’s notarization process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/) before broad consumer distribution.

## Test evidence and performance

The 1.1 baseline had 97 discovered tests across 20 suites. Pass 042 ran 12 Python planner tests, a focused Swift check and both default Swift suites with 131 tests discovered across 27 suites. Four Swift checks are opt-in. The debug command took 4.1 s and the optimized command with warnings as errors took 30.1 s including build time. Swift test execution took 3.31 s and 3.06 s respectively. A separate optimized run of 20 tests in 16.20 s included the layout probe, captures and delivery evidence. The hour test and disk image check are reported separately.

The original full-disk fixture could continue after a failed mount. Its result was discarded. The corrected test requires a successful mount, a different volume and a tiny capacity before writing. It stopped at permission denied on this host. Simulated space failures passed. See the [commands](../README.md) to repeat on a Mac with mount permission.

| Optimized, same computer | Before | After | Interpretation |
| --- | ---: | ---: | --- |
| Blank editor creation through hosted layout | 485 ms | 411 ms | Median of seven alternating runs per version after warm-up. Ranges 399–613 and 319–552 ms overlap. Excludes process launch and decode. |
| Median worst main actor gap during autosave | 49.6 ms | 3.6 ms | Three runs with 1,000 cuts, 1,000 unused assets and a 2 ms heartbeat. Total time including debounce stayed around 400 ms. |
| Seek and layout with 30 / 180 / 500 / 1,000 edits | 20.4 / 25.5 / 49.7 / 102.2 ms | 18.4 / 20.0 / 19.3 / 22.7 ms | Middle sample of 12 seeks at each load immediately before and after isolating track updates within 1.2. This measures layout, not playback FPS. |
| App bundle disk usage | 7,372 KiB | 8,160 KiB | Installed arm64 builds. Release ZIP 3,969,292 bytes. |

The hosted startup and autosave measurements preceded the final track optimization. With concurrent delivery and screenshot tests the 1,000-edit layout result rose to 38.1 ms. Do not infer smooth 60 Hz scrubbing at that load. After interaction with the signed sample, CPU time stayed at 3.40 seconds over a 14-second idle interval with 261,120 KiB resident. This is a short observation, separate from the endurance measurements.

## Package and installation

The release was built from `0d7b6e3`. The archive was expanded, checked against the expected bundle ID and signing team, and the executable compared byte for byte. That extracted bundle replaced 1.1.0 in `/Applications/ClipShadows.app`. No local installer rollback was retained. Saved work and application recovery revisions are independent of installer copies.

The signed app reopened the older Alpine Light package in an isolated library. In the installed app, splitting at six seconds changed four shots to five, Undo restored four, and the Edit, Color and Captions panes switched correctly. Marking the shot and exporting from 4 to 8 seconds produced 96 decoded 1920 × 1080 frames at 24 fps and 24 non-silent PCM blocks. Save and quit succeeded. An earlier candidate also produced 120 frames at 30 fps with an SRT cue from 650 to 3,600 ms. The optimized delivery check decoded the complete 288-frame practice movie and checked its editable package and subtitles.

[Release assets](https://github.com/ShadowfetchStudio/clipshadows/releases/tag/v1.2.0) · ZIP SHA-256 `50597d2cc828f5c5fc0524f7537a51e1b522f26b53b9a6279a0683c7e235ef07`

## Endurance

[EnduranceTests](../tests/EnduranceTests.swift) keeps an editor alive and runs a cycle about every six seconds. Each cycle splits one of 180 edits, exercises undo and redo, changes pages, edits captions, renames, saves, reopens, builds a three-minute composition and scans audio. Every tenth cycle exports and checks a one-second HD H.264 range. Fixtures are capped at 64 MiB and fewer than 100 paths. The preview player is off. This exercises the editing engine and explicit save path. Live playback, background autosave and controls have separate checks above.

| Engine build | Duration | Cycles / exports | Ordinary cycle ms median / p95 | Export cycle ms median / p95 | Explicit save ms median / p95 / max | Physical footprint MiB median / peak |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1.1 baseline | 3,600.02 s | 586 / 59 | 33.2 / 207.6 | 196.0 / 462.7 | 4.4 / 13.6 / 1,238.4 | 30.45 / 39.59 |
| Integrated 1.2 during development | 3,600.06 s | 587 / 59 | 36.3 / 89.3 | 195.7 / 449.7 | 5.0 / 16.6 / 270.4 | 29.70 / 164.74 |
| Final 1.2 optimized test build | 1,200.01 s | 197 / 20 | 37.5 / 56.5 | 190.0 / 241.2 | 5.4 / 12.3 / 77.4 | 27.39 / 36.22 |

All three runs passed. The second run began before the last workspace, zoom, retry, filename and lane changes. The third covers the final source. The runs overlapped each other and other builds, so comparison of individual timings is approximate. The first two had unusually slow ordinary cycles around the same time (7.33 and 5.23 seconds). Resident memory dropped and reads jumped on both processes. They recovered without intervention. The cause was not isolated. Explicit saves over 100 ms numbered seven, four and zero. The autosave change keeps work off the main actor but cannot guarantee faster disk writes.

Process samples about seven seconds apart showed no sustained footprint increase. First and last five-minute medians were 30.34 → 30.45, 26.78 → 28.02 and 27.77 → 27.39 MiB. Last sampled CPU times were 13.98, 13.66 and 4.72 seconds. Fixture sizes stayed below 1.31 MiB. These checks cannot rule out slow leaks over a working day.

## Next pass

Start with the [pass ledger](Passes.md) and [remaining risks](../.ai-learning/KNOWN_ISSUES.md). Repeat compact and standard captures after any workspace change. Verify on macOS 15, Intel hardware for source builds, a physical removable drive and with a person using assistive technology. No additional hardware was used for this review.
