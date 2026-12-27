#!/usr/bin/env bash
# bench/selftest.sh [SRC] — the bench kit's self-test on Furnace and in CI (TVI-WO-1313 (4)): no silicon, every script path and
# every address exercised. One container in the pinned tools image (bench/twin.sh) builds every ELF bench/rows.tsv names and
# boots each step with a twin (column 13) on the guarded twin with every guard recorded. Then, on the host:
#   (1) each ELF's sha256 is the one rows.tsv carries (the kit's ELFs are reproducible from this tree);
#   (2) each step's twin run: every guard witnessed, the monitor's reads all made, the done-marker written, and the first
#       would-refuse the row's rule as model/bench-checks.tsv names it (rows.tsv's twin column: "refuses"), or none ("passes");
#       a row whose twin column names another rule (refuses:RULE), or ",unfinished", is printed as a FLAG, never passed silently;
#       ruled:RULE is another rule the architect ruled to be the row's twin expectation (TVI-WO-1314 RULING 1): checked, no FLAG;
#   (3) bench/run.sh itself, through a probe-rs stand-in that serves the twin's read-back by address (its output in probe-rs
#       0.32's hex-table form): every group 1 row unattended with --allow-erase, then P2, P5 and P6 with their power-cycle and
#       RESET questions answered, then an ELF whose sha256 differs (refused), then a question left unanswered (unclear). The
#       stand-in keeps what run.sh writes until a reset: a power cycle confirmed that did not happen leaves the marker 0 (unclear).
#       Then the gates (F1 asked and a power cycle after it; F2 needs --allow-erase in every mode), the verdict rule's terms from
#       run.sh itself, and every row's verdict on the twin's read-back against the pinned list below.
# pinned (LC_ALL=C order): A1=confirms B1=refutes B2=refutes B3=unclear B4=refutes B5=refutes B6=refutes D1=refutes D2=unclear D3=unclear F1=refutes F2=refutes F3=confirms F4=refutes F5=refutes G1=confirms P1=unclear P2=unclear P3=confirms P5=confirms P6=confirms R10=refutes R13=refutes R1=unclear R3=refutes R9=confirms T1=refutes T2=confirms X1=unclear
# The twin's read-back is recorded, not judged: in recorded mode a would-refuse write passes on, so the twin may well read as
# a refute. SRC defaults to a `git archive HEAD` export. TVIBURI_CI=1: plain `podman run`, for a disposable CI runner only.
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tviburi-bench}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/selftest.XXXXXX")
if [ $# -ge 1 ]; then src=$(cd "$1" && pwd); else src=$work/src; mkdir "$src"; git -C "$here" archive HEAD | tar -x -C "$src"; fi
if [ "${TVIBURI_CI:-}" = 1 ]; then
  container() { podman run --rm --network none "$@"; }
else
  [ -x "$HOME/bin/capped-run" ] || { echo "selftest: no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }
fi
fails=0
ok() { echo "ok   $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

# (0) the results pin (TVI-WO-1314 item 5), on the host: every file under bench/results is pinned by its sha256 (this file's
# "# results pinned: <sha256> <path>" lines) and matches its pin, every pin's file is there, and every run row of
# model/bench-checks.tsv (not unrun) is a line of a pinned file: board, date, firmware sha256 and verdict as written ("refuted,
# ruled" for the file's "refutes"), the read-back the line's, or the line's then "; " and the ledger's note (a probe point).
# TVI-WO-1321: and no stray pin, duplicate id or excluded-only match (bench/pincheck.sh's header). A ruling's exclusion is a
# "# results excluded: <path> <id> <firmware sha256> <ruling>" line here. RULING 5's, for TVI-WO-1314b once it pins the
# 2026-12-24 file, is one such line for each line it does not count, with that line's firmware sha256: B4's and B5's 242c7b3
# confirms (1313 FEEDBACK line 102), and B3's and B5's 6d55870 lines (B3 and B5 count only from their fbc2047 lines), e.g.
# `bench/results/2026-12-24.tsv B4 <sha256> TVI-WO-1314 RULING 5`. Without B3's and B5's, those ids are on two lines and fail.
# One exclusion takes every line of its id and firmware, so a firmware run twice in one file is excluded or counted whole.
# BENCH_PINS_ONLY=1: this section (0) alone, then exit (tests/1314/sitting.sh's pinned case runs its plants).
# results pinned: d38c3a358224a272eb97d870fa539c9ac5daa48d5724d45919a10aa1764c1166 bench/results/2026-12-25.tsv
pincheck() { "$src/bench/pincheck.sh" "$1"; }   # pincheck <tree>: prints what fails, exit 1; nothing, exit 0
out=$(pincheck "$src") && ok "results pin: every results file pinned and matching, every run row a pinned line" || fail "results pin: $out"
# Its plants, on a copy of the committed pins, results and ledger: one byte changed in R14's recorded read-back, in the results
# file, and an unpinned results file, each fail by name.
pt=$work/pin; mkdir -p "$pt/bench" "$pt/model"
cp -a "$src/bench/results" "$pt/bench/"; cp "$src/bench/selftest.sh" "$pt/bench/"; cp "$src/model/bench-checks.tsv" "$src/model/bench-rulings.tsv" "$pt/model/"
out=$(pincheck "$pt") && ok "results pin plant: the copy, unchanged, passes" || fail "results pin plant, clean: $out"
sed -i 's/CKSEL_AFTER=0x02020200/CKSEL_AFTER=0x02020201/' "$pt/model/bench-checks.tsv"
planted() { ! out=$(pincheck "$pt") && grep -q "$1" <<<"$out"; }   # planted <what the failure says>
planted '^R14: its result is no line of a pinned results file$' && ok "results pin plant: one byte changed in R14's recorded read-back fails" || fail "results pin plant: a changed read-back: '$out'"
cp "$src/model/bench-checks.tsv" "$pt/model/"; sed -i 's/CKSEL_AFTER=0x02020200/CKSEL_AFTER=0x02020201/' "$pt/bench/results/2026-12-25.tsv"
planted '^bench/results/2026-12-25.tsv: sha256 [0-9a-f]*, pinned ' && ok "results pin plant: one byte changed in the results file fails its pin" || fail "results pin plant: a changed results file: '$out'"
cp "$src/bench/results/2026-12-25.tsv" "$pt/bench/results/"; : >"$pt/bench/results/2026-12-26.tsv"
planted 'bench/results/2026-12-26.tsv: not pinned' && ok "results pin plant: an unpinned results file fails" || fail "results pin plant: an unpinned file: '$out'"
# TVI-WO-1321's plants, each on the clean copy: a duplicate id (in a results file, then each ledger), a stray pin (outside
# bench/results by .., by an absolute path, a pinned link, a pin through a linked bench/results, and a directory), and a ruling's exclusion (the only match excluded; an exclusion that
# matches nothing; a second line for an id under another firmware, excluded, which passes). A results file changed is repinned.
r=bench/results/2026-12-25.tsv
clean() { rm -rf "$pt/bench/results"; cp -a "$src/bench/results" "$pt/bench/"; cp "$src/bench/selftest.sh" "$pt/bench/"
  cp "$src/model/bench-checks.tsv" "$src/model/bench-rulings.tsv" "$pt/model/"; }
pin() { echo "# results pinned: $(sha256sum <"$pt/$2" | cut -d' ' -f1) $1" >>"$pt/bench/selftest.sh"; }   # pin <as> <file>
repin() { sed -i "/^# results pinned: .* ${1//\//\\/}\$/d" "$pt/bench/selftest.sh"; pin "$1" "$1"; }
r14=$(grep $'^R14\t' "$src/$r"); fw=$(cut -f4 <<<"$r14")
clean; echo "$r14" >>"$pt/$r"; repin $r
planted "^$r: id R14 is on 2 counted lines\$" && ok "dup: a results file with two R14 lines fails, naming R14" || fail "dup: two R14 lines: '$out'"
clean; grep $'^[^\t]*\tR14\t' "$src/model/bench-checks.tsv" >>"$pt/model/bench-checks.tsv"
planted '^model/bench-checks.tsv: id R14 is on 2 rows$' && ok "dup: two R14 rows in model/bench-checks.tsv fail, naming R14" || fail "dup: two ledger rows: '$out'"
clean; grep $'^P4\t' "$src/model/bench-rulings.tsv" >>"$pt/model/bench-rulings.tsv"
planted '^model/bench-rulings.tsv: id P4 is on 2 rows$' && ok "dup: two P4 rows in model/bench-rulings.tsv fail, naming P4" || fail "dup: two rulings: '$out'"
clean; pin bench/results/../model/bench-checks.tsv model/bench-checks.tsv
planted '^bench/results/../model/bench-checks.tsv: a pin names a regular file directly under bench/results/, and this is not one$' \
  && ok "stray: a pin through .. fails, naming it" || fail "stray: a .. pin: '$out'"
clean; cp "$pt/model/bench-checks.tsv" "$work/abs.tsv"; echo "# results pinned: $(sha256sum <"$work/abs.tsv" | cut -d' ' -f1) $work/abs.tsv" >>"$pt/bench/selftest.sh"
planted "^$work/abs.tsv: a pin names a regular file directly under bench/results/, and this is not one\$" \
  && ok "stray: an absolute pin fails, naming it" || fail "stray: an absolute pin: '$out'"
clean; ln -s 2026-12-25.tsv "$pt/bench/results/link.tsv"; pin bench/results/link.tsv $r
planted '^bench/results/link.tsv: a pin names a regular file directly under bench/results/, and this is not one$' \
  && ok "stray: a pinned link fails, naming it" || fail "stray: a pinned link: '$out'"
clean; mv "$pt/bench/results" "$pt/real"; ln -s ../real "$pt/bench/results"
planted "^$r: a pin names a regular file directly under bench/results/, and this is not one; " \
  && ok "stray: a pin through a linked bench/results fails, naming it" || fail "stray: a linked bench/results: '$out'"
rm "$pt/bench/results"; mv "$pt/real" "$pt/bench/results"
clean; mkdir "$pt/bench/results/sub"; echo "# results pinned: $(printf %064d 0) bench/results/sub" >>"$pt/bench/selftest.sh"
planted '^bench/results/sub: a pin names a regular file directly under bench/results/, and this is not one$' \
  && ok "stray: a pinned directory fails, naming it" || fail "stray: a pinned directory: '$out'"
clean; echo "# results excluded: $r R14 $fw RULING X" >>"$pt/bench/selftest.sh"
planted '^R14: its only matching results lines are excluded (RULING X)$' && ok "excl: R14's only line excluded fails, naming R14 and the ruling" || fail "excl: R14 excluded: '$out'"
clean; echo "# results excluded: $r R14 ${fw/4/5} RULING X" >>"$pt/bench/selftest.sh"
planted "^$r R14 ${fw/4/5}: an exclusion that matches no line of a pinned results file\$" && ok "excl: an exclusion that matches no line fails" || fail "excl: a stray exclusion: '$out'"
clean; sed "s/$fw/${fw/4/5}/; s/\tconfirms\$/\trefutes/" <<<"$r14" >>"$pt/$r"; repin $r; echo "# results excluded: $r R14 ${fw/4/5} RULING X" >>"$pt/bench/selftest.sh"
out=$(pincheck "$pt") && ok "excl: a second R14 line under another firmware, excluded, is not counted: the copy passes" || fail "excl: an excluded second line: '$out'"
[ "${BENCH_PINS_ONLY:-}" != 1 ] || { [ "$fails" = 0 ] && echo "ALL PASS (section 0)"; exit $((fails > 0)); }

mkdir -p "$work/out"
echo "selftest: the twin, in $IMAGE (loadavg $(cut -d' ' -f1-3 /proc/loadavg))"
container -v "$src:/repo:ro,Z" -v "$work/out:/out:Z" "$IMAGE" bash /repo/bench/twin.sh </dev/null >"$work/twin.log" 2>&1 \
  || { cat "$work/twin.log"; fail "bench/twin.sh exited non-zero"; exit 1; }
grep '^twin: ' "$work/twin.log" || true

# The log race (TVI-WO-1314, ruled 2026-12-25T21:30Z). A would-refuse logged after RunFor returns, before the first read,
# stands for one Renode's asynchronous logger still held when the firmware's run ended. F3 is a passes row. A copy of
# bench/twin.sh that logs one there must name it among F3's rules. Before the fix, a second logFile at that point put such a
# record in read-log.txt, and the run read as passing (F2's two would-refuses, lost on 5ded88e).
lt=$work/late; mkdir -p "$lt/out"; cp -a "$src" "$lt/src"
cat >"$lt/late.line" <<'EOF'
    printf '%s\n' "log '{\"tviburi\":\"would-refuse\",\"seq\":99,\"rule\":\"TVI-LATE\"}'"
EOF
awk 'NR == FNR { l = $0; next } !d && /^    for nv in \$\{reads/ { print l; d = 1 } { print }' "$lt/late.line" "$src/bench/twin.sh" >"$lt/src/bench/twin.sh"
if ! grep -q TVI-LATE "$lt/src/bench/twin.sh"; then
  fail "late-record plant: no reads loop in bench/twin.sh to plant before"
elif container -v "$lt/src:/repo:ro,Z" -v "$lt/out:/out:Z" "$IMAGE" bash /repo/bench/twin.sh F3 </dev/null >"$lt/twin.log" 2>&1; then
  line=$(awk -F'\t' '$1 == "F3"' "$lt/out/twin.tsv")
  [ "$(cut -f4 <<<"$line")" = TVI-LATE ] && [[ $(cut -f6 <<<"$line") != *END=missing* ]] \
    && ok "late-record plant: a would-refuse logged after the run, before the first read, is F3's (one logFile, split at the first R- marker)" \
    || fail "late-record plant: F3's twin line is '$line', want rules TVI-LATE and the end marker in the log"
else
  fail "late-record plant: bench/twin.sh exited non-zero ($lt/twin.log)"
fi
rows=$src/bench/rows.tsv
nguards=$("$src/scripts/guards" | wc -w)

# (1) the ELFs' sha256
while IFS=$'\t' read -r id step group elf sha _; do
  case $id in \#*|'') continue ;; esac
  got=$(awk -v e="$elf" '$2 == e { print $1 }' "$work/out/elf/SHA256SUMS")
  [ "$got" = "$sha" ] && ok "$id step $step: $elf sha256 as rows.tsv" || fail "$id step $step: $elf built to sha256 '$got', rows.tsv carries $sha"
done <"$rows"

# (2) the twin's runs
while IFS=$'\t' read -r id step group elf sha before settle clear reads req conf ref twin _; do
  case $id in \#*|'') continue ;; esac
  [ "$twin" != - ] || continue
  twin=${twin%@*} # the virtual time the twin runs it, if not bench/twin.sh's default
  line=$(awk -F'\t' -v i="$id" -v s="$step" '$1 == i && $2 == s' "$work/out/twin.tsv")
  [ -n "$line" ] || { fail "$id step $step: no twin run"; continue; }
  IFS=$'\t' read -r _ _ _ got wit vals <<<"$line"
  rule=$(awk -F'\t' -v i="$id" '!/^#/ && $2 == i { print $3 }' "$src/model/bench-checks.tsv")
  want=${twin%%,*}; unfinished=0; [ "${twin#*,}" = unfinished ] && unfinished=1
  case $want in refuses) exp=$rule ;; refuses:*|ruled:*) exp=${want#*:} ;; passes) exp=- ;; *) fail "$id: rows.tsv twin '$twin'"; continue ;; esac
  [ "$wit" = "$nguards" ] || fail "$id step $step: $wit guard witnesses, not $nguards"
  case ",$vals," in *=none,*|*,END=missing,*) fail "$id step $step: a monitor read missing: $vals" ;; esac
  if [ $unfinished = 0 ]; then
    case ",$vals," in *,MARK=0xAF7E0002,*) ;; *) fail "$id step $step: the twin's run never wrote the done-marker: $vals" ;; esac
  fi
  first=${got%%,*}
  if [ "$first" = "$exp" ]; then
    ok "$id step $step: the twin's first would-refuse is ${exp/#-/none (passes)}${got#"$first"}; read-back $vals"
  else
    fail "$id step $step: the twin's would-refuses are '$got', the first wanted '$exp'"
  fi
  [ "$want" = refuses ] || [ "$want" = passes ] || [ "${want%%:*}" = ruled ] || echo "FLAG $id: the twin refuses $exp, not the row's $rule (rows.tsv twin column)"
  [ $unfinished = 0 ] || echo "FLAG $id: the twin's run does not reach the done-marker (rows.tsv twin column)"
