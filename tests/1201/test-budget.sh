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
# Exit 0 only if every case gives what it should.
set -uo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
step=$here/tests/1301/ci-memory.sh
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/budget-test.XXXXXX")
fails=0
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
  out=$(TVIBURI_MEMORY_LABEL="the planted 256 MiB (unmanaged) branch against main (the step's own test; it must refuse by budget)" \
    "$step" "$main" "$plant" 2>&1)
  rc=$?
  echo "$out" | sed 's/^/     /'
  names=$(sed -n 's/^REFUSE \([a-z-]*\):.*/\1/p' <<<"$out" | sort -u | paste -sd' ')
  d=$(sed -n 's/^MEDIANS .* difference \(-\{0,1\}[0-9]*\) KiB.*/\1/p' <<<"$out")
  outs=$(sed -n 's/^outputs: //p' <<<"$out")
  ran=$(cat "$outs"/out-branch-*/2-accept.console.txt 2>/dev/null | grep -a -c '^TVIBURI-PLANTED 268435456 ' || true)
  boots=$(ls -d "$outs"/out-branch-* 2>/dev/null | wc -l)
  echo "     the plant ran in $ran of $boots branch boots"
  advisory=$(grep -c '^MEDIANS .* (advisory: `spread` refused, so no budget is claimed)$' <<<"$out")
  if [ $rc = 1 ] && { [ "$names" = budget ] || [ "$names" = "budget spread" ] || { [ "$names" = spread ] && [ "$advisory" = 1 ]; }; } && [ "$boots" -ge 5 ] && [ "$ran" = "$boots" ] && [ -n "$d" ] && [ "$d" -gt $((128 * 1024)) ] && [ "$d" -le $((512 * 1024)) ]; then
    echo "ok   planted-256-MiB: refused by '$names', the medians $d KiB apart"
  else
    echo "FAIL planted-256-MiB: exit $rc, refusals '$names', difference '${d:-none}' KiB, the plant in $ran of $boots boots (want exit 1, 'budget', 'budget spread' or 'spread' with advisory medians, over 131072 and at most 524288, every boot)"
    fails=$((fails + 1))
  fi
fi
rm -rf "$work"
[ $fails = 0 ] && echo "ALL PASS" || { echo "$fails FAILED"; exit 1; }
