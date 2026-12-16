#!/usr/bin/env python3
"""Use previous fixes to prioritize regression tests, then record a full check."""
import argparse
import datetime
import os
from pathlib import Path
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
LOG = ROOT / "docs" / "Passes.md"
os.chdir(ROOT)


def changed():
    def paths(*args):
        return subprocess.check_output(["git", *args, "-z"]).decode().split("\0")
    head = subprocess.run(["git", "rev-parse", "--verify", "--quiet", "HEAD"],
                          stdout=subprocess.DEVNULL).returncode == 0
    files = paths("ls-files", "--others", "--exclude-standard")
    files += paths("diff", "--name-only", "HEAD") if head else paths("ls-files")
    return {f for f in files if re.fullmatch(r"(Sources|tests|scripts|Resources)/[\w/.-]+|Package\.swift", f)}


def field(section, label):
    match = re.search(r"^- \*\*" + label + r"\*\* (.+)$", section, re.M)
    return match[1] if match else ""


def public_note(text):
    return not re.search(r"[\r\n]|/Users/|/Volumes/|github_pat_|gh[pousr]_|PRIVATE KEY|"
                         r"\b(?:sk-|AKIA)[A-Za-z0-9_-]{16,}", text, re.I)


def known_suite(suite):
    return bool(re.fullmatch(r"\w+Tests", suite) and (ROOT / "tests" / (suite + ".swift")).is_file())


def evidence(sections, files):
    """Connect a failing test-only pass to the implementation fixed in a later pass."""
    linked = set()
    for age, section in enumerate(reversed(sections)):
        touched = set(field(section, "Files").split(", "))
        matches = len(files & touched)
        suites = {s for s in field(section, "Regression").split(", ") if known_suite(s)}
        failure = section.splitlines()[0].endswith(" · FAIL")
        if matches:
            linked.update(suites)
        elif failure and suites & linked:
            suites &= linked
            matches = 1
        if matches or (failure and age == 0 and not files):
            score = matches * (3 if failure else 1) / (age + 1)
            if failure and age == 0:
                score += 100
            yield section, suites, score


def relevant_history(sections, files):
    return [section for section, _, _ in evidence(sections, files)]


def priorities(sections, files):
    scores = {}
    for path in files:
        if path.startswith("tests/") and path.endswith(".swift") and known_suite(Path(path).stem):
            scores[Path(path).stem] = 50
    for _, suites, score in evidence(sections, files):
        for suite in suites:
            scores[suite] = scores.get(suite, 0) + score
    return sorted(scores, key=lambda s: (-scores[s], s))[:3]


def descendants(pid):
    """Every process below pid. SwiftPM starts its test helper in a new process group."""
    table = subprocess.run(["ps", "-axo", "pid=,ppid="], stdout=subprocess.PIPE, text=True).stdout
    children = {}
    for line in table.splitlines():
        child, parent = map(int, line.split())
        children.setdefault(parent, []).append(child)
    found, queue = [], [pid]
    while queue:
        for child in children.get(queue.pop(), []):
            found.append(child)
            queue.append(child)
    return found