done <"$rows"

# (3) bench/run.sh through a probe-rs stand-in serving the twin's read-back. Values by the ELF last downloaded and the address.
kit=$work/kit
mkdir -p "$kit/elf" "$kit/bin"
cp "$src/bench/run.sh" "$src/bench/rows.tsv" "$kit/"
cp "$work/out/elf/"*.elf "$kit/elf/"
awk -F'\t' 'NR == FNR { if (!/^#/ && NF > 1) for (k = split($9, r, ","); k > 0; k--) { split(r[k], nv, "="); addr[$4 " " nv[1]] = nv[2] }; next }
  { for (k = split($6, r, ","); k > 0; k--) { split(r[k], nv, "="); if ((n = $3 " " nv[1]) in addr) print $3, tolower(addr[n]), nv[2] } }' \
  "$rows" "$work/out/twin.tsv" | sort -u >"$kit/values.txt"
cat >"$kit/bin/probe-rs" <<'EOF'
#!/usr/bin/env bash
# The self-test's probe-rs: logs each call; `download` remembers the ELF; `read b32 A 1` answers from the twin's read-back.
# RAM as the board keeps it: a `write` holds its words (mem) until a `reset`, which runs the firmware (the twin's read-back
# again). A power cycle is invisible to probe-rs: with STUB_POWER=1 one happened, so the first read after RCC_RSR's flags are
# cleared (run.sh's before_power) finds the firmware's run; without it the words written before stay (no power-on).
k=$(cd "$(dirname "$0")/.." && pwd)
echo "$*" >>"$k/calls.log"
# run.sh's order, as verified on the bench machine: the subcommand, then --chip and the chip, then the rest.
[ "$1" = --version ] || { [ "$2" = --chip ] && [ -n "$3" ]; } || { echo "error: --chip not after the subcommand: $*" >&2; exit 2; }
case $1 in
  --version) echo "probe-rs 0.32.0 (selftest stand-in)" ;;
  download) for a in "$@"; do case $a in *.elf) [ -f "$a" ] || exit 1; basename "$a" >"$k/last-elf" ;; esac; done ;;
  write)
    [ "$4" = b32 ] || { echo "error: write grammar: $*" >&2; exit 2; }
    a=$(($5)); shift 5
    for w in "$@"; do printf '0x%08x 0x%08x\n' "$a" "$((w))" >>"$k/mem"; a=$((a + 4)); done
    if [ "$(printf '0x%08x' $(($a - 4)))" = 0x580244d0 ] && [ "$((w))" = 65536 ] && [ -n "${STUB_POWER:-}" ]; then : >"$k/power-on"; fi
    ;;
  reset) rm -f "$k/mem" "$k/power-on" ;;
  read)
    [ "$4" = b32 ] && [ "$6" = 1 ] || { echo "error: read grammar: $*" >&2; exit 2; }
    a=$(printf '%s' "$5" | tr 'A-F' 'a-f')
    [ "$a" = 0x5c001000 ] && { echo "5c001000: 20036450"; exit 0; }
    [ -f "$k/power-on" ] && rm -f "$k/mem" "$k/power-on"
    v=$(awk -v a="$(printf '0x%08x' $((a)))" '$1 == a { v = $2 } END { if (v != "") print v }' "$k/mem" 2>/dev/null)
    # override: lines "ELF ADDRESS VALUE" a case feeds in place of the twin's read-back (P3's and D1's requirements)
    [ -n "$v" ] || v=$(awk -v e="$(cat "$k/last-elf" 2>/dev/null)" -v a="$a" '$1 == e && $2 == a { print $3 }' "$k/override" 2>/dev/null)
    [ -n "$v" ] || v=$(awk -v e="$(cat "$k/last-elf" 2>/dev/null)" -v a="$a" '$1 == e && $2 == a { print $3 }' "$k/values.txt")
    [ -n "$v" ] || exit 1
    v=$(printf '%s' "${v#0x}" | tr 'A-F' 'a-f')
    if [ -n "${STUB_BARE:-}" ]; then printf '%s\n' "$v"; else printf '%s: %s\n' "${a#0x}" "$v"; fi
    ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$kit/bin/probe-rs"
