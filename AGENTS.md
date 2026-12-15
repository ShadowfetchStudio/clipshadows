# Improving ClipShadows

Before editing, check `git status` and run `python3 scripts/pass.py plan`. Review the most recent entry in [the pass log](docs/Passes.md) and relevant earlier failures. Preserve existing work. Use an isolated `CLIPSHADOWS_ROOT` for development and generated fixtures for testing. Keep imported media, project data, credentials and local paths out of commits.

For every improvement pass, add or strengthen a regression test first. Keep each suite in `tests/<SuiteName>Tests.swift`. Reproduce the defect, make the change, and run the following from the repository root.

```sh
python3 scripts/pass.py record --title "Short title" --problem "Observed behavior" \
  --fix "What changed and why" --suite LocationTests \
  --evidence "Reproduction or measured observation" --next "Most useful follow-up"
```

Replace the sample suite with the suite covering the change. Repeat `--suite` as needed. Add `--release` before publishing. Review the appended entry and commit it with the change. Keep failed entries and follow them with a corrective pass. For UI changes, inspect light and dark windows at the minimum width and make a real edit. For render changes, decode the result and check pixels, audio, timing and cancellation.

`check` runs verification without recording. The runner weights overlapping files by recency, prioritizes previously failing suites and always follows a successful focused check with the full suite. It records only summaries, tracked code filenames and the notes you provide. It does not send telemetry or change the editor while people use it.
