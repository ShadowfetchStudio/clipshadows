# Improvement backlog

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). Time the five jobs with AX actions against an isolated app copy, then remember the last Find in Timeline query across a relaunch. Detach a disposable volume while the encoder still holds the staged movie.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). Interrupt rollback on a disposable volume and verify staged content survives cleanup. Both the earlier file and the new export must remain recoverable.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). Repeat the rename race on exFAT and HFS+ volumes, which cannot swap names atomically. Keep the newer file and the staged export, and never let cleanup remove a displaced file.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). Repeat on a disposable external volume while rendering is in progress. Verify no file is published into a replacement path and the prior export survives.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Repeat the combined screenshot and export workload under a sanitizer. Preserve a symbolicated trace on any failure and verify original output after interruption.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Disconnect a disposable volume after the last sample but before publication. Reject an unverifiable result and preserve the previous file and recovery options.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Interrupt a generated movie after writing its header and before the final sample. Require a decodable final frame and unchanged destination bytes on rejection.

**Round 5 · 1.7.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). [Five follow-up experiments](LEARNING_LOOP.md) include a decision check for each pass. Interrupted finalization and ambiguous duplicate filenames remain untested here.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

Ordered by value. Verify each against the code before starting.

1. Profile AVAssetWriter finalization in isolation and under concurrent encoding. Record wait times separately from editing and search. Test large project libraries with two revisions each.
2. Check VoiceOver order, Full Keyboard Access, Increase Contrast and Reduce Transparency at compact size. Exercise a mounted full test volume on a host that permits it.
3. Reverse playback: test `canPlayReverse` on real H.264/HEVC sources; if false is common, decode a reverse cache for J at 1×.
4. Hold-K-and-tap-J/L for single-frame shuttle steps (onKeyPress with phases on the timeline).
5. Developer ID signing, notarization and stapling in `scripts/install.sh` or a release script.
6. Profile sustained 4K playback with real long-form sources (carried over since pass 018).
7. Measure visible-lane rendering during continuous scrubbing. Keep the existing native chrome unless a change improves reading or interaction.
