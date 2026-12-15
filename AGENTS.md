# Improving ClipShadows

Before editing, check `git status` and run `python3 scripts/pass.py plan`. With a clean checkout, the planner ranks checks for the last pass using earlier failures and changed tests. Review the most recent entry in [the pass log](docs/Passes.md) and relevant earlier failures. Before choosing a fix, pass one or more paths to see the specific regressions and earlier problems for that area.

```sh
python3 scripts/pass.py plan --file Sources/ClipShadows/HardwareExporter.swift
```

Preserve existing work. Use an isolated `CLIPSHADOWS_ROOT` for development and generated fixtures for testing. Keep imported media, project data, credentials and local paths out of commits.

For every improvement pass, add or strengthen a regression test first. Keep each suite in `tests/<SuiteName>Tests.swift`. Reproduce the defect, make the change, and run the following from the repository root.

```sh
python3 scripts/pass.py record --title "Short title" --problem "Observed behavior" \
  --fix "What changed and why" --suite LocationTests \
  --evidence "Reproduction or measured observation" --next "Most useful follow-up"
```

Replace the sample suite with the suite covering the change. Repeat `--suite` as needed. Add `--release` before publishing. Review the appended entry and commit it with the change. Keep failed entries and follow them with a corrective pass. For UI changes, inspect light and dark windows at the minimum width and make a real edit. For render changes, decode the result and check pixels, audio, timing and cancellation.

`check` runs verification without recording. The runner tests its own planner, prioritizes changed test files and ranks related fixes by recency and past failures. A successful focused check is followed by the full suite. Release verification runs the optimized tests with warnings treated as errors and decodes the full sample. It records only summaries, tracked code filenames and the notes you provide. It does not send telemetry or change the editor while people use it.

Verified project notes, known issues and the improvement backlog are in [.ai-learning/](.ai-learning/SESSION_HANDOFF.md).

## ShadowCode product review

For substantial workflow changes, update [the product scorecard](.ai-learning/PRODUCT_EXCELLENCE_1_5.md) before editing and after verification. Score workflow efficiency out of 25, usability 20, reliability 15, performance 15, visual craftsmanship 10, distinctive value 10 and accessibility 5. Feature count earns zero. Keep untested areas explicit. Preserve the original observations, compare five first-use and returning-user jobs, and report engineering, design and clean-install checks separately. Associate the next pass with a reproducible observation. Keep proposed advantages separate from measured outcomes.
