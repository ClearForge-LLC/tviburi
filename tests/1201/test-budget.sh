#!/usr/bin/env bash
# tests/1201/test-budget.sh [--no-boots] [MAIN] — the memory budget's own tests (TVI-WO-1201 §1.2, §5). The judge's
# own cases (each refusal by name, the boundaries, a boot with no sample, fewer than 5) are tools/tviburi-budget's unit
# tests, which tests/1301/ci-memory.sh runs before every verdict.
# 1. A BRANCH that is not the pull request's merge (TVIBURI_HEAD_SHA not its second parent) must stop the step
#    before any container.
# 2. Unless --no-boots: the planted branch. MAIN's tree (a directory, or a commit; default HEAD^1, main's tip in CI)
#    with tests/1201/fixtures/PlantedUnmanaged256MiB.cs in its model/, booted against MAIN by the real step. The step must
#    refuse it by `budget`, with the medians more than 128 MiB and at most 512 MiB apart; `spread` may refuse beside it,
#    and nothing else may (TVI-WO-1309, ruled 2026-12-02T20:27Z: the set is {budget} or {budget, spread}, exactly).
#    Or `spread` alone, with the medians it prints as advisory in the same window (TVI-WO-1310b, ruled 2026-12-24T20:07Z):
#    the judge claims no `budget` while `spread` refuses, and a `spread` refusal fails CI either way, so the plant still
#    proves a real growth cannot pass.
#    On a runner whose CPU model tools/tviburi-budget/not-judged.txt lists, instead (TVI-WO-1310c, ruled 2026-12-25T02:15Z):
#    the step must judge nothing, exiting 3 with only `NOT JUDGED: runner class <this runner's model>, ...` (1310c-F1: there
#    main's early spike masks about 200 MiB of later growth, and the plant read +52.9 to +119.7 MiB). On any other runner a
#    NOT JUDGED fails the case: there the plant is still held to its 128 MiB bound, unchanged. On a listed class no plant is
#    judged, so budget-tests itself is never green there (the review of #116, 04:20Z, correcting the 02:15Z ruling): with no
#    failure it ends `NOT JUDGED: budget-tests ran no plant judgement on runner class <model> (1310c-F1)`, exit 3.
#    The runner class, the lookup and these two verdicts are tests/1201/runner-class.sh's, which tests/spike.sh `budgetlisted`
#    drives off any listed runner.
#    Why (TVI-WO-1309): on three CI runs of #86 the 64 MiB managed plant failed three ways, one per runner. On a Xeon 8573
#    its large-object allocation set off a full GC that freed as much as it added (+2.8 MiB). On an EPYC 7763 two of its
#    boots came in low (a 38.9 MiB spread). On a Xeon 8370 main's own boots spread 70 MiB (bimodal), which no plant can
#    clear and which the judge's `spread` rightly refuses. All the noise is RssAnon, the .NET heap; RssFile spreads
#    0.2-5.5 MiB. So the plant is unmanaged and 256 MiB, more than twice the largest noise since TVI-WO-1300d F14 (105 MiB),
#    and the window is half to twice the plant. The worst boot CI recorded, 1,172,624 KiB, plus 256 MiB is 1,434,768 KiB:
#    under the judge's 1,572,864 KiB ceiling. The test's subject is that `budget` catches a real increase; `spread` is the
#    judge's own rule, with its own unit tests (tools/tviburi-budget).
#    The first window (ruled 2026-11-24T02:22Z, on TVI-WO-1201 FEEDBACK F4): the test proves the budget refuses a
#    real increase, so the bound that matters is the lower one, above the 32 MiB budget. The upper bound, twice the
#    plant, only catches a sampler that counts twice. The first window, 48–80 MiB (64 ± 16), was breached on Furnace
#    at +88.4 MiB (one process, RssAnon about 90 MiB over main's: no double count), while CI measured +54.0 to
#    +64.3 MiB (runs 45285950556, 45286469273, 45294287114, 45302732365). The plant costs what the GC around it
#    makes it cost, not exactly 64 MiB.
# Exit 0 only if every case gives what it should, on an unlisted runner class; 3 if so on a listed one; 1 on any failure.
set -uo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
step=$here/tests/1301/ci-memory.sh
# Not loaded, every runner would read as unlisted (#116's review): a failure, never a guess.
. "$here/tests/1201/runner-class.sh" || { echo "FAIL runner-class.sh did not load"; exit 1; }
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/budget-test.XXXXXX")
fails=0
# The runner class, read before any case (TVI-WO-1310c): on a listed one budget-tests ends NOT JUDGED, --no-boots too.
cpu=$(runner_cpu)
listed=
if listed_class "$cpu" "$here/tools/tviburi-budget/not-judged.txt"; then listed=$cpu; fi
args=("$@")

