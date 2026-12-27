#!/usr/bin/env bash
# spike/1320/rt-tail.sh ROWS N OUT — TVI-WO-1320: t_mutverdict's memory rows (ROWS: oom, oomrt or oom,oomrt), each row's edit
# applied to its own `git archive HEAD` tree as tests/mutants.sh applies it, then the row's test, pwr-second, through
# tests/spike.sh as mutants.sh runs it, the rows interleaved, N rounds, every output kept. Per run: spike.sh's rc, each sign
# oomed reads, found as it finds them (outs' grep over spike.*: a *.oom file; OutOfMemoryException in a renode.out), the bare
# `Out of memory.` line, and the last lines of renode.out and the case's stdout. Diagnostic only.
set -euo pipefail
rows=${1//,/ } n=$2; out=$(mkdir -p "$3" && cd "$3" && pwd)
here=$(cd "$(dirname "$0")/../.." && pwd)
lines=$(awk '/^t_mutverdict\(\)/ { f = 1 } f && /^    local (cr|cs|oc)=/ { print }
             f && /^    printf .(oom|oomrt)\\t/ { p = 1 } p { print; if ($0 !~ /\\$/) p = 0 } f && /^}/ { exit }' "$here/tests/spike.sh")
two=$(bash -c "f() {
$lines
}; f")
for row in $rows; do
  r=$(awk -F'\t' -v r="$row" '$1 == r' <<<"$two"); [ -n "$r" ] || { echo "no row $row" >&2; exit 2; }
  t=$out/$row.tree; rm -rf "$t"; mkdir -p "$t"; git -C "$here" archive HEAD | tar -x -C "$t"
  python3 -I -c '
import sys
f, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
d = lambda x: x.replace("\\n", "\n")
s = open(f).read(); assert s.count(d(old)) == 1; open(f, "w").write(s.replace(d(old), d(new)))
' "$t/tests/1308/pwr.sh" "$(cut -f3 <<<"$r")" "$(cut -f4 <<<"$r")"
done
oc=$(grep -o 'tviburi-oom-[0-9]*' <<<"$two" | head -1 || true)
for i in $(seq "$n"); do for row in $rows; do
  w=$out/$row.run$i; rm -rf "$w"; mkdir -p "$w"; rc=0
  TVIBURI_TESTS=pwr-second TVIBURI_SCRATCH=$w "$here/tests/spike.sh" "$out/$row.tree" >"$w/spike.txt" 2>&1 || rc=$?
  [ -z "$oc" ] || podman rm -f "$oc" >/dev/null 2>&1 || true
  s() { (cd "$w" && grep -rhoE --exclude-dir='*.tree' --exclude-dir=src --exclude-dir='mutants.*' "$@" spike.*) | head -1 || true; }
  echo "== $row round $i: spike.sh rc=$rc; kernel sign: [$(s --include='*.oom' '^oom_kill [1-9][0-9]*')]; runtime sign: [$(s --include=renode.out 'System\.OutOfMemoryException')]; bare line: [$(s --include=renode.out '^Out of memory\.$')]"
  for f in "$w"/spike.*/pwr.*/second/renode.out; do [ -f "$f" ] && tail -n 4 "$f" | cut -c1-160 | sed 's/^/     renode.out: /'; done
  for f in "$w"/spike.*/pwr.*/second.stdout; do [ -f "$f" ] && tail -n 3 "$f" | cut -c1-160 | sed 's/^/     stdout: /'; done
done; done
