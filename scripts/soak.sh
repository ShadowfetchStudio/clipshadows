#!/bin/bash
# Endurance run with process sampling. Generated media only.
#
#   scripts/soak.sh SECONDS [OUTPUT_DIR]      # up to 28800 seconds (eight hours)
#
# Runs EnduranceTests/sustainedEditing in an optimized build at nice 10. Every SAMPLE_SECONDS
# (default 10) it records resident memory, physical footprint, CPU time and load for the test
# process. OUTPUT_DIR (a new folder by default) receives cycles.csv, samples.csv, test.log and
# uptime.txt, then a summary with the footprint slope is printed. Exits with the test status.
set -u
secs=${1:?usage: scripts/soak.sh SECONDS [OUTPUT_DIR]}
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/clipshadows-soak.XXXXXX")}
every=${SAMPLE_SECONDS:-10}
cd "$(dirname "$0")/.."
mkdir -p "$out/tmp" "$out/root"
: > "$out/cycles.csv"
export TMPDIR="$out/tmp/" CS_TEST_ROOT="$out/root" CS_SOAK_SECONDS="$secs" CS_SOAK_LOG="$out/cycles.csv"
{ date; uptime; } > "$out/uptime.txt"
nice -n 10 swift test -c release --filter 'EnduranceTests/sustainedEditing' > "$out/test.log" 2>&1 &
runner=$!

descendants() {
    local kid
    for kid in $(pgrep -P "$1"); do echo "$kid"; descendants "$kid"; done
}

echo "elapsed_s,pid,resident_kib,footprint_kib,cpu_time,load1" > "$out/samples.csv"
start=$(date +%s)
while kill -0 "$runner" 2>/dev/null; do
    pid=""
    for p in $(descendants "$runner"); do
        case "$(ps -o comm= -p "$p" 2>/dev/null)" in *swiftpm-testing-helper*|*xctest*) pid=$p ;; esac
    done
    if [[ -n "$pid" ]]; then
        read -r rss cpu <<<"$(ps -o rss=,time= -p "$pid")"
        fp=$(footprint "$pid" 2>/dev/null | sed -nE 's/.*Footprint: ([0-9.]+) (KB|MB|GB).*/\1 \2/p' | head -1 |
             awk '{ m = ($2 == "MB") ? 1024 : ($2 == "GB") ? 1048576 : 1; printf "%d", $1 * m }')
        load=$(sysctl -n vm.loadavg | awk '{ print $2 }')
        echo "$(( $(date +%s) - start )),$pid,${rss:-},${fp:-},${cpu:-},$load" >> "$out/samples.csv"
    fi
    sleep "$every"
done
wait "$runner"; status=$?
{ date; uptime; echo "exit $status"; } >> "$out/uptime.txt"

python3 -B - "$out" <<'EOF'
import csv, statistics, sys
from pathlib import Path
d = Path(sys.argv[1])
cycles = list(csv.DictReader(open(d / "cycles.csv")))
rows = [r for r in csv.DictReader(open(d / "samples.csv")) if r["footprint_kib"]]
if not cycles or len(rows) < 3:
    sys.exit("Too few cycles or samples to summarize. See test.log.")
def q(values, p):
    v = sorted(values)
    return v[min(len(v) - 1, int((len(v) - 1) * p))]
ordinary = [float(c["total_ms"]) for c in cycles if c["export"] == "0"]
saves = [float(c["save_ms"]) for c in cycles]
print(f"{len(cycles)} cycles in {float(cycles[-1]['elapsed']):.0f} s")
print(f"ordinary cycle ms median {q(ordinary, .5):.1f} p95 {q(ordinary, .95):.1f} max {max(ordinary):.1f}")
print(f"explicit save ms median {q(saves, .5):.1f} p95 {q(saves, .95):.1f}, over 100 ms: {sum(s > 100 for s in saves)}")
pairs = [(float(r["elapsed_s"]), int(r["footprint_kib"]) / 1024) for r in rows if float(r["elapsed_s"]) >= 60]
if len(pairs) >= 3:
    xs, ys = zip(*pairs)
    mx, my = statistics.fmean(xs), statistics.fmean(ys)
    slope = sum((x - mx) * (y - my) for x, y in pairs) / (sum((x - mx) ** 2 for x in xs) or 1)
    first = [y for x, y in pairs if x < xs[0] + 300]
    last = [y for x, y in pairs if x > xs[-1] - 300]
    print(f"footprint MiB median {statistics.median(ys):.2f} peak {max(ys):.2f}, slope {slope * 3600:.2f} MiB/h, "
          f"first and last five-minute medians {statistics.median(first):.2f} -> {statistics.median(last):.2f}")
EOF
echo "Results in $out"
exit $status