export PATH="$kit/bin:$PATH" BENCH_RESULTS=$kit
nrows=$(awk -F'\t' '!/^#/ && NF > 1 && $3 == 1 { print $1 }' "$rows" | sort -u | wc -l)

rc=0; (cd "$kit" && ./run.sh --group 1 --unattended --allow-erase </dev/null) >"$work/group1.out" 2>&1 || rc=$?
cat "$work/group1.out"
res=$(ls "$kit"/results-*.tsv 2>/dev/null | head -n 1)
[ -n "$res" ] && ok "run.sh wrote $(basename "$res")" || fail "run.sh wrote no results file"
lines=$(grep -cE $'^[A-Z][0-9]+\tNUCLEO-H753ZI, DBGMCU_IDC 0x20036450, probe-rs 0.32.0 \\(selftest stand-in\\)\t[0-9]{4}-[0-9]{2}-[0-9]{2}\t[0-9a-f]{64}\t[^\t]+\t(confirms|refutes|unclear)$' "$res" || true)
[ "$lines" = $((nrows - 3)) ] && ok "unattended group 1: $lines result lines, each in bench-checks.tsv's result format" \
  || fail "unattended group 1: $lines well-formed result lines, want $((nrows - 3)) (every group 1 row but P2, P5 and P6)"
