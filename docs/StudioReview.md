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
