#!/usr/bin/env bash
# tests/1314/sitting.sh [SRC] — TVI-WO-1314's spike cases, run on the host as tests/1311/enable.sh is: each case one container in
# the pinned tools image (tests/spike.sh's IMAGE), no network, the tree read-only. SRC defaults to a `git archive HEAD` export.
# tests/spike.sh runs each case as sitting-<case> in its acceptance group.
#   TVIBURI_TESTS="ruled-none ..."  run only these cases.
#   TVIBURI_CI=1                    plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed.
# The ruled-* cases (item 4, (R-e)): the release builds a bench row whose verdict is `refuted, ruled` only with exactly one row
# of model/bench-rulings.tsv whose id is the row's, as a whole field, and whose disposition is kind-stays; a ruling for a row that
# is not `refuted, ruled` stops it. Each case is a copy of the tree with the bench row's five result columns filled and the
# rulings appended, then scripts/build-release. A bare `refutes` stopping the release is tests/spike.sh's adv-bench.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="ruled-none ruled-b1b2 ruled-b2b1 ruled-disp ruled-twice ruled-other ruled-pair pinned"
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/sitting.XXXXXX")

if [ "${TVIBURI_CI:-}" = 1 ]; then
  . "$here/tests/ci/container.sh"   # container(): the one CI definition (TVI-WO-1320)
else
  [ -x "$HOME/bin/capped-run" ] || { echo "no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }
fi

if [ $# -ge 1 ]; then
  src=$(cd "$1" && pwd)
else
  src=$work/src
  mkdir "$src"
  git -C "$here" archive HEAD | tar -x -C "$src"
fi

fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

sha=$(printf 'a%.0s' $(seq 64))
tree() { mkdir "$work/$1.tree"; tar -C "$src" --exclude=.git -cf - . | tar -C "$work/$1.tree" -xf -; }
result() { # result <case> <id> <verdict>: the bench row's five result columns filled, as a run row's
  python3 -I -c 'import sys
p, i, v, sha = sys.argv[1:5]; L = open(p).read().split("\n"); n = 0
for k, l in enumerate(L):
    f = l.split("\t")
    if len(f) == 13 and f[1] == i: f[8:13] = ["NUCLEO-H753ZI", "2026-12-25", sha, "a read-back", v]; L[k] = "\t".join(f); n += 1
assert n == 1; open(p, "w").write("\n".join(L))' "$work/$1.tree/model/bench-checks.tsv" "$2" "$3" "$sha"
}
ruling() { printf '%s\t2026-12-25\tTVI-WO-1314\tthe case'"'"'s ruling\t%s\n' "$2" "${3:-kind-stays}" >>"$work/$1.tree/model/bench-rulings.tsv"; }
build() { # build <case>: scripts/build-release on the case's tree; sets $rc
  mkdir "$work/$1"
  rc=0
  container -v "$work/$1.tree:/repo:ro,Z" -v "$work/$1:/out:Z" "$IMAGE" /repo/scripts/build-release </dev/null >"$work/$1.stdout" 2>&1 || rc=$?
  echo "--- $1: exit $rc"; grep -E '^REFUSED' "$work/$1.stdout" || true
}
refused() { [ "$rc" -ne 0 ] && grep -q "REFUSED: .*$2" "$work/$1.stdout" && [ ! -e "$work/$1/release/MANIFEST" ]; }

for c in ${TVIBURI_TESTS:-$CASES}; do
  tree "$c"
  case $c in
  ruled-none)
    result $c R14 'refuted, ruled'; build $c
    check "ruled-none: R14 refuted, ruled with no ruling: the release refuses, naming the count" \
      "refused $c 'R14: refuted, ruled with 0 rulings in model/bench-rulings.tsv, not one'" ;;
  ruled-b1b2)
    result $c B2 'refuted, ruled'; ruling $c B1; build $c
    check "ruled-b1b2: B2 refuted, ruled with a ruling for B1 only: B1's ruling names a row that is not refuted, ruled, and the release refuses" \
      "refused $c 'B1: a ruling for a row that is not .refuted, ruled.'" ;;
  ruled-b2b1)
    result $c B1 'refuted, ruled'; ruling $c B2; build $c
    check "ruled-b2b1: B1 refuted, ruled with a ruling for B2 only: B2's ruling names a row that is not refuted, ruled, and the release refuses" \
      "refused $c 'B2: a ruling for a row that is not .refuted, ruled.'" ;;
  ruled-disp)
    result $c R14 'refuted, ruled'; ruling $c R14 relaxed; build $c
    check "ruled-disp: R14's ruling with the disposition relaxed: the release refuses it by name" \
      "refused $c 'R14: disposition relaxed is not one of kind-stays'" ;;
  ruled-twice)
    result $c R14 'refuted, ruled'; ruling $c R14; ruling $c R14; build $c
    check "ruled-twice: R14 refuted, ruled with two rulings: the release refuses, naming the count" \
      "refused $c 'R14: refuted, ruled with 2 rulings'" ;;
  ruled-other)
    result $c R14 confirms; ruling $c R14; build $c
    check "ruled-other: a ruling for R14, which confirms: the release refuses" \
      "refused $c 'R14: a ruling for a row that is not .refuted, ruled.'" ;;
  ruled-pair)
    result $c R1 'refuted, ruled'; ruling $c R1; build $c
    check "ruled-pair: R1 refuted, ruled with its one ruling, beside the committed P4 and R12 (R1's ruling does not count for R12, whose id it begins): the release builds, the three ledger rows say refuted, ruled, and the MANIFEST names bench-rulings.tsv by its sha256" \
      "[ \$rc = 0 ] && python3 -I -c 'import json, sys
