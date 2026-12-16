#!/usr/bin/env python3
"""Exercise the regression planner without changing the repository or the real pass log."""
from contextlib import redirect_stderr, redirect_stdout
import importlib
from io import StringIO
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest
from unittest.mock import Mock, patch

planner = importlib.import_module("pass")


def entry(number, status, suites, files="Sources/ClipShadows/TimelineEditing.swift"):
    return (f"{number:03} · Fixture · 2026-01-01 · {status}\n\n"
            f"- **Regression** {suites}\n- **Files** {files}\n- **Next** Check edits.\n")


class PlannerTests(unittest.TestCase):
    timeline = {"Sources/ClipShadows/TimelineEditing.swift"}

    def test_latest_unrelated_failure_cannot_displace_an_explicit_file(self):
        entries = [entry(1, "PASS", "TimelineTests"),
                   entry(2, "FAIL", "RenderTests, ExportTests, ImportTests", "Sources/ClipShadows/RenderEngine.swift")]
        self.assertEqual(planner.priorities(entries, self.timeline), ["TimelineTests"])
        self.assertIn("RenderTests", planner.priorities(entries, set()))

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

    def plan_output(self, records, *args):
        log = Mock()
        log.exists.return_value = True
        log.read_text.return_value = "# Test history\n\n## " + "\n## ".join(records)
        stdout = StringIO()
        with patch.object(planner, "LOG", log), patch.object(planner, "changed", return_value=set()), \
                patch.object(planner.sys, "argv", ["pass.py", "plan", *args]), redirect_stdout(stdout):
            self.assertEqual(planner.main(), 0)
        return stdout.getvalue()

    def test_clean_plan_keeps_the_failure_when_four_suites_cover_the_fix(self):
        records = [entry(1, "FAIL", "WorkspaceTests", "tests/WorkspaceTests.swift"),
                   entry(2, "PASS", "ArrangementTests, HistoryTests, SubtitleTests, WorkspaceTests",
                         "Sources/ClipShadows/StudioSupport.swift, tests/WorkspaceTests.swift")]
        plan = self.plan_output(records)
        self.assertIn("Prioritize → WorkspaceTests,", plan)
        self.assertIn("Related → 001 · Fixture · 2026-01-01 · FAIL", plan)
        self.assertIn("Related → 002 · Fixture · 2026-01-01 · PASS", plan)
        unrelated = self.plan_output(records, "--file", "Sources/ClipShadows/RenderEngine.swift")
        self.assertIn("Prioritize → Full suite", unrelated)
        self.assertNotIn("WorkspaceTests", unrelated)

    def test_clean_plan_supports_old_records_without_file_lists(self):
        records = [entry(1, "PASS", "MissingTests, TimelineTests", "")]
        self.assertIn("Prioritize → TimelineTests", self.plan_output(records))

    def test_planner_edits_suggest_the_planner_check(self):
        self.assertIn("python3 -B scripts/test_pass.py",
                      self.plan_output([entry(1, "PASS", "WorkspaceTests", "scripts/pass.py")]))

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


class HangTests(unittest.TestCase):
    """A stalled test run must fail within its limit, name what was running and leave nothing behind."""

    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.helper = self.dir / "helper.pid"

    def fake_swift(self, body):
        # Like SwiftPM, start the helper in its own session so a process-group kill misses it.
        script = self.dir / "swift"
        script.write_text(f"#!/bin/sh\nset -m\nsleep 60 &\necho $! > '{self.helper}'\nset +m\n" + body)
        script.chmod(0o755)

    def assertHelperStopped(self):
        pid = int(self.helper.read_text())
        for _ in range(50):
            if subprocess.run(["kill", "-0", str(pid)], stderr=subprocess.DEVNULL).returncode:
                return
            time.sleep(0.1)
        os.kill(pid, 9)
        self.fail("The test helper outlived the stopped run.")

    def test_check_timeout_stops_the_whole_process_tree(self):
        self.fake_swift("sleep 60\n")
        start = time.monotonic()
        with redirect_stdout(StringIO()), redirect_stderr(StringIO()):
            status, output, _ = planner.run([str(self.dir / "swift"), "test"], timeout=1)
        self.assertEqual(status, 124)
        self.assertLess(time.monotonic() - start, 15)
        self.assertIn("Stopped after 1 seconds", output)
        self.assertHelperStopped()

    def ci(self):
        env = dict(os.environ, PATH=f"{self.dir}:{os.environ['PATH']}", CS_STALL_SECONDS="2",
                   CS_TEST_TIMEOUT="30", CS_TEST_LOG=str(self.dir / "test.log"))
        return subprocess.run([str(Path(__file__).with_name("ci-test.sh"))], env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, timeout=60)

    def test_ci_run_names_the_stalled_test_and_stops_its_helper(self):
        self.fake_swift("echo '◇ Test quick() started.'\necho '✔ Test quick() passed after 0.001 seconds.'\n"
                        "echo '◇ Test hangs() started.'\nsleep 60\n")
        result = self.ci()
        self.assertEqual(result.returncode, 124, result.stdout)
        unfinished = result.stdout.split("did not finish:", 1)[1]
        self.assertIn("hangs()", unfinished)
        self.assertNotIn("quick()", unfinished)
        self.assertHelperStopped()

    def test_ci_run_streams_and_keeps_the_exit_status(self):
        self.fake_swift("echo '✔ Test run with 1 test passed.'\nkill $(cat " + str(self.helper) + ")\nexit 3\n")
        result = self.ci()
        self.assertEqual(result.returncode, 3, result.stdout)
        self.assertIn("Test run with 1 test passed", result.stdout)


if __name__ == "__main__":
    unittest.main()