grep -q 'skipped:.*P2(needs a hand.*P5(needs a hand.*P6(needs a hand' "$work/group1.out" && ok "unattended: P2, P5 and P6 skipped and listed" || fail "unattended: P2, P5 and P6 not listed as skipped"
[ $rc = 1 ] && ok "unattended: exit 1, for a row that did not confirm on the twin's read-back" || fail "unattended: exit $rc, not 1 (rows that do not confirm on the twin; 2 is run.sh's die)"
grep -qE '^D2 unclear: .*requirement not met' "$work/group1.out" && ok "unattended: D2's twin run, EN cleared before its PAR write, read as unclear (its own line: requirement not met)" || fail "unattended: D2's unmet requirement not reported on D2's line"
seq=$(grep -E '^(download|write|reset)' "$kit/calls.log" | head -n 3 | cut -d' ' -f1 | paste -sd' ' -)
[ "$seq" = "download write reset" ] && ok "flash order: download, write (the marker zeroed), reset" || fail "flash order: '$seq'"
grep -q '^write --chip [^ ]* b32 0x20000400 0$' "$kit/calls.log" && ok "D1's DTCM word zeroed before its run" || fail "D1's 0x20000400 not zeroed"
grep -q '^download --chip [^ ]* --verify .*bench-f2.elf' "$kit/calls.log" && ok "--allow-erase: F2 ran" || fail "--allow-erase: F2 did not run"