r = [json.loads(l) for l in open(sys.argv[1])][1:]
b = sorted((x[\"field\"], x[\"verdict\"]) for x in r if x[\"row\"] == \"bench\" and x[\"field\"] in (\"P4\", \"R1\", \"R12\"))
sys.exit(0 if b == [(f, \"refuted, ruled\") for f in (\"P4\", \"R1\", \"R12\")] else 1)' '$work/$c/release/LEDGER.jsonl' \
       && grep -qx \"source \$(sha256sum <'$work/$c.tree/model/bench-rulings.tsv' | cut -d' ' -f1) model/bench-rulings.tsv\" '$work/$c/release/MANIFEST'" ;;
  pinned)
    # Item 5's pin check (bench/pincheck.sh) on the committed tree, then on a copy with one byte changed in R14's recorded
    # read-back. No container: the check is python on the host, as bench/selftest.sh runs it.
    out=$("$src/bench/pincheck.sh" "$work/$c.tree" 2>&1) && rc=0 || rc=$?
    check "pinned: bench/results/2026-12-25.tsv matches its pin and every run row of model/bench-checks.tsv is a line of it" "[ \$rc = 0 ] && [ -z \"\$out\" ]"
    # TVI-WO-1321: bench/selftest.sh's section (0) alone, on this tree: each refusal's plants, counted (its output in a
    # file no mutation sign reads).
    BENCH_PINS_ONLY=1 TVIBURI_SCRATCH="$work" "$src/bench/selftest.sh" "$work/$c.tree" >"$work/$c.pins" 2>&1 || true
    for k in dup:3 stray:6 excl:3; do
      check "pin-${k%:*}: bench/selftest.sh's ${k#*:} ${k%:*} plants pass" "[ \$(grep -c '^ok   ${k%:*}: ' '$work/$c.pins') = ${k#*:} ]"
    done
    sed -i 's/CKSEL_AFTER=0x02020200/CKSEL_AFTER=0x02020201/' "$work/$c.tree/model/bench-checks.tsv"
    out=$("$src/bench/pincheck.sh" "$work/$c.tree" 2>&1) && rc=0 || rc=$?
    check "pinned-plant: one byte changed in R14's recorded read-back fails the pin check, naming R14" "[ \$rc = 1 ] && [ \"\$out\" = 'R14: its result is no line of a pinned results file' ]" ;;
  *) echo "FAIL $c: no such case"; fails=$((fails + 1)) ;;
  esac
done

echo "sitting: $fails failed"
[ "$fails" = 0 ]
