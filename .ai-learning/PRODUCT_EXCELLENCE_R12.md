# ClipShadows · ShadowCode Product Excellence Score

**Hypothesis** — Can an editor capture and retrieve a moment without losing focus?

Baseline `9807758` to 1.7.1 build 17. [Measurements and limitations](CRUCIBLE_2026-12-17_R12.md).

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

Steps are counted inputs from `WorkflowTests.fiveCoreJobs` (store calls behind each command, isolated library, three runs each). Times are app-side command latency, not human task time. All runs completed without mistakes.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Start an edit | 3 steps · 13.8–34.0 ms | 3 · 7.9–13.8 ms | 0 (reopens) · 0.7–0.8 ms | 0 · 0.3–0.5 ms |
| Mark and name a frame | 4 · 0.1 ms | 4 · 0.1–0.7 ms | 4 · ≤0.1 ms | 4 · ≤0.1 ms |
| Find that frame during review | 3 · 0.3–20.0 ms | 3 · 0.2–0.9 ms | 3 · 0.1–7.0 ms | 3 · 0.1 ms |
| Refine and undo a cut | 5 · 0.1–0.3 ms | 5 · 0.1 ms | 5 · 0.5 ms | 5 · 0.1 ms |
| Export the chosen range (ProRes) | 9 · ≤0.1 ms + render 668–902 ms | 9 · 1.2–1.3 ms + render 298–403 ms | 9 · ≤0.1 ms + render 555–609 ms | **7** · 0.1 ms + render 224–249 ms |
| Total steps | 24 | 24 | 21 | **19** |

Render times vary with concurrent load on the shared machine and are not attributed to this change.

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | pending | Counted baseline only | pending | Returning export 9 to 7 steps. Human timing pending |
| Usability | 20 | pending | | pending | |
| Reliability | 15 | 14 | Round 11 baseline | 14 | An interrupted restore keeps the displaced file beside the export. No change to this cap-15 score without wider evidence. |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

[Final Cut Pro](https://support.apple.com/en-gb/guide/final-cut-pro/ver1632ec4a/mac) keeps share destination settings between exports. ClipShadows now reopens the Export sheet with the last format, output and caption choices. Canvas and frame rate stay with the project. A timed comparison remains pending.

- Engineering evidence comes from [Round 12](CRUCIBLE_2026-12-17_R12.md). The interrupted restore was reproduced on a locked file and a detached APFS image. Physical disconnect during encoding still needs coverage.
- Design sample is a counted command walkthrough, not observed use. Find in Timeline forgets its query on relaunch, so returning users retype it.
- Clean-account and human-timed runs of all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
