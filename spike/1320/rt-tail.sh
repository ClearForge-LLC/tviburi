#!/usr/bin/env bash
# spike/1320/rt-tail.sh ROW N OUT — TVI-WO-1320: one of t_mutverdict's memory rows (oom or oomrt), its edit applied to a
# `git archive HEAD` tree as tests/mutants.sh applies it, then tests/1308/pwr.sh's `second` case N times, every output kept.
# Per run: pwr.sh's rc, the case's container exit, each sign oomed reads (a *.oom file, OutOfMemoryException in renode.out),
# and the last lines of renode.out and of the case's stdout. Diagnostic only (plants.sh gives the verdicts, not why).
set -euo pipefail
row=$1 n=$2; out=$(mkdir -p "$3" && cd "$3" && pwd)
here=$(cd "$(dirname "$0")/../.." && pwd)
t=$out/tree; rm -rf "$t"; mkdir -p "$t"; git -C "$here" archive HEAD | tar -x -C "$t"
rows=$(awk '/^t_mutverdict\(\)/ { f = 1 } f && /^    local (cr|cs|oc)=/ { print }
            f && /^    printf .(oom|oomrt)\\t/ { p = 1 } p { print; if ($0 !~ /\\$/) p = 0 } f && /^}/ { exit }' "$here/tests/spike.sh")
r=$(bash -c "f() {
$rows
}; f" | awk -F'\t' -v r="$row" '$1 == r')
[ -n "$r" ] || { echo "no row $row" >&2; exit 2; }
python3 -I -c '
import sys
f, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
d = lambda x: x.replace("\\n", "\n")
s = open(f).read(); assert s.count(d(old)) == 1; open(f, "w").write(s.replace(d(old), d(new)))
' "$t/tests/1308/pwr.sh" "$(cut -f3 <<<"$r")" "$(cut -f4 <<<"$r")"
oc=$(grep -o 'tviburi-oom-[0-9]*' <<<"$r" | head -1 || true)
for i in $(seq "$n"); do
  w=$out/run$i; rm -rf "$w"; mkdir -p "$w"; rc=0
  TVIBURI_TESTS=second TVIBURI_SCRATCH=$w bash "$t/tests/1308/pwr.sh" "$t" >"$w/pwr.txt" 2>&1 || rc=$?
  [ -z "$oc" ] || podman rm -f "$oc" >/dev/null 2>&1 || true
  echo "== run $i: rc=$rc $(grep -h '^--- second' "$w/pwr.txt" | head -1)"
  echo "   sign files: $(cat "$w"/pwr.*/oom.*/*.oom 2>/dev/null | tr '\n' ' ')"
  echo "   OutOfMemoryException in renode.out: $(grep -c 'System\.OutOfMemoryException' "$w"/pwr.*/second/renode.out 2>/dev/null || echo none)"
  echo "   renode.out tail:"; tail -n 6 "$w"/pwr.*/second/renode.out 2>/dev/null | cut -c1-200 | sed 's/^/     /' || true
  echo "   stdout tail:"; tail -n 6 "$w"/pwr.*/second.stdout 2>/dev/null | cut -c1-200 | sed 's/^/     /' || true
done
