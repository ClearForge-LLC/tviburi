#!/usr/bin/env bash
# tests/mutants.sh [SRC] — the diff-sized mutation run: for each row of tests/mutants.tsv, a copy of
# the source with that one edit, then the named tests of tests/spike.sh on it. A mutant is killed
# only when those tests exit 1 with a FAIL line; any other failure (a setup error, an aborted
# fixture) counts as not killed.
#   TVIBURI_MUTANTS="M01-slave ..."  run only these rows (TVI-WO-1202: one CI shard's share, from tools/tviburi-route
#                                    plan); every id must be a row. Unset: every row.
# Exit 0 only if every mutant run was killed. Same environment as tests/spike.sh (TVIBURI_CI, scratch).
# Before any run, every selected row's old text must occur exactly once in its file (TVI-WO-1309 S7, 1309-F21): a row that
# does not is printed `STALE` and counts as not killed, and the run goes on with the rest. It never aborts the run.
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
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
while IFS=$'\t' read -r id file old new tests; do
  case "$id" in ''|'#'*) continue ;; esac
  [ -z "${TVIBURI_MUTANTS+set}" ] || case " $TVIBURI_MUTANTS " in *" $id "*) ;; *) continue ;; esac
  [ -n "$tests" ] && [ -z "${tests##*[a-z]*}" ] || { echo "bad row $id: five non-empty fields required" >&2; exit 2; }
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
  if [ $rc -eq 1 ] && grep -q '^FAIL ' "$work/$id.log"; then
    echo "killed $id by: $(grep '^FAIL ' "$work/$id.log" | head -1 | cut -c6-)"
  else
    echo "ALIVE  $id (tests: $tests; spike.sh exit $rc; log $work/$id.log)"
    alive=$((alive + 1))
  fi
  rm -rf "${work:?}/$id" "$work"/spike.*
done <"$src/tests/mutants.tsv"

echo "outputs: $work"
[ $alive -eq 0 ] && echo "ALL MUTANTS KILLED" || { echo "$alive ALIVE"; exit 1; }
