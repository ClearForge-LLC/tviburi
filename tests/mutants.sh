#!/usr/bin/env bash
# tests/mutants.sh [SRC] — the diff-sized mutation run: for each row of tests/mutants.tsv, a copy of
# the source with that one edit, then the named tests of tests/spike.sh on it. A mutant is killed only
# when the check its row expects fails (TVI-WO-1312 F24): its sixth column, `<test>` or `<test>:<label>`,
# one of the tests named, and for a test that makes several checks, the check's label (spike.sh's check:
# its text up to the first ": "). Each FAIL belongs to the test whose `RAN` line follows it. Otherwise:
#   WRONG   the run failed, but not by the expected check (the first FAIL is named): not killed;
#   BROKEN  the run is no verdict on the mutant: it does not build (a C# error on the release's Tviburi.cs, or a Rust
#           compile error, in the run's outputs), Renode reached its time limit, a container did not run, a Python file
#           does not parse, a mutated platform does not load (F28), or the expected test gave no verdict: not killed;
#   ALIVE   nothing failed, or the run did not finish its tests (spike.sh exit other than 1).
#   TVIBURI_MUTANTS="M01-slave ..."  run only these rows (TVI-WO-1202: one CI shard's share, from tools/tviburi-route
#                                    plan); every id must be a row. Unset: every row.
# Exit 0 only if every mutant run was killed. Same environment as tests/spike.sh (TVIBURI_CI, scratch).
# Before any run, every selected row's old text must occur exactly once in its file (TVI-WO-1309 S7, 1309-F21): a row that
# does not is printed `STALE` and counts as not killed, and the run goes on with the rest. It never aborts the run.
#   tests/mutants.sh --labelled LOG...   each test in a tests/spike.sh output that makes several checks, each with its own
#                                        label: `labelled <test>` (TVI-WO-1312 F29; a CI shard's record of its clean cases),
#                                        then `labelled-record` once every log was read (exit 1 and none otherwise).
#   tests/mutants.sh --unlabelled RAN... from the records' `labelled` lines: each row of this tree's tests/mutants.tsv whose
#                                        expect names such a test without a label (exit 1); a record whose shard ran cases
#                                        without its one `labelled-record`, or no `labelled` line at all (exit 2).
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
# A check line of a test's block, b[i], counted: c checks, and plain if a label is not a lower-case word or repeats. A test
# with c > 1 and not plain makes several labelled checks, so a row must name one (F24); the one home of that rule.
count='if (b[i] ~ /^(ok  |FAIL) /) { c++; x = substr(b[i], 6); sub(/: .*/, "", x); if (x !~ /^[a-z0-9][a-z0-9.-]*$/ || seen[x]++) plain = 1 }'
case "${1:-}" in
  --labelled) shift   # then `labelled-record`, only once every log was read: a shard whose count failed records none (#113 review, 3)
    awk '/^RAN / { c = 0; plain = 0; split("", seen); for (i = 0; i < n; i++) '"$count"'
                        if (c > 1 && !plain) print "labelled " substr($0, 5); n = 0; next }
              { b[n++] = $0 }' "$@" || exit 1
    echo labelled-record; exit 0 ;;
  --unlabelled) shift
    for r in "$@"; do   # every record whose shard ran cases holds its count's one labelled-record (#113 review, 3)
      grep -q '^case ' "$r" || continue
      [ "$(grep -cx labelled-record "$r")" = 1 ] || { echo "$r: its shard ran cases, but its record does not hold exactly one labelled-record: its labelled checks were not counted"; exit 2; }
    done
    L=$(sed -n 's/^labelled //p' "$@" | sort -u)
    [ -n "$L" ] || { echo "no record names a labelled test: no clean case recorded its checks"; exit 2; }
    bad=$(L=$L awk -F'\t' 'BEGIN { n = split(ENVIRON["L"], a, "\n"); for (i = 1; i <= n; i++) s[a[i]] = 1 }
      $1 !~ /^(#|$)/ && $6 !~ /:/ && ($6 in s) { print $1 " expects " $6 ", a test whose clean run makes several labelled checks: the row must name one" }' \
      "$here/tests/mutants.tsv")
    [ -z "$bad" ] || { echo "$bad"; exit 1; }
    exit 0 ;;
esac
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/mutants.XXXXXX")
if [ $# -ge 1 ]; then
  src=$(cd "$1" && pwd)
else
  src=$work/src
  mkdir "$src"
  git -C "$here" archive HEAD | tar -x -C "$src"
fi

if [ -n "${TVIBURI_MUTANTS+set}" ]; then
  for m in $TVIBURI_MUTANTS; do
    awk -F'\t' -v m="$m" '$1 == m { f = 1 } END { exit !f }' "$src/tests/mutants.tsv" || { echo "unknown mutant: $m" >&2; exit 2; }
  done
fi

python3 -I - "$src" "${TVIBURI_MUTANTS-*}" >"$work/stale" <<'PY'
import sys
src, only = sys.argv[1], sys.argv[2].split()
for line in open(src + "/tests/mutants.tsv", encoding="ascii"):
    f = line.rstrip("\n").split("\t")
    if f[0] in ("", "*") or f[0].startswith("#") or (only != ["*"] and f[0] not in only):
        continue
    try:   # a missing file or a bad escape fails that row, never the run
        n = open(src + "/" + f[1]).read().count("" if f[2] == "(empty)" else f[2].encode().decode("unicode_escape"))
    except (OSError, UnicodeError, IndexError) as e:
        n = "cannot be read (" + type(e).__name__ + ")"
    if n != 1:
        print(f[0], n if isinstance(n, str) else "is in %s %d times, not once" % (f[1], n), sep="\t")
PY

alive=0
while IFS=$'\t' read -r id file old new tests expect extra; do
  case "$id" in ''|'#'*) continue ;; esac
  [ -z "${TVIBURI_MUTANTS+set}" ] || case " $TVIBURI_MUTANTS " in *" $id "*) ;; *) continue ;; esac
  [ -n "$expect" ] && [ -z "$extra" ] && [ -z "${tests##*[a-z]*}" ] && case " $tests " in *" ${expect%%:*} "*) true ;; *) false ;; esac \
    || { echo "bad row $id: six non-empty fields required, the sixth one of the tests named, or a test and a label" >&2; exit 2; }
  if n=$(awk -F'\t' -v m="$id" '$1 == m { print $2; f = 1 } END { exit !f }' "$work/stale"); then
    echo "STALE  $id (its old text $n: not run)"
    alive=$((alive + 1))
    continue
  fi
  tree=$work/$id
  mkdir "$tree"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$tree" -xf -
  python3 -I -c '