for id in P2 P5 P6; do
  # These take the read's word bare, as a probe-rs that prints it without the address would (run.sh takes either).
  : >"$kit/calls.log"
  rc=0; (cd "$kit" && printf '\n\n\n\n' | STUB_BARE=1 STUB_POWER=1 ./run.sh "$id") >"$work/$id.out" 2>&1 || rc=$?
  cp "$kit/calls.log" "$work/$id.calls"
  cat "$work/$id.out"
  grep -qE "^$id"$'\t'".*"$'\t'"(confirms|refutes|unclear)$" "$work/$id.out" && ok "$id attended: one result line, its questions answered" || fail "$id attended: no result line"
done
grep -qE $'^P5\t.*CR3_AT_BOOT=0x00000046 ' "$work/P5.out" && ok "P5: the read's bare word parsed" || fail "P5: a bare word not parsed"
# Before a power cycle: no reset; the words zeroed and RCC_RSR's flags cleared (RMVF set, then reset), with the core halted.
seq=$(grep -E '^(download|write|reset|read)' "$work/P5.calls" | grep -v 0x5C001000 | head -n 5 | sed -E 's/ --chip [^ ]+//; s/^(download|read) .*/\1/' | paste -sd'|' -)
[ "$seq" = "download|write b32 0x20000100 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0|write b32 0x580244D0 0x00010000|write b32 0x580244D0 0|read" ] \
  && ok "P5 (flash, power): download, the words zeroed, RCC_RSR's flags cleared, no reset, then the reads" || fail "P5's calls before its power cycle: '$seq'"
