# ClipShadows · ShadowCode Product Excellence Score

**Hypothesis** — Can an editor capture and retrieve a moment without losing focus?

Baseline `73b7433` to 1.7.1 build 13. [Measurements and limitations](CRUCIBLE_2026-12-17_R8.md).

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
| Reliability | 15 | 10 | Round 7 baseline | 11 | Both SRT and WebVTT exports compare the bytes on disk with the serialized captions before replacing a file. |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

[Final Cut Pro](https://support.apple.com/en-gb/guide/final-cut-pro/ver1632ec4a/mac) exposes sharing progress while editing continues. The existing Checking movie step now verifies a decodable end before Movie saved appears. A timed comparison remains pending.

- Engineering evidence comes from [round 8](CRUCIBLE_2026-12-17_R8.md). The initial signal 11 has no confirmed cause. Disconnected drives, relinking and the interval between verification and replacement still require testing.
- Design sample covers one repeated interaction. Search media already had focus before Command-F, so the shortcut remains inconclusive.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
