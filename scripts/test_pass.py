#!/usr/bin/env python3
"""Exercise the regression planner without changing the repository or the real pass log."""
import importlib
from pathlib import Path
import unittest

planner = importlib.import_module("pass")


def entry(number, status, suites, files="Sources/ClipShadows/TimelineEditing.swift"):
    return (f"{number:03} · Fixture · 2026-01-01 · {status}\n\n"
            f"- **Regression** {suites}\n- **Files** {files}\n- **Next** Check edits.\n")


class PlannerTests(unittest.TestCase):
    timeline = {"Sources/ClipShadows/TimelineEditing.swift"}

    def test_more_recent_passes_rank_higher_when_evidence_matches(self):
        entries = [entry(1, "PASS", "ExportTests"), entry(2, "PASS", "TimelineTests")]
        self.assertEqual(planner.priorities(entries, self.timeline), ["TimelineTests", "ExportTests"])

    def test_new_test_file_takes_priority_without_history(self):
        files = {"tests/DeliveryTests.swift", "tests/Fixtures.swift"}
        self.assertEqual(planner.priorities([], files), ["DeliveryTests"])

    def test_latest_failure_is_checked_even_before_an_edit(self):
        entries = [entry(1, "FAIL", "TimelineTests")]
        self.assertEqual(planner.priorities(entries, set()), ["TimelineTests"])

    def test_prior_failure_outweighs_an_equal_recent_match_but_unrelated_work_does_not(self):
        entries = [entry(1, "FAIL", "TimelineTests"), entry(2, "PASS", "ExportTests")]
        self.assertEqual(planner.priorities(entries, self.timeline)[0], "TimelineTests")
        self.assertEqual(planner.priorities(entries, {"Sources/ClipShadows/RenderEngine.swift"}), [])

    def test_failure_in_a_test_only_pass_follows_the_source_fix(self):
        records = [entry(1, "FAIL", "RenderTests", "tests/RenderTests.swift"),
                   entry(2, "PASS", "CompositionTests, RenderTests", "Sources/ClipShadows/RenderEngine.swift")]
        files = {"Sources/ClipShadows/RenderEngine.swift"}
        self.assertEqual(planner.priorities(records, files)[0], "RenderTests")
        self.assertEqual(planner.relevant_history(records, files), [records[1], records[0]])
        self.assertEqual(planner.priorities(records, self.timeline), [])

    def test_missing_suites_are_not_run(self):
        self.assertEqual(planner.priorities([entry(1, "FAIL", "MissingTests")], set()), [])

    def test_project_records_can_guide_a_specific_edit(self):
        entries = planner.LOG.read_text(encoding="utf-8").split("\n## ")[1:]
        self.assertTrue(entries)
        result = planner.priorities(entries, {"Sources/ClipShadows/RenderEngine.swift"})
        self.assertIn("RenderTests", result)
        self.assertTrue(all((Path("tests") / (suite + ".swift")).is_file() for suite in result))

    def test_public_notes_reject_machine_details_and_multiple_lines(self):
        for text in ["Example\n## forged note", "/Users/example/file", "/Volumes/example",
                     "github_pat_example", "token ghp_example", "PRIVATE KEY"]:
            self.assertFalse(planner.public_note(text))
        self.assertTrue(planner.public_note("A moved clip retained its in and out points."))


if __name__ == "__main__":
    unittest.main()