# A power cycle confirmed that never happened: the words zeroed before it stay, so the row is unclear, never a verdict.
rc=0; (cd "$kit" && printf '\n' | ./run.sh P5) >"$work/nopower.out" 2>&1 || rc=$?
grep -qE $'^P5\t.*MARK=0x00000000 .*\tunclear$' "$work/nopower.out" && grep -q 'requirement not met.*never reached its end' "$work/nopower.out" \
  && ok "P5 with Enter and no power cycle: MARK 0, unclear (the reset run's proof is gone)" || fail "P5 without a power cycle was not unclear"
grep -q 'POWER CYCLE' "$work/P2.out" && grep -q 'Press RESET' "$work/P2.out" && ok "P2: the power-cycle and RESET questions asked" || fail "P2: a question missing"
grep -qE $'^P2\t[^\t]+\t[^\t]+\t[0-9a-f]{64}\t[^\t]*\\(firmware bench-p2r.elf sha256 [0-9a-f]{64}\\)' "$work/P2.out" \
  && ok "P2: one sha256 in its firmware column (as tools/tviburi-release reads it), its second ELF's in the read-back" || fail "P2: its firmware column or read-back"

cp "$kit/elf/bench-b1.elf" "$work/b1.elf"; printf 'x' >>"$kit/elf/bench-b1.elf"
(cd "$kit" && ./run.sh B1 </dev/null) >"$work/tamper.out" 2>&1 && fail "a changed ELF ran" || true
grep -q 'REFUSED: bench-b1.elf sha256' "$work/tamper.out" && grep -qE $'^B1\t.*\tunclear$' "$work/tamper.out" && ok "a changed ELF is refused (unclear), never flashed" || fail "a changed ELF was not refused"
cp "$work/b1.elf" "$kit/elf/bench-b1.elf"
(cd "$kit" && ./run.sh P5 </dev/null) >"$work/eof.out" 2>&1 || true
grep -q 'no answer to the power-cycle question' "$work/eof.out" && grep -qE $'^P5\t.*\tunclear$' "$work/eof.out" && ok "no answer (end of input) is unclear, never a guess" || fail "end of input not read as unclear"

# Group 2: one run serves R1 and B6 (one scope prompt, one flash); an answer other than y/n is asked again; G1's line.
: >"$kit/calls.log"
rc=0; (cd "$kit" && printf '\nmaybe\nn\n\nn\n' | ./run.sh R1 B6 G1) >"$work/g2.out" 2>&1 || rc=$?
cat "$work/g2.out"
[ "$(grep -c '^download' "$kit/calls.log")" = 2 ] && [ "$(grep -c 'Set the scope' "$work/g2.out")" = 2 ] \
  && ok "group 2: R1 and B6 one run (one flash, one scope prompt), G1 its own" || fail "group 2: R1 and B6 not one run"
grep -qE $'^B6\t.*SCK=n .*\t' "$work/g2.out" && grep -q 'the run of R1' "$work/g2.out" && grep -q 'answer y, n or skip' "$work/g2.out" \
  && ok "group 2: B6 judged on R1's read-back, its answer recorded; a stray answer asked again" || fail "group 2: B6's reuse or the y/n check"
