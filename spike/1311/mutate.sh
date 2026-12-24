#!/usr/bin/env bash
# spike/1311/mutate.sh ROWS — TVI-WO-1311: each mutant row (tests/mutants.tsv format) on a git-archive copy of HEAD, its enable-<case>
# run by tests/1311/enable.sh; killed only when the case exits 1 with a FAIL line. Until tests/spike.sh registers the cases.
set -uo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tvi-1311}
w=$(mktemp -d "$scratch/mutate.XXXXXX"); mkdir "$w/base"; git -C "$here" archive HEAD | tar -x -C "$w/base"
echo "work $w head $(git -C "$here" rev-parse --short HEAD) load $(cut -d' ' -f1-3 /proc/loadavg) start $(date -u +%H:%M:%SZ)"
while IFS=$'\t' read -r id file old new tests; do
  rm -rf "$w/src"; cp -a "$w/base" "$w/src"
  python3 -I -c '
import sys
un = lambda t: "" if t == "(empty)" else t.encode().decode("unicode_escape")
p, old, new = sys.argv[1], un(sys.argv[2]), un(sys.argv[3])
s = open(p).read(); assert s.count(old) == 1, "anchor"; open(p, "w").write(s.replace(old, new))
' "$w/src/$file" "$old" "$new" || { echo "STALE $id"; continue; }
  rc=0; TVIBURI_TESTS=${tests#enable-} TVIBURI_SCRATCH=$w timeout 900 bash "$w/src/tests/1311/enable.sh" "$w/src" > "$w/$id.out" 2>&1 || rc=$?
  if [ $rc = 1 ] && grep -q '^FAIL ' "$w/$id.out"; then echo "killed $id"; else echo "SURVIVED $id (rc $rc)"; fi
done < "$1"
echo "end $(date -u +%H:%M:%SZ) load $(cut -d' ' -f1-3 /proc/loadavg)"
