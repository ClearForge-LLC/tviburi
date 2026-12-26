#!/usr/bin/env bash
# spike/1320/plants.sh N OUT — TVI-WO-1320: mutverdict's two memory rows, oom and oomrt, N times each, through tests/mutants.sh
# itself (its verdict, its readers) on a planted `git archive HEAD` tree. The rows are taken from tests/spike.sh's
# t_mutverdict as it writes them (its printf lines run here), renumbered oom1..N and oomrt1..N, so this runs exactly what the
# test plants. After each run the oom row's named container is removed, as t_mutverdict removes it. Diagnostic only.
set -euo pipefail
n=$1; out=$(mkdir -p "$2" && cd "$2" && pwd)
here=$(cd "$(dirname "$0")/../.." && pwd)
t=$out/tree; rm -rf "$t"; mkdir -p "$t"; git -C "$here" archive HEAD | tar -x -C "$t"
# The two rows, from t_mutverdict's own lines: its `local cr=`, `local ep=` and the two printf commands.
rows=$(awk '/^t_mutverdict\(\)/ { f = 1 } f && /^    local (cr|cs|oc)=/ { print }
            f && /^    printf .(oom|oomrt)\\t/ { p = 1 } p { print; if ($0 !~ /\\$/) p = 0 } f && /^}/ { exit }' "$here/tests/spike.sh")
grep -c '^    printf' <<<"$rows" | grep -qx 2 || { echo "found not two rows in t_mutverdict" >&2; exit 2; }
two=$(bash -c "f() {
$rows
}; f")
for i in $(seq "$n"); do sed -E "s/^(oom|oomrt)\t/\1$i\t/; s/(--name tviburi-oom-[0-9]+)/\1-$i/g" <<<"$two"; done >"$t/tests/mutants.tsv"   # a name per row: a kill can leave one running
oc=$(sed -n 's/.*--name \(tviburi-oom-[0-9]*\) .*/\1/p' <<<"$two" | head -1)
echo "rows: $(wc -l <"$t/tests/mutants.tsv"); oom container name $oc"
t0=$(date +%s); rc=0
TVIBURI_SCRATCH=$out "$t/tests/mutants.sh" "$t" >"$out/verdicts.txt" 2>"$out/stderr.txt" || rc=$?
for i in $(seq "$n"); do podman rm -f "$oc-$i" >/dev/null 2>&1 || true; done
echo "mutants.sh rc=$rc wall=$(( $(date +%s) - t0 ))s"
grep -E '^(killed|ALIVE|STALE|WRONG|BROKEN) ' "$out/verdicts.txt" | sed -E 's/; log .*//' | sed -E 's/^(BROKEN|killed) (oomrt|oom)[0-9]+/\1 \2/' | sort | uniq -c
tail -n 3 "$out/stderr.txt"
