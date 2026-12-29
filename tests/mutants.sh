#!/usr/bin/env bash
# tests/mutants.sh [SRC] — the diff-sized mutation run: for each row of tests/mutants.tsv, a copy of
# the source with that one edit, then the named tests of tests/spike.sh on it. A mutant is killed only
# when the check its row expects fails (TVI-WO-1312 F24): its sixth column, `<test>` or `<test>:<label>`,
# one of the tests named, and for a test that makes several checks, the check's label (spike.sh's check:
# its text up to the first ": "). Each FAIL belongs to the test whose `RAN` line follows it. Otherwise:
#   WRONG   the run failed, but not by the expected check (the first FAIL is named): not killed;
#   BROKEN  the run is no verdict on the mutant: it does not build (a C# error on the release's Tviburi.cs, or a Rust
#           compile error, in the run's outputs), Renode reached its time limit, a container did not run, a Python file
#           or a shell or awk program does not parse, a mutated platform does not load (F28), the kernel OOM-killed a
#           process during the run (TVI-WO-1316 F33), or the expected test gave no verdict: not killed;
#   ALIVE   nothing failed, or the run did not finish its tests (spike.sh exit other than 1).
#   TVIBURI_MUTANTS="M01-slave ..."  run only these rows (TVI-WO-1202: one CI shard's share, from tools/tviburi-route
#                                    plan); every id must be a row. Unset: every row.
# Exit 0 only if every mutant run was killed. Same environment as tests/spike.sh (TVIBURI_CI, scratch).
# Before any run, every selected row's old text must occur exactly once in its file (TVI-WO-1309 S7, 1309-F21): a row that
# does not is printed `STALE` and counts as not killed, and the run goes on with the rest. It never aborts the run.
#   tests/mutants.sh --labelled LOG...   each test in a tests/spike.sh output that makes several checks: `labelled <test>`
#                                        if each has its own label, else `plain <test>` (TVI-WO-1312 F29, TVI-WO-1316 F9; a
#                                        CI shard's record of its clean cases), then `labelled-record` once every log was
#                                        read (exit 1 and none otherwise).
#   tests/mutants.sh --unlabelled RAN... from the records: each row of this tree's tests/mutants.tsv whose expect names a
#                                        `labelled` test without a label, or a `plain` test at all (exit 1); a record whose
#                                        shard ran cases without its one `labelled-record`, or no `labelled` line (exit 2).
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
# A check line of a test's block, b[i], counted: c checks, and plain if a label is not a lower-case word or repeats. A test
# with c > 1 makes several checks, so a row must name one of its labels (F24), and a plain one has none a row can name
# (TVI-WO-1316 F9: its checks must be labelled first); the one home of that rule.
count='if (b[i] ~ /^(ok  |FAIL) /) { c++; x = substr(b[i], 6); sub(/: .*/, "", x); if (x !~ /^[a-z0-9][a-z0-9.-]*$/ || seen[x]++) plain = 1 }'
case "${1:-}" in
  --labelled) shift   # then `labelled-record`, only once every log was read: a shard whose count failed records none (#113 review, 3)
    awk '/^RAN / { c = 0; plain = 0; split("", seen); for (i = 0; i < n; i++) '"$count"'
                        if (c > 1 && !plain) print "labelled " substr($0, 5); else if (c > 1) print "plain " substr($0, 5)
                        n = 0; next }
              { b[n++] = $0 }' "$@" || exit 1
    echo labelled-record; exit 0 ;;
  --unlabelled) shift
    for r in "$@"; do   # every record whose shard ran cases holds its count's one labelled-record (#113 review, 3)
      grep -q '^case ' "$r" || continue
      [ "$(grep -cx labelled-record "$r")" = 1 ] || { echo "$r: its shard ran cases, but its record does not hold exactly one labelled-record: its labelled checks were not counted"; exit 2; }
    done
    L=$(sed -n 's/^labelled //p' "$@" | sort -u)
    [ -n "$L" ] || { echo "no record names a labelled test: no clean case recorded its checks"; exit 2; }
    bad=$(L=$L P=$(sed -n 's/^plain //p' "$@" | sort -u) awk -F'\t' 'BEGIN { n = split(ENVIRON["L"], a, "\n"); for (i = 1; i <= n; i++) s[a[i]] = 1
                                                                     n = split(ENVIRON["P"], a, "\n"); for (i = 1; i <= n; i++) p[a[i]] = 1 }
      $1 !~ /^(#|$)/ { t = $6; sub(/:.*/, "", t) }
      $1 !~ /^(#|$)/ && $6 !~ /:/ && ($6 in s) { print $1 " expects " $6 ", a test whose clean run makes several labelled checks: the row must name one" }
      $1 !~ /^(#|$)/ && (t in p) { print $1 " expects " $6 ", a test whose clean run makes several checks without a label for each: label them first" }' \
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

# TVI-WO-1320: Furnace's kernel-kill sign is in the user manager (oomed, below); a host where it cannot be read runs no mutant.
[ "${TVIBURI_CI:-}" = 1 ] || systemctl --user list-units --failed --no-legend >/dev/null 2>&1 || { echo "the user manager cannot be read (systemctl --user)" >&2; exit 2; }
# The stale scan and each mutant's edit are tools/tviburi-route's (TVI-WO-1316 S1; they were inline Python, and RUL-14 as
# amended (b) keeps a mutant's kill out of Python), built from this checkout, never a mutated tree, and run in the image.
. "$here/tests/ci/common.sh"   # IMAGE, container(), cargo_route, and $ci for the router's build
trap 'rm -rf "$ci"' EXIT
cargo_route build >"$ci/route-build.log" 2>&1 || { cat "$ci/route-build.log"; echo "tools/tviburi-route does not build" >&2; exit 2; }
rt() { # rt TREE ro|rw ARGS...: the router on TREE; its stderr (capped-run's scope line, an error) printed only if it fails
  local tree=$1 mode=$2; shift 2
  container -v "$ci:/w:ro,Z" -v "$tree:/t:$mode,Z" -w /t "$IMAGE" /w/target/debug/tviburi-route "$@" 2>"$ci/rt.err" || { cat "$ci/rt.err" >&2; return 1; }
}
rt "$src" ro stale tests/mutants.tsv >"$work/stale" || { echo "the stale scan failed" >&2; exit 2; }

# Why a run is no verdict on its mutant (TVI-WO-1312 F24, F28), its first sign, or nothing. Each is a line no clean run
# prints (measured on the full suite); a platform's load error only on a row that edits one, as adv-removed plants them.
# From the run's own outputs: not the source trees it copies, nor a nested mutants.sh's (mutverdict plants these). From
# $work, because grep matches --exclude-dir against a command-line directory's whole path too.
# A sign's first line, after any line naming `not` is dropped (before head: a filtered line never hides a later one, #123 review, 3)
outs() { (cd "$work" && grep -rhoE --exclude-dir='*.tree' --exclude-dir=src --exclude-dir='mutants.*' "$@" spike.*) \
  | { grep -v "${not:-^\$}" || true; } | head -1 || true; }
# oomed ID: why row ID's run is no verdict for lack of memory (TVI-WO-1320, ruled 2026-12-26T21:35Z Q1), or nothing. Both are
# the run's own containers' signs, never the host's count (/proc/vmstat moved for none of the runner's managed OOMs, and for
# every other job's kill on a shared host). First, the kernel killed a process in one of its containers:
#   - on a CI runner, a sign file scripts/oom-sign wrote from inside the container (its cgroup's memory.events oom_kill; the
#     runner journals no unit for it and podman reports none, runs 52009741178 and 52012041456);
#   - on Furnace, a capped-run scope whose result the user manager holds as oom-kill (set as it stops the scope, which can still
#     be deactivating when the run ends: 3 of 10 plants read killed on --failed alone; kept loaded once failed), among those with a mount in this run's
#     own tree or outputs ($work/ID, and the spike.* it left: an earlier row's are removed), a nested run's (spike.*/mutants.*)
#     excepted. In-container readers die there, as systemd stops the scope on its OOM (1 of 9 read); the journal loses lines
#     under the suite's load (mutverdict 2026-12-26 22:04Z: one oom row's scope journaled its failure but not its start).
# Then Renode's own runtime ran out, which kills no process (8 of 10 of the runner's 200M runs, run 52009741178): in its renode.out,
# the exception, or the runtime's bare `Out of memory.` when it cannot make one (2 of 10 of oomrt's pwr.sh on a runner, run
# 52023594449). Neither is in any of 3,633 earlier renode.out on Furnace's /scratch. Last, a kernel count that could not be
# read is no verdict too (#141 review, S2): CI's `unread` (tests/ci/container.sh), or Furnace's scopes not listed. The sign
# files are read on every host, so t_mutverdict's planted ones hold each reason on Furnace and on CI.
oomed() {
  local x j u n=
  x=$(outs --include='*.oom' '^oom_kill [1-9][0-9]*')   # read on every host: off CI only a plant writes one
  if [ -z "$x" ] && [ "${TVIBURI_CI:-}" != 1 ]; then
    if ! j=$(systemctl --user list-units --all --plain --no-legend --full 'run-p*.scope' 2>/dev/null); then
      n="its scopes could not be listed (systemctl --user)"
    else
      for u in $(awk -v own="$(printf '%s\n' "$work/$1" "$work"/spike.*)" '
          BEGIN { n = split(own, P, "\n") }
          $1 ~ /^run-p[0-9]+-i[0-9]+\.scope$/ {   # each mount source (-v SRC:...) in its capped-run command, its description
            s = $0; while (match(s, / -v [^: ]+:/)) { m = substr(s, RSTART + 4, RLENGTH - 5); s = substr(s, RSTART + RLENGTH)
              for (k = 1; k <= n; k++) if (P[k] != "" && index(m "/", P[k] "/") == 1 && index(m, P[k] "/mutants.") != 1) { print $1; next } } }' <<<"$j"); do
        [ "$(systemctl --user show -p Result --value "$u" 2>/dev/null)" != oom-kill ] || { x=$u; break; }
      done
    fi
  fi
  [ -z "$x" ] || { echo "the kernel OOM-killed a process in its container ($x)"; return; }
  x=$(outs --include=renode.out 'System\.OutOfMemoryException|^Out of memory\.$')
  [ -z "$x" ] || { echo "Renode ran out of memory in its runtime ($x in its renode.out)"; return; }
  [ -n "$n" ] || n=$(outs --include='*.oom' '^unread: .*' | cut -c1-120)
  [ -z "$n" ] || echo "its OOM counter could not be read ($n)"
}

# TVI-WO-1323 (ruled 2026-12-28T17:00Z): TVIBURI_KEEP=DIR (CI's shard.yml, for the failed job's artifact) keeps a row's
# evidence before it is removed below: each renode.out and *.oom of its run, and its log, gzipped, under DIR/<this run's work>/<id>/.
# A row not killed, always; a killed row only with TVIBURI_KEEP_KILLED=1, which t_mutverdict's nested run sets (#136, run
# 52098413418: oomrt's run out of memory, with neither sign in its renode.out, read `killed oomrt by: pwr-second`). DIR/kept.tsv
# lists each file kept, skipped or failed, with its run's work, row id, path and size in bytes: one over 32 MiB, or one that
# would take the total kept past 256 MiB, is skipped; both caps on its size before gzip, the total summed from each line's last field, so an older DIR's four-column lines count too (TVI-WO-1324); one gzip could not write, failed.
keep() {
  local d=$TVIBURI_KEEP/${work##*/}/$1 f r b t s
  mkdir -p "$d" || return 0
  while IFS= read -r -d '' f; do
    r=${f#"$work"/}; b=$(stat -c %s "$f" 2>/dev/null) || continue
    t=$(awk -F'\t' '$1 == "kept" { s += $NF } END { print s + 0 }' "$TVIBURI_KEEP/kept.tsv" 2>/dev/null) || t=0
    if [ "$b" -gt 33554432 ] || [ $((t + b)) -gt 268435456 ]; then s=skipped
    elif mkdir -p "$(dirname "$d/$r")" && gzip -c "$f" >"$d/$r.gz"; then s=kept
    else rm -f "$d/$r.gz"; s=failed; fi   # no partial .gz (a full disk)
    printf '%s\t%s\t%s\t%s\t%s\n' "$s" "${work##*/}" "$1" "$r" "$b" >>"$TVIBURI_KEEP/kept.tsv"
  done < <(find "$work/$1.log" "$work"/spike.* \( -name '*.tree' -o -name 'mutants.*' -o -name src \) -prune -o -type f \
             \( -name renode.out -o -name '*.oom' -o -name "$1.log" \) -print0 2>/dev/null)
}

alive=0
while IFS=$'\t' read -r id file old new tests expect extra; do
  killed=0
  case "$id" in ''|'#'*) continue ;; esac
  [ -z "${TVIBURI_MUTANTS+set}" ] || case " $TVIBURI_MUTANTS " in *" $id "*) ;; *) continue ;; esac
  [ -n "$expect" ] && [ -z "$extra" ] && [ -z "${tests##*[a-z]*}" ] && case " $tests " in *" ${expect%%:*} "*) true ;; *) false ;; esac \
    || { echo "bad row $id: six non-empty fields required, the sixth one of the tests named, or a test and a label" >&2; exit 2; }
  if n=$(awk -F'\t' -v m="$id" '$1 == m { print $2; f = 1 } END { exit !f }' "$work/stale"); then
    echo "STALE  $id ($n: not run)"
    alive=$((alive + 1))
    continue
  fi
  tree=$work/$id
  mkdir "$tree"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$tree" -xf -
  rt "$tree" rw apply tests/mutants.tsv "$id" || { echo "$id: its edit could not be applied, though its old text is once in $file" >&2; exit 2; }
  rc=0
  TVIBURI_TESTS="$tests" TVIBURI_SCRATCH="$work" "$here/tests/spike.sh" "$tree" >"$work/$id.log" 2>&1 || rc=$?
  mem=$(oomed "$id")
  # The expected test's block: its lines before its `RAN` line, after the previous one.
  # A plain block is needlabel only beside an `ok` line (TVI-WO-1316 F-S2-8, ruled (d)): a helper's diagnostic could begin `FAIL `
  # (tests/1309/baselines.py's did until TVI-WO-1324; spike's t_reporters now refuses one), never `ok`, so an `ok` beside a failure
  # proves two real checks. A plain test whose mutant fails
  # every check is left to the clean run's `plain` record and --unlabelled, which CI runs over every shard.
  got=$(awk -v t="${expect%%:*}" -v l="${expect#*:}" -v labelled="$([ "$expect" != "${expect#*:}" ] && echo 1)" '
    /^RAN / { if (substr($0, 5) == t) for (i = 0; i < n; i++) {
                if (b[i] ~ /^FAIL [^ ]+: no verdict \(/) nv = 1
                else if (b[i] ~ /^FAIL / && (!labelled || index(b[i], "FAIL " l ": ") == 1)) hit = 1
                if (b[i] ~ /^ok  /) ok = 1
                '"$count"' }
              n = 0; next }
    { b[n++] = $0 }
    END { print nv ? "noverdict" : (!labelled && c > 1 && !plain) ? "needlabel" : (c > 1 && plain && ok) ? "needlabel" : hit ? "hit" : "miss" }' "$work/$id.log")
  invalid() {
    local x
    # TVI-WO-1316 F33, TVI-WO-1320: a run that ran out of memory is no verdict (oomed, above); first, since a killed rustc
    # prints `could not compile`. Its clean runs' `Killed` and renode-exit=137 are on purpose (crash, crash-console, crash-runner).
    [ -z "$mem" ] || { echo "$mem"; return; }
    x=$(outs --include='*.stdout' --include='*.out' --include='*.txt' --include='*.log' \
      'Tviburi\.cs\([0-9]+,[0-9]+\): error CS[0-9]{4}|error\[E[0-9]{4}\]|error: could not compile')
    [ -z "$x" ] || { echo "it does not build: $(sed -E 's/^.*(error CS[0-9]{4}|error\[E[0-9]{4}\]|error: could not compile).*$/\1/' <<<"$x")"; return; }
    x=$(outs --include='*.stdout' --include='*.txt' --include='*.out' 'renode-exit=124')   # scripts/renode-held's, or a harness's
    [ -z "$x" ] || { echo "Renode reached its time limit (exit 124): a hang, not a kill"; return; }
    # podman's own error line, or capped-run's refusal, in a case's container output or a sub-suite's (its regen runs a bare
    # container: 1316 adversarial pass, 3)
    x=$(outs --include='*.stdout' --include='*.sub.txt' '^Error: .*' | cut -c1-120)
    [ -z "$x" ] || { echo "its container did not run: $x"; return; }
    x=$(outs --include='*.stdout' --include='*.sub.txt' '^capped-run: .*(refusing to run|is not allowed here).*' | cut -c1-120)
    [ -z "$x" ] || { echo "its container did not run: $x"; return; }
    x=$( { grep -hoE '^(SyntaxError|IndentationError|TabError): .*' "$work/$id.log" || true   # a top-level test's Python stderr
           outs --include='*.stdout' --include='*.txt' --include='*.out' '^(SyntaxError|IndentationError|TabError): .*'; } | head -1 | cut -c1-100)
    [ -z "$x" ] || { echo "a Python file does not parse: $x"; return; }
    # TVI-WO-1316 F33: a shell or awk program that does not parse, in a check's condition (eval) or in a case's container,
    # so its check FAILs without judging the mutant. Each sign as its parser prints it, at a line's start (a nested run's
    # BROKEN line quotes one mid-line): bash and dash, `[Ss]yntax error` after `NAME: [eval: ][line ]N: `; mawk (the
    # image's awk), a compile error `awk: [FILE: ]line N: ` (its run-time errors read `run time error` or `cannot open`);
    # gawk (the host's), the caret line `awk: WHERE:N: ^ ` (its run-time errors have none). bash's unclosed quote or $( says
    # only `unexpected EOF while looking for matching` (5.2 and 5.3), and its run-time arithmetic error, which a kill may pass
    # through (an emptied value in $((...))), names its `error token is` and is not a sign (1316 adversarial pass, 1 and 5).
    local parse='^[^ ]+: ([^ ]+: )?(line )?[0-9]+: (.*[Ss]yntax error|unexpected EOF while looking for matching)|^awk: ([^ ]+: )?line [0-9]+: |^g?awk: .+:[0-9]+: +\^ '
    local notparse='error token is'   # bash's run-time arithmetic error (tests/1316/harness.sh reads both lines)
    x=$( { grep -hoE "($parse).*" "$work/$id.log" | { grep -v "$notparse" || true; } | head -1
           not=$notparse outs --include='*.stdout' --include='*.txt' --include='*.out' --include='*.log' "($parse).*"; } \
         | head -1 | sed -E 's|[^ ]*/([^/ ]+: )|\1|' | cut -c1-100)
    [ -z "$x" ] || { echo "a script does not parse: $x"; return; }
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
    echo "WRONG  $id (expects $expect, a test that makes several checks: the row must name one of their labels, which must be its own slugs; log $work/$id.log)"
    alive=$((alive + 1))
  elif [ $rc -eq 1 ] && [ "$got" = hit ]; then
    echo "killed $id by: $expect"; killed=1
  elif [ $rc -eq 1 ] && grep -q '^FAIL ' "$work/$id.log"; then
    echo "WRONG  $id (expects $expect; failed first: $(grep '^FAIL ' "$work/$id.log" | head -1 | cut -c6- | cut -c1-120); log $work/$id.log)"
    alive=$((alive + 1))
  else
    echo "ALIVE  $id (tests: $tests; spike.sh exit $rc; log $work/$id.log)"
    alive=$((alive + 1))
  fi
  [ -z "${TVIBURI_KEEP:-}" ] || { [ "$killed" = 1 ] && [ "${TVIBURI_KEEP_KILLED:-}" != 1 ]; } || keep "$id" || true
  rm -rf "${work:?}/$id" "$work"/spike.*
done <"$src/tests/mutants.tsv"

echo "outputs: $work"
[ $alive -eq 0 ] && echo "ALL MUTANTS KILLED" || { echo "$alive not killed (ALIVE, WRONG, BROKEN or STALE)"; exit 1; }