# The branch must be this pull request's merge (ruled 2026-11-24T02:24Z): a BRANCH whose second parent is not the
# pull request's head stops the step before any boot, whether it is a merge of something else or no merge at all.
for c in "zeros HEAD 0000000000000000000000000000000000000000" "not-a-merge HEAD^1 $(git -C "$here" rev-parse HEAD)"; do
  set -- $c
  out=$(TVIBURI_HEAD_SHA=$3 "$step" "$2^1" "$2" 2>&1)
  if [ $? = 1 ] && grep -q "^FAIL $2 is not this pull request's merge: .* the pull request's head is $3$" <<<"$out" \
    && ! grep -q "release\|boot 1" <<<"$out"; then echo "ok   not-this-prs-merge ($1): stopped before any container"
  else echo "FAIL not-this-prs-merge ($1):"; sed 's/^/     /' <<<"$out"; fails=$((fails + 1)); fi
done
set -- "${args[@]}"

if [ "${1:-}" = --no-boots ]; then shift; else
  main=${1:-HEAD^1}
  plant=$work/plant
  mkdir "$plant"
  if [ -d "$main" ]; then cp -r "$main/." "$plant/"; else git -C "$here" archive "$main" | tar -x -C "$plant"; fi
  cp "$here/tests/1201/fixtures/PlantedUnmanaged256MiB.cs" "$plant/model/"
  # The probe (TVI-WO-1310c, ruled 2026-12-24T22:53Z): measurement only, it judges nothing. On a Xeon 6975P-C the plant read
  # +53 to +60 MiB, on other runners +214 to +223. From the host, every 0.2 s while the step runs: the Renode of the boot in
  # progress (the process whose /out is the step's newest out-* directory), its status, and the Size and Rss of the mapping
  # that holds the plant (the fixture prints its address); at that boot's highest VmRSS, its smaps.
  probe=$work/probe
  mkdir "$probe"
  echo "     runner: kernel $(uname -r); $(awk '/^(MemTotal|MemAvailable|SwapTotal):/ {printf "%s %s kB; ", $1, $2}' /proc/meminfo)swappiness $(cat /proc/sys/vm/swappiness); THP $(cat /sys/kernel/mm/transparent_hugepage/enabled), defrag $(cat /sys/kernel/mm/transparent_hugepage/defrag)"
  sample() {
    local t0 o b p r top topr a
    t0=$(date +%s%N)
    while :; do
      o=$(ls -td "$work"/memory.*/out-* 2>/dev/null | head -1)
      top=0 topr=0
      for p in $(pgrep -f enode); do
        [ -n "$o" ] && [ /proc/$p/root/out -ef "$o" ] || continue
        r=$(awk '/^VmRSS:/ {print $2}' /proc/$p/status 2>/dev/null)
        [ "${r:-0}" -gt $topr ] && { topr=$r; top=$p; }
      done
      if [ $top != 0 ] && cat /proc/$top/status >"$probe/status" 2>/dev/null && cat /proc/$top/smaps >"$probe/smaps" 2>/dev/null; then
        b=${o##*/}
        a=$(sed -n 's/^TVIBURI-PLANTED 268435456 .* at 0x\([0-9a-f]*\).*/\1/p' "$o/2-accept.console.txt" 2>/dev/null | head -1)
        awk -v a="$a" -v t=$((($(date +%s%N) - t0) / 1000000)) '
          function pad(x) { x = sprintf("%16s", x); gsub(/ /, "0", x); return x }
          FNR == NR { if ($1 ~ /^(VmRSS|VmHWM|RssAnon|RssFile|VmSwap):$/) v[$1] = $2; next }
          /^[0-9a-f]+-[0-9a-f]+ / { split($1, m, "-"); in_p = a != "" && pad(m[1]) <= pad(a) && pad(a) < pad(m[2]); next }
          in_p && $1 == "Size:" { ps = $2 } in_p && $1 == "Rss:" { pr = $2 }
          END { print t, v["VmRSS:"], v["VmHWM:"], v["RssAnon:"], v["RssFile:"], v["VmSwap:"], (ps == "" ? "-" : ps), (pr == "" ? "-" : pr) }
        ' "$probe/status" "$probe/smaps" >>"$probe/$b.series"
        r=$(awk '/^VmRSS:/ {print $2}' "$probe/status")
        [ "$r" -gt "$(cat "$probe/$b.peak" 2>/dev/null || echo 0)" ] && { echo "$r" >"$probe/$b.peak"; mv "$probe/smaps" "$probe/$b.smaps"; }
      fi
      sleep 0.2
    done
  }
  sample &
  sampler=$!
  out=$(TVIBURI_SCRATCH="$work" TVIBURI_MEMORY_LABEL="the planted 256 MiB (unmanaged) branch against main (the step's own test; it must refuse by budget)" \
    "$step" "$main" "$plant" 2>&1)
  rc=$?
  kill $sampler 2>/dev/null; wait $sampler 2>/dev/null
  echo "$out" | sed 's/^/     /'
  # Each boot, in the order run: its samples' VmRSS, RssAnon and the plant mapping's Rss, one a second (MiB); the highest
  # sample; and at it, the anonymous mappings of 16 MiB or more by Rss (MiB; a = 64 MiB-aligned, as glibc's arenas are,
  # u = not; P = it holds the plant).
  for s in $(ls -tr "$probe"/*.series 2>/dev/null); do
    b=$(basename "$s" .series)
    awk -v b="$b" '
      n++ == 0 { t0 = $1 } { $1 -= t0; if ($2 > pk) { pk = $2; line = $0 } }
      int($1 / 1000) > last || n == 1 { last = int($1 / 1000); rs = rs " " int($2 / 1024); an = an " " int($4 / 1024); pl = pl " " ($8 == "-" ? "-" : int($8 / 1024)) }
      END { split(line, p, " ")
        printf "     probe %s: %d samples over %.1f s; highest VmRSS %d KiB at %.1f s: VmHWM %d, RssAnon %d, RssFile %d, VmSwap %s; plant mapping Size %s Rss %s KiB\n", b, n, $1 / 1000, p[2], p[1] / 1000, p[3], p[4], p[5], p[6], p[7], p[8]
        print "       VmRSS by s:" rs; print "       RssAnon by s:" an; print "       plant Rss by s:" pl }' "$s"
    tr -d '\r' <"$work"/memory.*/"$b"/2-accept.console.txt 2>/dev/null | grep -a '^TVIBURI-PLANTED-GC' | head -2 | sed 's/^/       /'
    a=$(sed -n 's/^TVIBURI-PLANTED 268435456 .* at 0x\([0-9a-f]*\).*/\1/p' "$work"/memory.*/"$b"/2-accept.console.txt 2>/dev/null | head -1)
    awk -v a="$a" '
      function pad(x) { x = sprintf("%16s", x); gsub(/ /, "0", x); return x }
      /^[0-9a-f]+-[0-9a-f]+ / { split($1, m, "-"); lo = m[1]; anon = NF == 5 || $6 ~ /^\[(heap|anon)/; p = a != "" && pad(lo) <= pad(a) && pad(a) < pad(m[2]); next }
      anon && $1 == "Rss:" && $2 >= 16384 { k++; r[k] = $2; t[k] = int($2 / 1024) (lo ~ /[048c]000000$/ ? "a" : "u") (p ? "P" : "") }
      END { for (i = 1; i <= k; i++) for (j = i + 1; j <= k; j++) if (r[j] > r[i]) { x = r[i]; r[i] = r[j]; r[j] = x; x = t[i]; t[i] = t[j]; t[j] = x }
        s = ""; for (i = 1; i <= k; i++) s = s " " t[i]; print "       anonymous mappings at the highest sample:" s }' "$probe/$b.smaps" 2>/dev/null
  done
  names=$(sed -n 's/^REFUSE \([a-z-]*\):.*/\1/p' <<<"$out" | sort -u | paste -sd' ')
  d=$(sed -n 's/^MEDIANS .* difference \(-\{0,1\}[0-9]*\) KiB.*/\1/p' <<<"$out")
  outs=$(sed -n 's/^outputs: //p' <<<"$out")
  ran=$(cat "$outs"/out-branch-*/2-accept.console.txt 2>/dev/null | grep -a -c '^TVIBURI-PLANTED 268435456 ' || true)
  boots=$(ls -d "$outs"/out-branch-* 2>/dev/null | wc -l)
  echo "     the plant ran in $ran of $boots branch boots"
  advisory=$(grep -c '^MEDIANS .* (advisory: `spread` refused, so no budget is claimed)$' <<<"$out")
  if [ -n "$listed" ]; then
    # A listed runner class (TVI-WO-1310c, ruled 2026-12-25T02:15Z): the step judges nothing, and must say so for this runner.
    # Then budget-tests is NOT JUDGED too, never green (corrected at #116's review, 04:20Z), unless something failed.
    if listed_planted "$cpu" "$rc" "$out" "$boots" "$ran"; then
      echo "     planted-256-MiB: the step said NOT JUDGED on $cpu, a listed runner class (exit 3), as it must; no plant judged"
    else fails=$((fails + 1)); fi
  elif [ $rc = 1 ] && { [ "$names" = budget ] || [ "$names" = "budget spread" ] || { [ "$names" = spread ] && [ "$advisory" = 1 ]; }; } && [ "$boots" -ge 5 ] && [ "$ran" = "$boots" ] && [ -n "$d" ] && [ "$d" -gt $((128 * 1024)) ] && [ "$d" -le $((512 * 1024)) ]; then
    echo "ok   planted-256-MiB: refused by '$names', the medians $d KiB apart"
  else
    echo "FAIL planted-256-MiB: exit $rc, refusals '$names', difference '${d:-none}' KiB, the plant in $ran of $boots boots (want exit 1, 'budget', 'budget spread' or 'spread' with advisory medians, over 131072 and at most 524288, every boot)"
    fails=$((fails + 1))
  fi
fi
rm -rf "$work"
budget_tests_end "$fails" "$listed"