import sys
unescape = lambda t: "" if t == "(empty)" else t.encode().decode("unicode_escape")
p, o, n = sys.argv[1], unescape(sys.argv[2]), unescape(sys.argv[3])
s = open(p).read()   # read before the write opens it: open(p, "w") empties the file
open(p, "w").write(s.replace(o, n))' "$tree/$file" "$old" "$new"
  rc=0
  TVIBURI_TESTS="$tests" TVIBURI_SCRATCH="$work" "$here/tests/spike.sh" "$tree" >"$work/$id.log" 2>&1 || rc=$?
  # The expected test's block: its lines before its `RAN` line, after the previous one.
  got=$(awk -v t="${expect%%:*}" -v l="${expect#*:}" -v labelled="$([ "$expect" != "${expect#*:}" ] && echo 1)" '
    /^RAN / { if (substr($0, 5) == t) for (i = 0; i < n; i++) {
                if (b[i] ~ /^FAIL [^ ]+: no verdict \(/) nv = 1
                else if (b[i] ~ /^FAIL / && (!labelled || index(b[i], "FAIL " l ": ") == 1)) hit = 1
                '"$count"' }
              n = 0; next }
    { b[n++] = $0 }
    END { print nv ? "noverdict" : (!labelled && c > 1 && !plain) ? "needlabel" : hit ? "hit" : "miss" }' "$work/$id.log")
  # Why the run is no verdict on the mutant (TVI-WO-1312 F24, F28), its first sign, or nothing. Each is a line no clean run
  # prints (measured on the full suite); a platform's load error only on a row that edits one, as adv-removed plants them.
  # From the run's own outputs: not the source trees it copies, nor a nested mutants.sh's (mutverdict plants these). From
  # $work, because grep matches --exclude-dir against a command-line directory's whole path too.
  outs() { (cd "$work" && grep -rhoE --exclude-dir='*.tree' --exclude-dir=src --exclude-dir='mutants.*' "$@" spike.*) | head -1 || true; }
  invalid() {
    local x
    x=$(outs --include='*.stdout' --include='*.out' --include='*.txt' --include='*.log' \
      'Tviburi\.cs\([0-9]+,[0-9]+\): error CS[0-9]{4}|error\[E[0-9]{4}\]|error: could not compile')
    [ -z "$x" ] || { echo "it does not build: $(sed -E 's/^.*(error CS[0-9]{4}|error\[E[0-9]{4}\]|error: could not compile).*$/\1/' <<<"$x")"; return; }
    x=$(outs --include='*.stdout' --include='*.txt' --include='*.out' 'renode-exit=124')   # scripts/renode-held's, or a harness's
    [ -z "$x" ] || { echo "Renode reached its time limit (exit 124): a hang, not a kill"; return; }
    x=$(outs --include='*.stdout' '^Error: .*' | cut -c1-120)   # podman's own error line, in the case's container output
    [ -z "$x" ] || { echo "its container did not run: $x"; return; }
    x=$( { grep -hoE '^(SyntaxError|IndentationError|TabError): .*' "$work/$id.log" || true   # a top-level test's Python stderr
           outs --include='*.stdout' --include='*.txt' --include='*.out' '^(SyntaxError|IndentationError|TabError): .*'; } | head -1 | cut -c1-100)
    [ -z "$x" ] || { echo "a Python file does not parse: $x"; return; }
    case $file in *.repl|*.awk)
      x=$(outs --include=renode.out "There was an error executing command 'machine LoadPlatformDescription")
      [ -z "$x" ] || echo "its platform does not load (LoadPlatformDescription failed)" ;;
    esac
  }
  why=$(invalid)
  if [ -n "$why" ]; then
    echo "BROKEN $id ($why; log $work/$id.log)"
    alive=$((alive + 1))
  elif [ "$got" = noverdict ]; then
    echo "BROKEN $id (${expect%%:*} gave no verdict; log $work/$id.log)"
    alive=$((alive + 1))
  elif [ $rc -eq 1 ] && [ "$got" = needlabel ]; then
    echo "WRONG  $id (expects $expect, a test that makes several labelled checks: the row must name one; log $work/$id.log)"
    alive=$((alive + 1))
  elif [ $rc -eq 1 ] && [ "$got" = hit ]; then
    echo "killed $id by: $expect"
  elif [ $rc -eq 1 ] && grep -q '^FAIL ' "$work/$id.log"; then
    echo "WRONG  $id (expects $expect; failed first: $(grep '^FAIL ' "$work/$id.log" | head -1 | cut -c6- | cut -c1-120); log $work/$id.log)"
    alive=$((alive + 1))
  else
    echo "ALIVE  $id (tests: $tests; spike.sh exit $rc; log $work/$id.log)"
    alive=$((alive + 1))
  fi
  rm -rf "${work:?}/$id" "$work"/spike.*
done <"$src/tests/mutants.tsv"

echo "outputs: $work"
[ $alive -eq 0 ] && echo "ALL MUTANTS KILLED" || { echo "$alive not killed (ALIVE, WRONG, BROKEN or STALE)"; exit 1; }
