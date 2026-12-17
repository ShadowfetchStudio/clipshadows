# ClipShadows · ShadowCode Product Excellence Score

**Hypothesis** — Can an editor capture and retrieve a moment without losing focus?

Baseline `c43b7a5` to 1.7.1 build 10. [Measurements and limitations](CRUCIBLE_2026-12-16_R5.md).

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Start an edit | pending | pending | pending | pending |
| Mark and name a frame | pending | pending | pending | pending |
| Find that frame during review | pending | pending | pending | pending |
| Refine and undo a cut | pending | pending | pending | pending |
| Export the chosen range | pending | pending | pending | pending |

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | pending | | pending | |
| Usability | 20 | pending | | pending | |
| Reliability | 15 | 8 | Staging rejection | 8 | Hour sample, recovery paths still incomplete |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

- Engineering evidence comes from [round 5](CRUCIBLE_2026-12-16_R5.md). Interrupted finalization and ambiguous duplicate filenames remain untested here.
- Design sample covers one repeated interaction. Search media already had focus before Command-F, so the shortcut remains inconclusive.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
