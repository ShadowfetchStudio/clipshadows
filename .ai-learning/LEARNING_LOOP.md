# ClipShadows continuous review

**[Round 13 · 1.7.1 build 18](CRUCIBLE_2026-12-17_R13.md)** · Try the Finder shortcut by keyboard after disconnecting and remounting external storage. Verify the message with VoiceOver and confirm no stale substitute opens.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · Compare locating the latest export before and after project reopening. Consider a per-project record of successful exports that handles moved or missing files safely.

**Round 12 · 1.7.1 build 17** · [Review](CRUCIBLE_2026-12-17_R12.md). Time the five jobs with AX actions against an isolated app copy, then remember the last Find in Timeline query across a relaunch. Detach a disposable volume while the encoder still holds the staged movie.

**Round 11 · 1.7.1 build 16** · [Review](CRUCIBLE_2026-12-17_R11.md). Interrupt rollback on a disposable volume and verify staged content survives cleanup. Both the earlier file and the new export must remain recoverable.

**Round 10 · 1.7.1 build 15** · [Review](CRUCIBLE_2026-12-17_R10.md). Repeat the rename race on exFAT and HFS+ volumes, which cannot swap names atomically. Keep the newer file and the staged export, and never let cleanup remove a displaced file.

**Round 9 · 1.7.1 build 14** · [Review](CRUCIBLE_2026-12-17_R9.md). Repeat on a disposable external volume while rendering is in progress. Verify no file is published into a replacement path and the prior export survives.

**Round 8 · 1.7.1 build 13** · [Review](CRUCIBLE_2026-12-17_R8.md). Repeat the combined screenshot and export workload under a sanitizer. Preserve a symbolicated trace on any failure and verify original output after interruption.

**Round 7 · 1.7.1 build 12** · [Review](CRUCIBLE_2026-12-17_R7.md). Disconnect a disposable volume after the last sample but before publication. Reject an unverifiable result and preserve the previous file and recovery options.

**Round 6 · 1.7.1 build 11** · [Review](CRUCIBLE_2026-12-17_R6.md). Interrupt a generated movie after writing its header and before the final sample. Require a decodable final frame and unchanged destination bytes on rejection.

Run `python3 -B .ai-learning/loop.py` from the project root to see the next experiments. Start with the first unresolved user risk. Read the cited evidence and [existing lessons](LEARNINGS.md) before changing code. Priority reflects the latest evidence for each case. This plan is separate from the two human scorecards.

## Run a review

1. Repeat the failure or measure a baseline with generated data and isolated storage. Record hardware, load, build and the success condition. Keep credentials, local paths and personal media out of notes.
2. Add a failing regression, make one change and repeat it. Check a neighboring workflow for unintended effects. Preserve failed approaches and the reason a change helped or was rejected.
3. Record the results in a new Markdown file here. Separate direct observations from explanations that still need testing. Include the command, fixture size, distribution, limitations, rollback condition and next comparison.
4. Run `python3 -B .ai-learning/loop.py --draft` and save stdout as a new JSONL draft in workspace scratch. It clears values, results and evidence, carries forward planned experiments and sets the checked-out revision. Use the revision actually tested and describe any uncommitted change in the note.
5. Complete each row. Cite a local Markdown filename in `evidence`. Record a nonnegative measurement or `null` when unmeasured. Set status to `blocked`, `regressed`, `open`, `pending` or `passed`. Give a specific lesson, next intervention and check that could rule it out. Add a new case on its own row when a different risk emerges.
6. Run `python3 -B .ai-learning/loop.py --append "$DRAFT"` with DRAFT pointing to the reviewed file. Inspect the Git diff and rerun the plan. Keep the notes and measurements in the same commit. CI validates structure and runs the regression tests. It does not certify that an observation is true.

## How results change the next run

Each blocked fixture stays visible until a measured pass matches its metric, unit, direction and fixture. A pass on a second fixture cannot clear the first. Use the listed round and note to recover the original conditions. A numerical change in the wrong direction prompts a repeat under matched conditions. It does not prove a regression by itself. A changed metric, unit, direction or fixture suppresses the delta. Use a new fixture label for a different workload, test duration, sample size, host class or profile. Do not remove or rename a case to clear its history. Keep skipped cases pending. Only humans assign product and release scores.

## Five experiments from round 4

| Pass | Improvement to investigate | Check before adopting it |
| --- | --- | --- |
| Destruction | Stop export at first frame, midway and just before finalization with an existing destination. | Verify the original file and project hashes and reopen the edit. |
| Reconstruction | Relink two clips with identical names and different durations. | Reject ambiguous automatic relinks and verify Undo restores the original references. |
| Acceleration | Benchmark cold and cached reopen independently on the same 13,333-clip project. | Check peak memory, tail frame color and audio before changing thumbnail caching. |
| Refinement | Use the keyboard to add, name, search and revisit a frame marker after hiding the timeline. | Compare playhead timestamp, focus and steps before and after Undo. |
| Certification | Export a selected range with variable-frame-rate media on the minimum supported OS. | Decode first and last frames and compare audio boundaries after copying the movie. |

[Round 4 evidence](CRUCIBLE_2026-12-16_R4.md) · [Append-only observations](experiments.jsonl) · [Open work](IMPROVEMENT_BACKLOG.md)

## Five experiments from round 5

[Evidence and remaining risks](CRUCIBLE_2026-12-16_R5.md). Run the ranked plan first to see any earlier blockers.

| Pass | Next experiment | Decision check |
| --- | --- | --- |
| Destruction | Cancel an export while the last frame is being written to an existing destination. | Hash the original movie before and after cancellation and inspect temporary output. |
| Reconstruction | Try relinking a project to two sources with the same basename but different frame rates. | Require an explicit choice on ambiguity and check undo restores every source reference. |
| Acceleration | Separate project parsing from waveform and thumbnail regeneration during cold and cached reopen. | Keep decoded tail color and audio assertions and reject higher peak memory for a marginal speedup. |
| Refinement | Hide the timeline with a selected marker and navigate back by keyboard after a search. | Check the playhead, selection and spoken marker name before and after reopening. |
| Certification | Export a variable-rate source around a one-frame trim on the oldest supported system. | Compare the first and last decoded frame and audio duration against a reference. |
