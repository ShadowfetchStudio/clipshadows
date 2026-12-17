# ClipShadows · ShadowCode Product Excellence Score

**Hypothesis** — Can an editor capture and retrieve a moment without losing focus?

82c2c56 → 1.7.1 build 18 · Apple M6 · macOS 27.2.1 · generated media · five interleaved optimized runs per revision. Run WorkflowTests.fiveCoreJobs with CS_WORKFLOW_BENCH=1. Each run passed. Times below are medians for scripted store actions. The two states simulate starting fresh and returning. Human timings, context switches, mistakes and recovery remain pending. Displayed zeroes reflect rounding.

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Start an edit | 3 actions / 9.5 ms | 3 actions / 10.7 ms | 0 actions / 0.4 ms | 0 actions / 0.6 ms |
| Mark and name a frame | 4 actions / 0.1 ms | 4 actions / 0.1 ms | 4 actions / 0.0 ms | 4 actions / 0.0 ms |
| Find that frame during review | 3 actions / 0.2 ms | 3 actions / 0.2 ms | 3 actions / 0.1 ms | 3 actions / 0.1 ms |
| Refine and undo a cut | 5 actions / 0.1 ms | 5 actions / 0.1 ms | 5 actions / 0.0 ms | 5 actions / 0.1 ms |
| Export the chosen range | 9 actions / 1.8 ms | 9 actions / 3.4 ms | 7 actions / 0.1 ms | 7 actions / 0.1 ms |

Rendering separately took 358.1 → 378.9 ms for a new edit and 256.4 → 253.6 ms on return. New-edit rendering was 5.8% slower in this sample. Repeat with an idle machine before attributing the change to this build. None of the five jobs measures finding a previous export.

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | pending | | pending | |
| Usability | 20 | pending | | pending | |
| Reliability | 15 | pending | | pending | |
| Performance | 15 | pending | | pending | |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | pending | | pending | |

## Review record

- Engineering, failure tests and performance — [Pass 084](../docs/Passes.md) and timings above
- Product design, native fit and accessibility — minimum-width editor and Library settings inspected in both appearances. Spoken navigation pending
- First use with clean settings and a returning user — pending
- Alternative, comparable task, source and date — [Final Cut Pro, locate a past export, 17 December 2026](CRUCIBLE_2026-12-17_R13.md)
- Security or data-loss blockers and distribution checks — pending
- Biggest remaining friction, discarded approach and next experiment — session-only movie shortcuts failed on reopen. Retest the saved shortcut after remounting a drive
