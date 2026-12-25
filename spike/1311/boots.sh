#!/usr/bin/env bash
# spike/1311/boots.sh [probe|plain] — TVI-WO-1311 stage (1): CI's enforcing ArduPilot boots (tests/1301/ci-enforcing.sh: Sentinel-02 HSI, Sentinel-03
# HSE, and the plant) on a release built from a scratch copy of HEAD, with spike/1311/probe/patch.py patched in unless `plain`. The probes log;
# no verdict may move. Output: $TVIBURI_SCRATCH/boots.XXXXXX (default /scratch/forge/tvi-1311).
set -uo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tvi-1311}
w=$(mktemp -d "$scratch/boots.XXXXXX"); mkdir -p "$w/src" "$w/rel"
git -C "$here" archive HEAD | tar -x -C "$w/src"
[ "${1:-probe}" = plain ] || python3 -I "$here/spike/1311/probe/patch.py" "$w/src" > "$w/patch.txt" || exit 9
echo "work $w head $(git -C "$here" rev-parse --short HEAD) memavail $(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo) GiB load $(cut -d' ' -f1-3 /proc/loadavg) start $(date -u +%H:%M:%SZ)"
img=$(sed -n 's/^IMAGE=//p' "$w/src/tests/spike.sh")
h=$(nice -n 10 ~/bin/capped-run --mem 8G -- --rm --network none -v "$w/src:/repo:ro" -v "$w/rel:/out" "$img" sh /repo/scripts/build-release /repo /out/release </dev/null 2>"$w/build.err" | grep -v '^capped-run:' | tail -1)
echo "release hash: $h"
TVIBURI_SCRATCH=$w bash "$w/src/tests/1301/ci-enforcing.sh" "$w/rel/release/tviburi-release.tar" "$h" </dev/null > "$w/enforcing.txt" 2>&1
echo "enforcing-exit=$? end $(date -u +%H:%M:%SZ) load $(cut -d' ' -f1-3 /proc/loadavg)"
