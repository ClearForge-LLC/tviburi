#!/usr/bin/env bash
# spike/1310d/judge-as.sh JUDGE LOG: TVI-WO-1310d (1). The step's table from LOG (tests/1301/ci-memory.sh's `RUNS` rows, in a
# CI job log or a local run's output, any prefix before `RUNS`), judged by JUDGE (a built tools/tviburi-budget) once as
# recorded (the old judge) and once per candidate, each candidate's number put in both peak_kib and vmhwm_kib:
#   a-P a-R a-E   the kernel's VmHWM after mark P, R or E: the largest of the windows after it
#   b-P b-R b-E   the sampled tree VmRSS's highest after P, R or E
# The model passed is `unlisted`, so the judge judges every draw. Prints, per candidate, the judge's MEDIANS and verdict lines.
# A candidate's own `ceiling` is on its late number; the last line gives the whole-boot ceiling, which the WO keeps.
set -euo pipefail
judge=$1 log=$2
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
sed -n 's/^.*RUNS\t//p' "$log" | tr -d '\r' >"$t/runs.tsv"
[ -s "$t/runs.tsv" ] || { echo "judge-as: no RUNS rows in $log" >&2; exit 2; }
for c in old a-P a-R a-E b-P b-R b-E; do
  awk -F'\t' -v OFS='\t' -v c="$c" '
    NR == 1 { for (i = 1; i <= NF; i++) at[$i] = i; print; next }
    function mx(a, b) { return (a == "" ? b : (b == "" || a + 0 >= b + 0) ? a : b) }
    {
      if (c == "a-P") v = mx(mx($at["hwm_pr"], $at["hwm_re"]), $at["hwm_ez"])
      else if (c == "a-R") v = mx($at["hwm_re"], $at["hwm_ez"])
      else if (c == "a-E") v = $at["hwm_ez"]
      else if (c == "b-P") v = $at["peak_after_p"]
      else if (c == "b-R") v = $at["peak_after_r"]
      else if (c == "b-E") v = $at["peak_after_e"]
      if (c != "old") { $at["peak_kib"] = v; $at["vmhwm_kib"] = v }
      print
    }' "$t/runs.tsv" >"$t/$c.tsv"
  echo "== $c: $(awk -F'\t' 'NR == 1 { for (i = 1; i <= NF; i++) at[$i] = i; next }
    { printf "%s%s %s", (NR > 2 ? "; " : ""), substr($at["side"], 1, 1) $at["run"], $at["peak_kib"] }' "$t/$c.tsv")"
  "$judge" "$t/$c.tsv" unlisted | grep -E '^(MEDIANS|PASS|REFUSE|NOTE)' | sed 's/^/   /' || true
done
# The ceiling stays on the whole-boot VmHWM (TVI-WO-1310d). Each candidate above is judged to it on its late number, never more
# than the whole boot's, so the old judge's ceiling, on max(peak, VmHWM) as recorded, is the one that holds for every candidate.
echo "== ceiling, whole-boot (the old judge): $("$judge" "$t/old.tsv" unlisted | grep '^REFUSE ceiling' || echo 'every branch boot at or under it')"