[ "$(grep -cE $'^(R1|B6|G1)\t[^\t]+\t[^\t]+\t[0-9a-f]{64}\t[^\t]+\t(confirms|refutes|unclear)$' "$work/g2.out")" = 3 ] \
  && ok "group 2: three result lines" || fail "group 2: result lines"

# Group 3 unattended: the out-of-envelope rows and P1 (ten power cycles) skipped and listed; a missing serial port is unclear.
rc=0; (cd "$kit" && BENCH_TTY=$work/no-such-tty ./run.sh --group 3 --unattended </dev/null) >"$work/g3.out" 2>&1 || rc=$?
cat "$work/g3.out"
grep -q 'F1(out of envelope' "$work/g3.out" && grep -q 'P4(out of envelope' "$work/g3.out" && grep -q 'R12(out of envelope' "$work/g3.out" \
  && grep -q 'P1(needs a hand' "$work/g3.out" && ok "group 3 unattended: F1, P4, R12 and P1 skipped and listed" || fail "group 3 unattended: a skip missing"
grep -q 'no serial port' "$work/g3.out" && grep -qE $'^D3\t.*\tunclear$' "$work/g3.out" && ok "group 3: no serial port is unclear (D3)" || fail "group 3: D3 without a port"

# --unattended holds for a row named too: F2 without --allow-erase is skipped, never flashed.
: >"$kit/calls.log"
(cd "$kit" && ./run.sh --unattended F2 </dev/null) >"$work/f2u.out" 2>&1 || true
grep -q 'F2 skipped (unattended): erases' "$work/f2u.out" && ! grep -q '^download' "$kit/calls.log" \
  && ok "--unattended F2: skipped without --allow-erase, nothing flashed" || fail "--unattended F2 was not skipped"
# P1's ten power-ons are ten runs: no step reuses another's read-back.
(cd "$kit" && yes '' | head -n 20 | STUB_POWER=1 ./run.sh P1) >"$work/p1.out" 2>&1 || true
[ "$(grep -c 'POWER CYCLE' "$work/p1.out")" = 10 ] && ! grep -q 'the run of' "$work/p1.out" \
  && ok "P1: ten power cycles asked, none reused" || fail "P1: $(grep -c 'POWER CYCLE' "$work/p1.out") power cycles asked"

# An out-of-envelope row, run by name, is asked first and carries the owner's approval beside its result; no y, or no power
# cycle after it, and nothing more runs. F2 named without --allow-erase is skipped in an attended run too.
rc=0; (cd "$kit" && printf 'y\n\n' | ./run.sh F1) >"$work/f1.out" 2>&1 || rc=$?
grep -qE $'^F1\t' "$work/f1.out" && grep -q "F1 ran out of envelope with the owner's approval" "$work/f1.out" && grep -q 'POWER CYCLE after F1' "$work/f1.out" \
  && ok "F1: asked first, the owner's approval recorded with its result, a power cycle asked after it" || fail "F1: the question, the approval or the power cycle missing"
: >"$kit/calls.log"
rc=0; (cd "$kit" && printf 'n\n' | ./run.sh F1 B1) >"$work/f1n.out" 2>&1 || rc=$?
grep -q 'F1 skipped: the answer to running it was not y' "$work/f1n.out" && ! grep -q 'bench-f1.elf' "$kit/calls.log" && grep -qE $'^B1\t' "$work/f1n.out" \
  && ok "F1 answered n: skipped, never flashed; B1 runs" || fail "F1 answered n was not skipped"
: >"$kit/calls.log"
rc=0; (cd "$kit" && printf 'y\n' | ./run.sh F1 B1) >"$work/f1s.out" 2>&1 || rc=$?
[ $rc = 1 ] && grep -q 'stopped after F1: no power cycle confirmed' "$work/f1s.out" && ! grep -q 'bench-b1.elf' "$kit/calls.log" \
  && ok "F1 with no power cycle confirmed after it: the run stops (exit 1), B1 never flashed" || fail "F1 without a power cycle did not stop the run (exit $rc)"
: >"$kit/calls.log"
(cd "$kit" && ./run.sh F2 </dev/null) >"$work/f2a.out" 2>&1 || true
grep -q 'F2 skipped: erases' "$work/f2a.out" && ! grep -q '^download' "$kit/calls.log" \
  && ok "F2 attended without --allow-erase: skipped, nothing flashed" || fail "F2 attended without --allow-erase ran"

# The requirements a twin read-back always meets, fed values that do not meet them: P3 with USB33RDY never dropped
# (STILL_READY 1), D1 with no stream end (LISR 0) and its word still 0. Each is unclear, never the verdict its other terms give.
printf 'bench-p3.elf 0x20000114 0x00000001\n' >"$kit/override"
rc=0; (cd "$kit" && ./run.sh P3 </dev/null) >"$work/p3still.out" 2>&1 || rc=$?
grep -qE $'^P3\t.*\tunclear$' "$work/p3still.out" && grep -q 'requirement not met (MARK=AF7E0002,STILL_READY=0)' "$work/p3still.out" \
  && ok "P3 with STILL_READY 1: unclear (requirement not met)" || fail "P3 with STILL_READY 1 was not unclear"
