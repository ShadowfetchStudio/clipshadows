#!/usr/bin/env bash
# Run `swift test` so that a hang fails within minutes and says where it is.
#
# Piped output from a test process is block-buffered: a stalled run shows only the last full
# 16 KB, which names tests that were merely running, not the one that hung. Running under a
# pseudo-terminal flushes every line. If no line appears for CS_STALL_SECONDS (default 300) or
# the whole run exceeds CS_TEST_TIMEOUT (default 1500), the script lists the tests that started
# and never finished, samples every test process, stops the whole process tree (so no helper is
# left orphaned) and exits 124. Otherwise it exits with the status of `swift test`.
#
# Usage: scripts/ci-test.sh [swift test arguments...]
#   CS_TEST_LOG  keep the full log at this path (default: a temporary file)
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
stall="${CS_STALL_SECONDS:-300}"
limit="${CS_TEST_TIMEOUT:-1500}"
for value in "$stall" "$limit"; do
    if [[ ! "$value" =~ ^[1-9][0-9]*$ ]]; then echo "CS_STALL_SECONDS and CS_TEST_TIMEOUT must be whole seconds." >&2; exit 2; fi
done
log="${CS_TEST_LOG:-}"
if [[ -z "$log" ]]; then log="$(mktemp "${TMPDIR:-/tmp}/clipshadows-test.XXXXXX")"; fi
: > "$log"

# -F writes each line to the log as it arrives. The pseudo-terminal also reaches stdout.
script -q -F "$log" swift test "$@" < /dev/null &
runner=$!

descendants() {
    local child
    for child in $(pgrep -P "$1" 2>/dev/null); do
        descendants "$child"
        echo "$child"
    done
}

unfinished() {
    python3 - "$log" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
text = re.sub(r"\x1b\[[0-9;]*[A-Za-z]|\r|\^D", "", text)
started, finished = [], set()
for line in text.splitlines():
    match = re.search(r"Test (?:case )?(.+?) (started|passed|failed|skipped)\b", line)
    if not match or match[1] == "run" or match[1].startswith("run with"):
        continue
    if match[2] == "started":
        started.append(match[1])
    else:
        finished.add(match[1])
left = [name for name in dict.fromkeys(started) if name not in finished]
print("\n".join("  " + name for name in left) or "  (none reported)")
for line in text.splitlines():
    if "Time limit was exceeded" in line:
        print("  " + line.strip())
PY
}

stop() {
    local reason="$1" pids pid
    echo "::error::$reason"
    echo "Tests that started and did not finish:"
    unfinished
    pids="$(descendants "$runner")"
    for pid in $pids; do
        case "$(ps -o comm= -p "$pid" 2>/dev/null)" in
            *swiftpm-testing-helper*|*xctest*|*Tests*)
                echo "--- Stack sample of process $pid ($(ps -o comm= -p "$pid" | xargs basename)) ---"
                out="$log.sample-$pid"
                if sample "$pid" 3 -file "$out" >/dev/null 2>&1 || sudo -n sample "$pid" 3 -file "$out" >/dev/null 2>&1; then
                    sed -n '/^Call graph:/,/^Total number in stack/p' "$out" | head -n "${CS_SAMPLE_LINES:-600}"
                else
                    echo "(sample was not permitted)"
                fi
                ;;
        esac
    done
    # Stop the deepest processes first, so a helper cannot outlive swift test.
    for pid in $pids $runner; do kill -TERM "$pid" 2>/dev/null; done
    sleep 2
    for pid in $pids $runner; do kill -KILL "$pid" 2>/dev/null; done
    wait "$runner" 2>/dev/null
    echo "Full log: $log"
    exit 124
}

started=$(date +%s)
while kill -0 "$runner" 2>/dev/null; do
    sleep 1
    now=$(date +%s)
    quiet=$(( now - $(stat -f %m "$log") ))
    if (( now - started >= limit )); then stop "swift test ran longer than $limit seconds."; fi
    if (( quiet >= stall )); then stop "swift test printed nothing for $quiet seconds."; fi
done
wait "$runner"
