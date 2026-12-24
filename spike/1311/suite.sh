#!/usr/bin/env bash
# spike/1311/suite.sh [probe|plain] — TVI-WO-1311 stage (1): the whole suite (tests/spike.sh, group "all") on a scratch copy of HEAD.
#   probe  spike/1311/probe/patch.py patched in: each case's CLOCKOFF and OSCCLEAR lines are what the ruling's rules would judge
#          there. It is also the control: the probes log, and drop an unclocked access exactly as the bus lock does, so no
#          verdict may move against main's.
# Under the Tviburi suite lock (~/.cache/tvi-architect/suite.lock, flock -o). Output: $TVIBURI_SCRATCH/suite-<v>/ (default
# /scratch/forge/tvi-1311): run.txt, and the suite's own per-case directories.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
v=${1:-probe}
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tvi-1311}
out=$scratch/suite-$v; mkdir -p "$out"
src=$(mktemp -d "$scratch/src-$v.XXXXXX")
git -C "$here" archive HEAD | tar -x -C "$src"
[ "$v" = plain ] || python3 -I "$here/spike/1311/probe/patch.py" "$src" > "$out/patch.txt"
{ echo "src $src head $(git -C "$here" rev-parse --short HEAD)"
  echo "memavail $(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo) GiB load $(cut -d' ' -f1-3 /proc/loadavg) start $(date -u +%H:%M:%SZ)"; } > "$out/run.txt"
TVIBURI_TESTS=all TVIBURI_SCRATCH=$out flock -o "$HOME/.cache/tvi-architect/suite.lock" "$here/tests/spike.sh" "$src" >> "$out/run.txt" 2>&1 || echo "suite exit $?" >> "$out/run.txt"
echo "suite done $(date -u +%H:%M:%SZ) load $(cut -d' ' -f1-3 /proc/loadavg)" >> "$out/run.txt"