printf 'dma-tcm.elf 0x40020000 0x00000000\ndma-tcm.elf 0x20000400 0x00000000\n' >"$kit/override"
rc=0; (cd "$kit" && ./run.sh D1 </dev/null) >"$work/d1noend.out" 2>&1 || rc=$?
grep -qE $'^D1\t.*\tunclear$' "$work/d1noend.out" && grep -q 'requirement not met (MARK=AF7E0002,LISR&28!=0)' "$work/d1noend.out" \
  && ok "D1 with LISR 0 and DEST 0: unclear (no stream end), not a confirm" || fail "D1 with no stream end was not unclear"
rm -f "$kit/override"

# The verdict rule's parts, from run.sh itself: a mask, !=, |, an unread value (never holds, either way), and "-".
tv=$(bash -c 'set -u; declare -A V; '"$(sed -n '/^term() {/,/^}/p; /^holds() {/,/^}/p' "$kit/run.sh")"'
V[A]=0x000000F0; V[B]=unread
r=; for c in "A&F0=F0" "A&0F=0" "A=F0" "A!=F0" "A!=0" "A=1|A=F0" "A=F0,B=0" "B!=0" "B=0" "-" "A&F0!=F0"; do
  if holds "$c"; then r="$r $c:1(${which})"; else r="$r $c:0"; fi; done; echo "$r"' 2>&1)
[ "$tv" = " A&F0=F0:1(A&F0=F0) A&0F=0:1(A&0F=0) A=F0:1(A=F0) A!=F0:0 A!=0:1(A!=0) A=1|A=F0:1(A=F0) A=F0,B=0:0 B!=0:0 B=0:0 -:0 A&F0!=F0:0" ] \
  && ok "term/holds: a mask, !=, | (the alternative that holds named), an unread value and - as specified" || fail "term/holds:$tv"
# P1's band thresholds (TVI-WO-1314 item 3), which the twin's read-back (1314 cycles: the band plus its poll) never meets, judged
# by P1's own confirms and refutes (rows.tsv, step 1) on fed values: VOS = 1312 cycles (0x520, the band's end) confirms; 0x521 meets
# neither; 0x600 (24 us) refutes; VOSRDY 1 at the first read (no band) refutes; ACTVOSRDY at 1024 cycles refutes. "c r" per case.
p1=$(awk -F'\t' '$1 == "P1" && $2 == 1 { print $11 "\t" $12 }' "$kit/rows.tsv")
tv=$(P1C=${p1%%$'\t'*} P1R=${p1#*$'\t'} bash -c 'set -u; declare -A V; '"$(sed -n '/^term() {/,/^}/p; /^holds() {/,/^}/p' "$kit/run.sh")"'
r=; for c in 0/520/0 0/521/0 0/600/0 0/400/2000 400/400/0; do
  IFS=/ read -r x y z <<<"$c"; printf -v V[ACT] 0x%08X 0x$x; printf -v V[VOS] 0x%08X 0x$y; printf -v V[VOSRDY_FIRST] 0x%08X 0x$z
  a=0; holds "$P1C" && a=1; b=0; holds "$P1R" && b=1; r="$r $c:$a$b"; done; echo "$r"' 2>&1)
[ "$tv" = " 0/520/0:10 0/521/0:00 0/600/0:01 0/400/2000:01 400/400/0:01" ] \
  && ok "P1's terms on fed values: 0x520 confirms, 0x521 neither, 0x600, VOSRDY 1 at once and ACTVOSRDY at 1024 refute" || fail "P1's terms:$tv"

# Every row's verdict on the twin's read-back, pinned (Renode's SetSeed 1: the read-backs repeat). A judge with confirms and
# refutes swapped, or a term read wrongly, moves one of these.
pinned="$(sed -n 's/^# pinned (LC_ALL=C order): //p' "$src/bench/selftest.sh")"
got_v=$(cat "$work/group1.out" "$work/P2.out" "$work/P5.out" "$work/P6.out" "$work/g2.out" "$work/g3.out" "$work/f1.out" "$work/p1.out" \
  | awk -F'\t' '/^[A-Z][0-9]+\t/ && NF == 6 { print $1 "=" $6 }' | LC_ALL=C sort -u | paste -sd' ' -)
[ "$got_v" = "$pinned" ] && ok "every row's verdict on the twin as pinned ($(wc -w <<<"$pinned") rows)" || fail "verdicts on the twin: '$got_v', pinned '$pinned'"

echo "selftest: $fails failure(s); work in $work"
[ $fails = 0 ]