def run(command, timeout=None):
    print("$", " ".join(command), flush=True)
    before = time.monotonic()
    limit = timeout or float(os.environ.get("CS_CHECK_TIMEOUT", "2400"))
    proc = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    try:
        output, _ = proc.communicate(timeout=limit)
        status = proc.returncode
    except subprocess.TimeoutExpired:
        # A hung test must fail the check, and must not leave its helper running.
        for pid in [*reversed(descendants(proc.pid)), proc.pid]:
            try:
                os.kill(pid, 9)
            except ProcessLookupError:
                pass
        output, _ = proc.communicate()
        output += f"\nStopped after {limit:.0f} seconds without finishing."
        status = 124
    if status:
        print(output, file=sys.stderr)
    else:
        print("\n".join(output.rstrip().splitlines()[-3:]))
    return status, output, time.monotonic() - before


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["plan", "check", "record"])
    for key in ("title", "problem", "fix", "evidence", "next"):
        parser.add_argument("--" + key)
    parser.add_argument("--suite", action="append", default=[], help="Repeat for each regression suite")
    parser.add_argument("--release", action="store_true", help="Also test the optimized build with warnings as errors")
    parser.add_argument("--file", action="append", default=[], help="Plan for a repository file before editing it")
    args = parser.parse_args()
    previous = LOG.read_text() if LOG.exists() else ""
    sections = previous.split("\n## ")[1:]
    if args.file and args.mode != "plan":
        parser.error("--file is for planning only. Verification uses the actual changes.")
    files = set(args.file) if args.file else changed()
    if sections:
        print("Last pass →", sections[-1].splitlines()[0])
        print("Follow up →", field(sections[-1], "Next"))
    clean_plan = args.mode == "plan" and not files and bool(sections)
    if clean_plan:
        # Preserve failure links and edited-test priority on the first run after a
        # commit. Do not attribute old paths to new check or record operations.
        files = set(filter(None, field(sections[-1], "Files").split(", ")))
        print("Clean tree → ranking checks for the last pass. Use --file to preview another edit.")
    priority = priorities(sections, files)
    if clean_plan and not priority:
        priority = [s for s in field(sections[-1], "Regression").split(", ") if known_suite(s)][:3]
    print("Prioritize →", ", ".join(priority) or "Full suite")
    if args.mode == "plan":
        relevant = relevant_history(sections, files)
        for section in relevant[:3]:
            print("Related →", section.splitlines()[0])
            print("  ", field(section, "Problem"))
            if field(section, "Change"):
                print("   Change →", field(section, "Change"))
        if files & {"scripts/pass.py", "scripts/test_pass.py"}:
            print("Planner check → python3 -B scripts/test_pass.py")
        if priority:
            print("Quick check → swift test --filter '" + "|".join(priority) + "'")
        return 0
    if args.mode == "record":
        for key in ("title", "problem", "fix", "evidence", "next"):
            if not (getattr(args, key) or "").strip():
                parser.error("record requires --" + key)
        if not args.suite:
            parser.error("record requires a --suite that protects this fix")
        for value in (args.title, args.problem, args.fix, args.evidence or "", args.next):
            if not public_note(value):
                parser.error("Keep records to one line per field, without private paths or credentials.")
    for suite in args.suite:
        if not known_suite(suite):
            parser.error("Unknown suite " + suite)

    # Tests run through ci-test.sh, which flushes every line and names any test that stalls.
    swift_test = ["scripts/ci-test.sh"]
    checks = [("planner", [sys.executable, "-B", "scripts/test_pass.py"])]
    suites = list(dict.fromkeys(args.suite + priority))
    if suites:
        checks.append(("focused", [*swift_test, "--filter", "|".join(suites)]))
    checks += [("full", swift_test),
               ("resources", ["plutil", "-lint", "Resources/Info.plist", "Resources/ClipShadows.entitlements"]),
               ("diff", ["git", "diff", "--check"]), ("index", ["git", "diff", "--cached", "--check"])]
    if args.release:
        checks.append(("release", [*swift_test, "-c", "release", "-Xswiftc", "-warnings-as-errors"]))
    report = []
    failures = []
    for label, cmd in checks:
        status, output, elapsed = run(cmd)
        match = re.search(r"Test run with (\d+) tests? ", output)
        if label in ("focused", "full", "release") and (not match or int(match[1]) == 0):
            status = 1
        if label == "planner":
            match = re.search(r"Ran (\d+) tests?", output)
            if not match or int(match[1]) == 0:
                status = 1
        count = " " + match[1] + " tests" if match else ""
        report.append(f"{label}{count} {'failed' if status else 'passed'} ({elapsed:.1f}s)")
        if status:
            failures = sorted(set(re.findall(r"Suite (\w+Tests) failed", output)))
            break
    if args.mode == "record":
        LOG.parent.mkdir(exist_ok=True)
        today = datetime.datetime.now(datetime.timezone.utc).date()
        with LOG.open("a", encoding="utf-8") as log:
            if not previous:
                print("# Improvement passes\n\nRun `python3 scripts/pass.py plan` before editing. "
                      "The most recent follow-up and earlier tests for changed files guide the next check.", file=log)
            print(f"\n## {len(sections)+1:03} · {args.title} · {today} · {'FAIL' if status else 'PASS'}\n", file=log)
            for name, value in [("Problem", args.problem), ("Change", args.fix),
                                ("Evidence", args.evidence), ("Checks", ", ".join(report)),
                                ("Regression", ", ".join(sorted(set(failures + args.suite)))),
                                ("Files", ", ".join(sorted(p for p in files if public_note(p)))), ("Next", args.next)]:
                if value:
                    print(f"- **{name}** {value}", file=log)
    print(", ".join(report))
    return status


if __name__ == "__main__":
    sys.exit(main())
