#!/usr/bin/env bash
# tests/spike.sh [SRC] — the acceptance suite (TVI-WO-0100 onward; the release, TVI-WO-1200), run on the host.
# SRC defaults to a `git archive HEAD` export of this repository, so what is tested is what is
# committed. Each run is one container in the pinned tools image, with no network and the source
# mounted read-only. Outputs go under ${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}.
#
#   TVIBURI_TESTS="modf conditions ..."  run only these tests, or a group: "acceptance" (the default),
#                                        "adversarial" (tests/adversarial.sh) or "all". After each test returns,
#                                        a line `RAN <test>` (TVI-WO-1202: a CI shard's record of what it ran).
#   TVIBURI_TESTS=list                   print every test of "all", one per line, in the suite's order, and run
#                                        nothing (TVI-WO-1202: the tree's own list, for the shard plan and the aggregate).
#   TVIBURI_CI=1                         run containers with plain `podman run`. Only for a
#                                        disposable CI runner; elsewhere ~/bin/capped-run is required.
# Exit 0 only if every selected test passed.
set -euo pipefail

IMAGE=ghcr.io/clearforge-llc/aethelgard-tools@sha256:8fa6db499afb6997d318c8ea3433fc5dcce5521933227794209dca140e0b44d3
ACCEPTANCE="unit modf modeled ardupilot generated field stable cfg2first iolock rmw forge stock-forge stock-modf modf-page removed-console crash-console crash-runner nomark conditions fields load crash identity verify reproducible manifest lognames guards teardown witnessed recorded allowlist held pipes splitline mutstale mutverdict keep reporters routeself labelrecord onmain"
ADVERSARIAL="adv-removed adv-extra-arg adv-bad-variant adv-hook adv-loglevel adv-spray adv-noend adv-version adv-recorded adv-noname adv-release adv-cache adv-bench"
ACCEPTANCE="$ACCEPTANCE imagepin"   # TVI-WO-1312 F26: the one image pin, held to Aethelgard's
ACCEPTANCE="$ACCEPTANCE budgetlisted"   # TVI-WO-1310c: budget-tests' runner class and its verdicts on a listed one
ACCEPTANCE="$ACCEPTANCE budgetrow"   # #122's review: a boot with no console reaches the budget judge, refused by name
# TVI-WO-1301: DS12117 Rev 10's AF table against ST's open pin data, every disagreement ruled (tools/tviburi-afcheck).
ACCEPTANCE="$ACCEPTANCE afcheck"
# The guards' suites (TVI-WO-1316 R1: the one map from suite to file). Each row's cases are its file's CASES line; each case is
# a test here, <suite>-<case>, in the acceptance group, run by t_sub. A new suite is one row (no apostrophe: the table is quoted).
SUITES='
rcc     1300/rcc.sh      TVI-WO-1300: the RCC guard
gpio    1301/gpio.sh     TVI-WO-1301: the GPIO guard
timer   1302/timer.sh    TVI-WO-1302: the timer guard
dma     1303/dma.sh      TVI-WO-1303: the DMA guard
flash   1304/flash.sh    TVI-WO-1304: the flash guard
usart   1305/usart.sh    TVI-WO-1305: the USART guard
i2c     1306/i2c.sh      TVI-WO-1306: the I2C guard
adc     1307/adc.sh      TVI-WO-1307: the ADC guard
dmamux  1308/dmamux.sh   TVI-WO-1308: the DMAMUX1 guard
pwr     1308/pwr.sh      TVI-WO-1308: the PWR guard
enable  1311/enable.sh   TVI-WO-1311: the clock-off rule
dshot   1315/dshot.sh    TVI-WO-1315: DShot, a timer update DMA request pacing DMA
harness 1316/harness.sh  TVI-WO-1316: the mutation harness and the suite table
sitting 1314/sitting.sh  TVI-WO-1314: the release reader takes refuted, ruled
pages   1319/pages.sh    TVI-WO-1319: each guard field row cites the page that heads its field
'
while read -r suite file _; do
  [ -n "$suite" ] || continue
  cases=$(sed -n 's/^CASES="\(.*\)"$/\1/p' "$(dirname "$0")/$file") && [ -n "$cases" ] \
    || { echo "SUITES: $suite's $file holds no CASES line" >&2; exit 2; }   # never a suite dropped unseen (1316 adversarial pass, 2)
  for c in $cases; do
    ACCEPTANCE="$ACCEPTANCE $suite-$c"
    eval "t_$suite-$c() { t_sub tests/$file $suite-$c $c; }"
  done
done <<<"$SUITES"
ALL="$ACCEPTANCE $ADVERSARIAL"
if [ "${TVIBURI_TESTS:-}" = list ]; then printf '%s\n' $ALL; exit 0; fi
here=$(cd "$(dirname "$0")/.." && pwd)
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/spike.XXXXXX")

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

. "$src/tests/1309/supply.sh"   # plant_lines (TVI-WO-1309 S3b)
. "$src/tests/1309/pins.sh"   # pin_lines (TVI-WO-1309 S4a): a plant that starts a bus routes its pins first
mapfile -t pins_spi1 < <(pin_lines spi1)
fails=0
# A check's label is its text up to the first ": " (TVI-WO-1312 F24): a mutant row's expect, <test>:<label>, names one.
check() { labels+=("${1%%: *}"); if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
pinned() { # pinned <n> <command...>: the command n times, each in a subshell pinned to this process's first allowed CPU (read
  # from Cpus_allowed_list, never a literal: a runner may have fewer), under this suite's pipefail; prints how many passed. A
  # pipe into `grep -q` whose writer outlives the match fails there every time (TVI-WO-1322 step 0: 200 of 200 at 1.2 MiB).
  local n=$1 i ok=0 cpu; shift; cpu=$(sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status); cpu=${cpu%%[,-]*}
  for ((i = 0; i < n; i++)); do ( taskset -cp "$cpu" "$BASHPID" >/dev/null && "$@" ) && ok=$((ok + 1)); done
  echo "pinned: $ok of $n passed on CPU $cpu: $*" >&2; echo "$ok"; }   # the count in the log, a mutant's kill included
labelled() { # labelled <test>: a test made a check (TVI-WO-1312 F30; t_sub counts its case's), and one that made more than one
  # gave each a distinct label, a lower-case word. No check is "no verdict", which tests/mutants.sh never counts as a kill.
  [ ${#labels[@]} -gt 0 ] || { echo "FAIL $1: no verdict (it made no check)"; fails=$((fails + 1)); return 0; }
  [ ${#labels[@]} -gt 1 ] || return 0
  local bad; bad=$({ printf '%s\n' "${labels[@]}" | grep -vxE '[a-z0-9][a-z0-9.-]*'; printf '%s\n' "${labels[@]}" | sort | uniq -d; } | sort -u | paste -sd' ')
  [ -z "$bad" ] || { echo "FAIL $1 labels: its ${#labels[@]} checks need distinct labels (<label>: <text>), not: $bad"; fails=$((fails + 1)); }
}

pod() { # pod <name> <tree> [podman args...] -- <command...>: one container; sets $rc; outputs in $work/<name>
  local name=$1 tree=$2; shift 2
  local extra=()
  while [ "$1" != -- ]; do extra+=("$1"); shift; done
  shift
  mkdir "$work/$name"
  rc=0
  container "${extra[@]}" -v "$tree:/repo:ro,Z" -v "$work/$name:/out:Z" \
    "$IMAGE" "$@" </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
}

run() { # run <name> <variant> [tree]: the runner on <tree> (default: the source under test)
  pod "$1" "${3:-$src}" -- /repo/scripts/tviburi-spike "$2"
  echo "--- $1 ($2): exit $rc"; grep -E '^(VERDICT|CHECK|PROBLEM)' "$work/$1.stdout" || true
}

renode_in() { # renode_in <name> <tree> <resc> [podman args...]: the release, Renode on a monitor script, the check
  local name=$1 tree=$2 resc=$3; shift 3
  pod "$name" "$tree" -v "$work/check-build:/check:ro,Z" "$@" -- sh -c "v=\$(/repo/scripts/build-release) || exit 9; \
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain $resc >/out/renode.out 2>&1; \
    echo renode-exit=\$?; /check/debug/tviburi-check \$v /out/renode-log.txt \$(/repo/scripts/guards)"
}

version_of() { # version_of <name>: the release hash of the release a run built, sha256:<hex>
  echo "sha256:$(sha256sum <"$work/$1/release/MANIFEST" | cut -c1-64)"
}

spi1_records() { # spi1_records <name> <python expr over `recs`>: every spi1 record in a run's log, in order
  python3 -I -c '
import json, re, sys
recs = [json.loads(m.group(1)) for m in (re.search(r"\] spi1: (\{\"tviburi\".*)$", l.rstrip("\r\n")) for l in open(sys.argv[1])) if m]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$work/$1/renode-log.txt" "$2"
}

fixture() { # fixture <name> <file> <old> <new>: a copy of the source with one exact edit
  mkdir "$work/$1.tree"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$work/$1.tree" -xf -
  python3 -I -c 'import sys; p,o,n=sys.argv[1:4]; s=open(p).read(); assert s.count(o)==1; open(p,"w").write(s.replace(o,n))' \
    "$work/$1.tree/$2" "$3" "$4"
}

prelude_line='machine LoadPlatformDescription @/repo/model/tviburi-nucleo-h753zi.repl'
# The platform's guarded spi1, and the stock model in its place (which has no `mode` property).
guarded_spi1='spi1: Tviburi.GuardedSTM32H7_SPI @ {
        sysbus 0x40013000;
        tviburiRcc RegistrationPeripheralAlias.SPI1
    }
    mode: "enforcing"'
# spi1's mode line in the board: unique, because the RCC guard's own mode line follows its hseFrequency, not a brace
spi1_mode='    }
    mode: "enforcing"'
stock_spi1='spi1: SPI.STM32H7_SPI @ {
        sysbus 0x40013000;
        tviburiRcc RegistrationPeripheralAlias.SPI1
    }'

records() { # records <stdout> <python expr over `recs`>: the check's REFUSAL lines, parsed
  python3 -I -c '
import json, sys
recs = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL ")]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$1" "$2"
}

fields='(len(recs) == 1 and all(isinstance(recs[0].get(k), str) and recs[0][k].strip() for k in
  ("rule", "peripheral", "register", "bit", "condition", "model_version", "citation", "state"))
  and recs[0]["peripheral"] == "sysbus.spi1" and recs[0]["model_version"].startswith("sha256:")
  and len(recs[0]["model_version"]) == 71 and "RM0433 Rev 9" in recs[0]["citation"])'
forged_in() { grep -q 'usart3: .*{"tviburi":"witness"' "$work/$1/renode-log.txt"; }

t_unit() {
  pod unit "$src" -- sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home;
    cargo test --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target &&
    cargo test --offline --locked --manifest-path /repo/tools/tviburi-release/Cargo.toml --target-dir /out/target &&
    cargo test --offline --locked --manifest-path /repo/tools/tviburi-budget/Cargo.toml --target-dir /out/target'
  check "reference check, release program and budget judge: unit tests pass" '[ $rc -eq 0 ]'
}

t_imagepin() { # TVI-WO-1312 F26: tests/ci/image-pin.sh holds this tree's one pin to a copy of Aethelgard's, and anything
  # but one pin on each side is no comparison (exit 2). .github/workflows/image-pin.yml runs it on the live file.
  local d=$work/imagepin img same drift tag empty missing two other none junk
  mkdir -p "$d/two/tests" "$d/other/tests" "$d/none/tests"
  img=$(sed -n 's/^IMAGE=//p' "$src/tests/spike.sh")
  printf '%s\n' "$img" >"$d/same"
  printf '%s%s\n' "${img%?}" "$([ "${img: -1}" = 0 ] && echo 1 || echo 0)" >"$d/drift"
  printf '%s\n' "${img%@*}:latest" >"$d/tag"
  : >"$d/empty"
  printf 'IMAGE=%s\nIMAGE=%s\n' "$img" "$img" >"$d/two/tests/spike.sh"
  printf 'IMAGE=%s\nIMAGE=latest\n' "$img" >"$d/other/tests/spike.sh"
  printf 'ACCEPTANCE=unit\n' >"$d/none/tests/spike.sh"
  printf '%s\n# a comment\n' "$img" >"$d/junk"
  imagepin_run() { local o r=0; o=$(sh "$src/tests/ci/image-pin.sh" "$@" 2>&1) || r=$?; printf '%s %s' "$r" "$o"; }
  same=$(imagepin_run "$d/same"); drift=$(imagepin_run "$d/drift"); tag=$(imagepin_run "$d/tag")
  empty=$(imagepin_run "$d/empty"); missing=$(imagepin_run "$d/absent"); two=$(imagepin_run "$d/same" "$d/two")
  other=$(imagepin_run "$d/same" "$d/other"); none=$(imagepin_run "$d/same" "$d/none"); junk=$(imagepin_run "$d/junk")
  check "pin-same: the tree's own pin, one line as Aethelgard's file holds it, passes" '[ "${same%% *}" = 0 ]'
  check "pin-drift: one digest digit changed is IMAGE DRIFT (exit 1), naming both pins" \
    '[ "${drift%% *}" = 1 ] && grep -qF "Tviburi pins $img; Aethelgard main pins $(cat "$d/drift")" <<<"$drift"'
  check "pin-tag: a tag in place of a digest is no comparison (exit 2)" '[ "${tag%% *}" = 2 ]'
  check "pin-empty: an empty fetch is no comparison (exit 2)" '[ "${empty%% *}" = 2 ]'
  check "pin-missing: no fetched file is no comparison (exit 2)" '[ "${missing%% *}" = 2 ]'
  check "pin-two: a tree that pins twice is no comparison (exit 2)" '[ "${two%% *}" = 2 ]'
  check "pin-other: a tree with its pin and a second IMAGE= is no comparison (exit 2)" '[ "${other%% *}" = 2 ]'
  check "pin-none: a tree with no IMAGE= is no comparison (exit 2)" '[ "${none%% *}" = 2 ]'
  check "pin-junk: Aethelgard's pin with a second line is no comparison (exit 2)" '[ "${junk%% *}" = 2 ]'
}

t_budgetlisted() { # TVI-WO-1310c (the review of #116, 2026-12-25T04:20Z): tests/1201/runner-class.sh off any listed runner.
  # The runner class read from a planted cpuinfo, its lookup in a planted not-judged list (trimmed at both ends, then no empty
  # line or `#` comment is a model), and budget-tests' two verdicts on a listed class: the step's output it accepts, and its
  # own end, NOT JUDGED (exit 3) and never green, while a failure still fails (exit 1). test-budget.sh runs them for real.
  local d=$work/budgetlisted m="Intel(R) Test CPU" nj two refuse medians
  mkdir -p "$d"
  . "$src/tests/1201/runner-class.sh"
  printf 'processor\t: 0\nmodel name\t:  \t%s \t\nflags\t\t: fpu\nmodel name\t: Other CPU\n' "$m" >"$d/cpuinfo"
  printf '# a comment\n\n   %s \t\n  # Intel(R) Indented Comment\n' "$m" >"$d/list"
  is() { if listed_class "$1" "$d/list"; then echo yes; else echo no; fi; }
  lp() { local o r=0; o=$(listed_planted "$m" "$@") || r=$?; printf '%s %s' "$r" "$o"; }
  be() { local o r=0; o=$(budget_tests_end "$@") || r=$?; printf '%s %s' "$r" "$o"; }
  nj="NOT JUDGED: runner class $m, where main's early spike masks about 200 MiB of later growth (1310c-F1)"
  two=$nj$'\n'"PASS: every boot counts"
  refuse=$nj$'\n'"REFUSE budget: over" medians=$nj$'\n'"MEDIANS main 1 KiB"
  check "budgetlisted-cpu: the first model name, trimmed at both ends" '[ "$(runner_cpu "$d/cpuinfo")" = "$m" ]'
  check "budgetlisted-listed: a model the list holds, indented and with trailing blanks, is listed" '[ "$(is "$m")" = yes ]'
  check "budgetlisted-exact: part of a listed model is not listed" '[ "$(is "Test CPU")" = no ]'
  check "budgetlisted-comment: a comment, indented or not, is no model" '[ "$(is "# a comment")" = no ] && [ "$(is "# Intel(R) Indented Comment")" = no ]'
  check "budgetlisted-empty: an empty model is never listed" '[ "$(is "")" = no ]'
  check "budgetlisted-step: exit 3, only this class's NOT JUDGED line, the plant in each of 5 boots is accepted" '[ "$(lp 3 "$nj" 5 5)" = "0 " ]'
  check "budgetlisted-step-rc: the same line with exit 1 fails" '[ "$(lp 1 "$nj" 5 5 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-step-other: another class's NOT JUDGED line fails" \
    '[ "$(lp 3 "${nj/Test CPU/Other CPU}" 5 5 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-step-two: a second verdict line beside it fails" \
    '[ "$(lp 3 "$two" 5 5 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-step-verdicts: a REFUSE or a MEDIANS line beside it fails" \
    '[ "$(lp 3 "$refuse" 5 5 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ] && [ "$(lp 3 "$medians" 5 5 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-step-few: 4 boots fail" '[ "$(lp 3 "$nj" 4 4 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-step-unplanted: the plant in 4 of 5 boots fails" '[ "$(lp 3 "$nj" 5 4 | cut -c1-23)" = "1 FAIL planted-256-MiB:" ]'
  check "budgetlisted-end: no failure on a listed class is NOT JUDGED, exit 3, never green" \
    '[ "$(be 0 "$m")" = "3 NOT JUDGED: budget-tests ran no plant judgement on runner class $m (1310c-F1)" ]'
  check "budgetlisted-end-failed: a failure on a listed class fails, exit 1" '[ "$(be 1 "$m")" = "1 1 FAILED" ]'
  check "budgetlisted-end-unlisted: no failure on an unlisted class is ALL PASS, exit 0" '[ "$(be 0 "")" = "0 ALL PASS" ] && [ "$(be 2 "")" = "1 2 FAILED" ]'
  # test-budget.sh without runner-class.sh would read every runner as unlisted (#116's review), so it fails first, by name, when
  # the file is missing or does not parse (#122's review, 11:15Z).
  mkdir -p "$d/tb/tests/1201"
  cp "$src/tests/1201/test-budget.sh" "$d/tb/tests/1201/"
  tb() { local o r=0; o=$(TVIBURI_SCRATCH=$d/tb/scratch bash "$d/tb/tests/1201/test-budget.sh" --no-boots 2>/dev/null) || r=$?; printf '%s %s' "$r" "$o"; }
  check "budgetlisted-load-missing: test-budget.sh with no runner-class.sh fails first, by name" '[ "$(tb)" = "1 FAIL runner-class.sh did not load" ]'
  printf 'runner_cpu() {\n' >"$d/tb/tests/1201/runner-class.sh"
  check "budgetlisted-load-syntax: test-budget.sh with a runner-class.sh that does not parse fails first, by name" \
    '[ "$(tb)" = "1 FAIL runner-class.sh did not load" ]'
}

t_budgetrow() { # #122's review (11:15Z): tests/1301/ci-memory.sh's row of a boot that left no console (it exited before Renode,
  # e.g. "release build failed") is whole, with boot_end 0, so it reaches the judge and is refused by name, failed-boot; the
  # step does not abort. Five boots a side with a console and a cost (tests/1301/ci-memory.sh --row), the sixth branch boot with
  # neither, judged by this tree's tools/tviburi-budget.
  local d=$work/budgetrow h=sha256:$(printf '%064d' 0) s r none
  mkdir -p "$d/none"
  echo "replay-1301: release build failed" >"$d/none/replay.txt"
  for s in main branch; do for r in 1 2 3 4 5; do
    mkdir -p "$d/$s-$r"
    { for m in "P 1.5 70000$r" "R 1.6 65000$r" "E 2.0 60000$r" "Z 3.0 59000$r"; do set -- $m; printf 'TVIBURI-MARK %s t=%s hwm=%s\r\n' $1 $2 $3; done
      printf 'AETHELGARD-BOOT-BEGIN\r\nusart3: {"tviburi":"witness","model_version":"%s"}\r\nAETHELGARD-BOOT-END\r\n' "$h"; } >"$d/$s-$r/2-accept.console.txt"
    echo "peak_tree_vmrss_kib=70000$r vmhwm_kib=70000$r wall_s=20.0 start_epoch=1" >"$d/$s-$r/2-accept.cost.txt"
    bash "$src/tests/1301/ci-memory.sh" --row $s $r "$d/$s-$r" "$h" >"$d/$s-$r.tsv"
  done; done
  rc=0; bash "$src/tests/1301/ci-memory.sh" --row branch 6 "$d/none" "$h" >"$d/none.tsv" 2>/dev/null || rc=$?
  none=$(tail -n +2 "$d/none.tsv")
  { head -1 "$d/main-1.tsv"; for f in "$d"/main-?.tsv "$d"/branch-?.tsv "$d/none.tsv"; do tail -n +2 "$f"; done; } >"$d/runs.tsv"
  col() { awk -F'\t' -v c="$1" 'NR == 1 { for (i = 1; i <= NF; i++) if ($i == c) k = i; next } { print $k }' "$d/main-1.tsv"; }
  check "budgetrow-marks: each mark's VmHWM is its window's column (P's hwm_0p, R's hwm_pr, E's hwm_re, Z's hwm_ez)" \
    '[ "$(col hwm_0p) $(col hwm_pr) $(col hwm_re) $(col hwm_ez)" = "700001 650001 600001 590001" ]'
  check "budgetrow-whole: a boot with no console or cost gives exit 0 and a whole row, boot_end 0" \
    '[ $rc = 0 ] && [ "$(awk -F"\t" "{print NF}" "$d/none.tsv" | sort -u | wc -l)" = 1 ] && [ "$(cut -f1,2,6 <<<"$none")" = "$(printf "branch\t6\t0")" ]'
  pod budgetrow-judge "$src" -v "$d:/d:ro,Z" -- sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home;
    cargo run --quiet --offline --locked --manifest-path /repo/tools/tviburi-budget/Cargo.toml --target-dir /out/target -- /d/runs.tsv unlisted'
  check "budgetrow-judged: the judge refuses that boot by name, failed-boot, and nothing else (exit 1)" \
    '[ $rc = 1 ] && [ "$(grep "^REFUSE" "$work/budgetrow-judge.stdout")" = "REFUSE failed-boot: branch boot 6 does not count (no peak sampled; no whole-boot VmHWM; no VmHWM after R; boot end 0; no witness of its release)" ]'
}

t_afcheck() { # TVI-WO-1301 (1): its unit tests (each a planted change it must catch), then the committed data
  pod afcheck "$src" -- sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home;
    cargo test --offline --locked --manifest-path /repo/tools/tviburi-afcheck/Cargo.toml --target-dir /out/target &&
    cargo run --quiet --offline --locked --manifest-path /repo/tools/tviburi-afcheck/Cargo.toml --target-dir /out/target -- \
      /repo/model/ds12117-rev10-table9.tsv /repo/tests/1301/fixtures/st-open-pin-data/GPIO-STM32H747_gpio_v1_0_Modes.xml \
      /repo/tests/1301/st-aliases.tsv /repo/tests/1301/st-ruled.tsv'
  check "afcheck: the AF table agrees with ST's open pin data but for the ruled disagreements" '[ $rc -eq 0 ]'
}

t_modf() {
  run modf modf
  check "exit: SPI1 MODF path exits REFUSED (3)" '[ $rc -eq 3 ]'
  check "record: the refusal names rule, peripheral, register, bit, condition, model version, citation" "records '$work/modf.stdout' '$fields'"
  check "ssi0: the refusal is the SSI=0 mode fault, after the witness (seq 1)" \
    "records '$work/modf.stdout' 'recs[0][\"rule\"] == \"TVI-SPI-MODF\" and recs[0][\"bit\"] == \"CR1.SSI (bit 12) = 0\" and recs[0][\"seq\"] == 1'"
  check "trace: the trace still records the refused access" \
    "grep -q 'spi1: \[cpu: 0x[0-9A-F]*\] WriteUInt32 to 0x0 (Control1), value 0x1\$' '$work/modf/renode-log.txt'"
  check "scar: the MODF scar is a predicted-fault, citing RM0433 Rev 9 p2184 (gate clause 4; RUL-18)" \
    "records '$work/modf.stdout' 'recs[0][\"kind\"] == \"predicted-fault\" and \"RM0433 Rev 9 §50.5.2 p2184\" in recs[0][\"citation\"]'"
}

t_modeled() {
  run modeled modeled
  check "exit: modeled path (SSI=1 before CFG2) exits PASS (0)" '[ $rc -eq 0 ]'
  check "norecord: modeled path: no refusal record" "! grep -q '^REFUSAL' '$work/modeled.stdout'"
}

t_stable() {
  [ -d "$work/modf" ] || run modf modf
  run modf-2 modf
  check "same invocation, same refusal record" \
    "cmp -s <(grep '^REFUSAL' '$work/modf.stdout') <(grep '^REFUSAL' '$work/modf-2.stdout')"
}

t_ardupilot() {
  run ardupilot ardupilot
  check "pass: ArduPilot's SPI start, exchange and stop, as measured, PASS (0) in enforcing mode" '[ $rc -eq 0 ]'
  check "masrx: ...and its enable carries MASRX by read-modify-write, as on silicon (CR1 0x101)" \
    "grep -q 'spi1: \[cpu: 0x[0-9A-F]*\] WriteUInt32 to 0x0 (Control1), value 0x101\$' '$work/ardupilot/renode-log.txt'"
}

t_generated() {
  run generated generated
  check "the generated firmware's SPI1 sequence PASSes (0) in enforcing mode" '[ $rc -eq 0 ]'
}

t_field() {
  run field field
  check "a planted field outside the allow-list (CFG2.CPOL=1) is REFUSED (3), TVI-SPI-FIELD, unmodeled" \
    "[ \$rc -eq 3 ] && records '$work/field.stdout' 'recs[0][\"rule\"] == \"TVI-SPI-FIELD\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"SPI_CFG2.CPOL (bit 25) = 1\"' \
     && spi1_records field '[r[\"seq\"] for r in recs] == list(range(len(recs))) and [(r[\"tviburi\"], r.get(\"rule\")) for r in recs if r[\"tviburi\"] != \"acknowledged\"][:2] == [(\"witness\", None), (\"refusal\", \"TVI-SPI-FIELD\")]'"
  # TVI-WO-1309 S5: acknowledged records share the seq stream (ruled 2026-12-06T04:17Z), so the refusal is the first record
  # after the witness other than an acknowledged one (here SPI_CFG1.MBR, seq 1), in a stream without gaps.
  # The halt lands at the end of the translation block (RUL-08), so the firmware's later SPI writes
  # also refuse; the first refusal is the verdict.
}

t_cfg2first() {
  run cfg2first cfg2first
  check "CFG2 written before SSI exits REFUSED (3) on the master-state history (D1)" \
    "[ \$rc -eq 3 ] && records '$work/cfg2first.stdout' 'len(recs) == 1 and recs[0][\"bit\"].startswith(\"a master state other than the passing one\")'"
}

t_iolock() {
  run iolock iolock
  check "IOLOCK then CFG2 exits REFUSED (3) by TVI-SPI-IOLOCK" \
    "[ \$rc -eq 3 ] && records '$work/iolock.stdout' 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-IOLOCK\"'"
}

t_rmw() {
  run rmw rmw
  check "read-modify-write of CFG2 after SSIOP=1: the guard's copy follows silicon, REFUSED (3) on SSIOP" \
    "[ \$rc -eq 3 ] && records '$work/rmw.stdout' 'len(recs) == 1 and recs[0][\"bit\"] == \"CFG2.SSIOP (bit 28) = 1\"'"
}

t_forge() {
  run forge forge
  check "reach: imitation records on USART3 reach the log (the test is not vacuous)" 'forged_in forge'
  check "ignored: a forged refusal on USART3 is ignored: the modeled path still PASSes (0)" '[ $rc -eq 0 ]'
}

t_stock-forge() {
  [ -d "$work/stock.tree" ] || fixture stock model/tviburi-nucleo-h753zi.repl "$guarded_spi1" "$stock_spi1"
  run stock-forge forge "$work/stock.tree"
  check "reach: stock model + forged witness and end on USART3: the forgery reaches the log" 'forged_in stock-forge'
  check "nopass: stock model + forged witness and end on USART3 does not PASS (1, no witness)" \
    "[ \$rc -eq 1 ] && grep -q '^PROBLEM spi1: no load witness' '$work/stock-forge.stdout'"
}

t_stock-modf() {
  [ -d "$work/stock.tree" ] || fixture stock model/tviburi-nucleo-h753zi.repl "$guarded_spi1" "$stock_spi1"
  run stock-modf modf "$work/stock.tree"
  check "nopass: unguarded stock model at SPI1 does not PASS the MODF firmware (1)" '[ $rc -eq 1 ]'
  # Gate clause 4's stock half, by what it claims (TVI-WO-1203 (3)): stock Renode runs the MODF firmware past the faulting
  # write to its end (the after-the-last-write marker, Renode exit 0), and the run fails only because no guard witnessed it.
  check "writes: stock Renode passes the MODF path: its two writes are the MODF firmware's (CFG2 = MASTER|SSM, then CR1 = SPE with SSI = 0, p2184's trigger), the firmware reaches its end marker 0xAF7E0002 with Renode exit 0, and the run's only problems are spi1's missing witness and end (gate clause 4)" \
    "grep -qx 'VERDICT FAIL (check exit 1, renode exit 0, after-marker=0xAF7E0002)' '$work/stock-modf.stdout' \
     && [ \"\$(grep '^PROBLEM' '$work/stock-modf.stdout' | cut -d: -f1-2 | paste -sd'|')\" = 'PROBLEM spi1: no load witness|PROBLEM spi1: no end record' ] \
     && [ \"\$(grep -a 'spi1: \[cpu: [^]]*\] Write' '$work/stock-modf/renode-log.txt' | sed 's/.*Write[A-Za-z0-9]* to \(0x[0-9A-F]*\) .*value \(0x[0-9A-F]*\)\$/\1=\2/' | paste -sd' ')\" = '0xC=0x4400000 0x0=0x1' ]"
}

t_modf-page() {
  # Gate clause 4's page match, by a test (TVI-WO-1203 (3)): the MODF refusal's claims, each against the held RM0433 Rev 9 text's
  # own lines on p2184 (tests/1203/rm0433-rev9-p2184.txt, regenerated and compared with the held text by
  # tests/1203/rm0433-p2184.sh): its section, its trigger, and the three effects its condition names.
  run modf-page modf
  check "the MODF refusal's citation, trigger and three effects each match RM0433 Rev 9 p2184's own text, its section heading and the page's footer (gate clause 4)" \
    "[ \$rc -eq 3 ] && python3 -I - '$work/modf-page.stdout' '$src/tests/1203/rm0433-rev9-p2184.txt' <<'EOF'
import json, re, sys
r = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith('REFUSAL ')][0]
lines = [l for l in open(sys.argv[2], encoding='utf-8').read().splitlines() if not l.startswith('#')]
page = ' '.join(' '.join(lines).split())
pairs = [(r['citation'], 'RM0433 Rev 9 §50.5.2 p2184', page, '50.5.2 SPI error flags'),
         (r['bit'], 'CR1.SSI (bit 12) = 0', page, 'SSI bit in slave select software mode) pulled low'),
         (r['condition'], 'SSM=1, SSI=0', page, 'Mode fault occurs when the master device'),
         (r['condition'], 'sets SR.MODF', page, 'The MODF bit is set'),
         (r['condition'], 'forces CR1.SPE to 0', page, 'The SPE bit is forced to zero'),
         (r['condition'], 'clears CFG2.MASTER', page, 'The MASTER bit is cleared')]
bad = [(c, p) for rec, c, pg, p in pairs if c not in rec or p not in pg]
foot = re.fullmatch(r'\s*2184/3329\s+RM0433 Rev 9\s*', lines[-1])
print('modf-page:', r['rule'], r['kind'], 'unmatched', bad, 'footer', bool(foot))
sys.exit(0 if r['rule'] == 'TVI-SPI-MODF' and r['kind'] == 'predicted-fault' and not bad and foot else 1)
EOF"
}

# Gate clause 3's cells in Aethelgard's console framing (TVI-WO-1203 (2)): the firmware on a tree's board under Aethelgard's
# committed renode.config (the fixture's, RUL-11 (a): the virtual stamp, one space), the console captured, and the records-only
# check run on that console, never on the log file.
aet_cfg=$(ls -d "$src"/tests/1301/fixtures/aet-1c32c8ea-ardupilot/varlib/*/tool)
aet_console() { # aet_console <name> <tree> <variant> [kill]: kill: SIGKILL Renode once spi1's witness is on the console
  pod "$1" "$2" -v "$aet_cfg/renode.config:/cfg/renode.config:ro,Z" -e VARIANT="$3" -e KILL="${4:-}" -- bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 9
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 8
    vs="modeled modf cfg2first iolock forge spray rmw ardupilot generated field"
    rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 --cfg "path=\"$VARIANT\"" \
      --check-cfg "cfg(path, values(\"${vs// /\",\"}\"))" -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf /repo/firmware/spi1.rs || exit 7
    mkdir -p /tmp/aet && cp /cfg/renode.config /tmp/aet/renode.config
    sed -i "s|^history-path = .*|history-path = /tmp/aet/history|" /tmp/aet/renode.config
    printf "include @/repo/scripts/prelude.resc\nsysbus LoadELF @/out/fw.elf\ncpu VectorTableOffset 0x08000000\nemulation RunFor \"0.001\"\necho \"TVIBURI-END\"\nquit\n" >/out/run.resc
    if [ -n "$KILL" ]; then
      # R3 (ruled 10:15Z): the killed run never reaches quit first. The firmware spins after its last write (firmware/spi1.rs
      # ends in a loop), and 100 s of virtual time takes far longer than the 0.1 s the poll needs to see the witness.
      printf "include @/repo/scripts/prelude.resc\nsysbus LoadELF @/out/fw.elf\ncpu VectorTableOffset 0x08000000\nemulation RunFor \"100\"\n" >/out/run.resc
      renode --config /tmp/aet/renode.config --disable-gui --console --plain /out/run.resc <"$(/repo/scripts/renode-held --fifo /tmp)" >/out/renode.out 2>&1 & pid=$!
      for i in $(seq 1200); do grep -aq "^.\?\[[0-9:.]*\] \[INFO\] spi1: {\"tviburi\":\"witness\".*}.\?$" /out/renode.out && { echo witness-seen-before-kill; break; }; sleep 0.1; done
      kill -9 $pid; wait $pid; echo "renode-exit=$?"
    else
      /repo/scripts/renode-held 120 renode --config /tmp/aet/renode.config --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
      echo "renode-exit=$?"
    fi
    /out/target/debug/tviburi-check "$v" /out/renode.out $(/repo/scripts/guards)'
}
aet_framed() { # aet_framed <name> <source>: a witness of <source> on the console in Aethelgard's framing (the check read that framing)
  grep -aq "^.\?\[[0-9][0-9]:[0-9][0-9]:[0-9][0-9]\.[0-9]\{9\}\] \[INFO\] $2: {\"tviburi\":\"witness\"" "$work/$1/renode.out"
}

t_removed-console() {
  # A removed guard (spi1 stock, as in stock-forge), at the runner and at the records-only check reading Aethelgard's console.
  [ -d "$work/stock.tree" ] || fixture stock model/tviburi-nucleo-h753zi.repl "$guarded_spi1" "$stock_spi1"
  run removed-runner modeled "$work/stock.tree"
  check "runner: removed guard, at Tviburi's runner: the modeled path does not PASS (1), no load witness for spi1" \
    "[ \$rc -eq 1 ] && grep -q '^PROBLEM spi1: no load witness' '$work/removed-runner.stdout'"
  aet_console removed-console "$work/stock.tree" modeled
  check "console: removed guard, at the records-only check on Aethelgard's console (virtual stamp, one space): CHECK FAIL, and its only problems are spi1's missing witness and end, so every other guard's witness and end were read from that framing; Renode exit 0 (gate clause 3)" \
    "grep -qx 'renode-exit=0' '$work/removed-console.stdout' && grep -qx 'CHECK FAIL' '$work/removed-console.stdout' \
     && [ \"\$(grep '^PROBLEM' '$work/removed-console.stdout' | cut -d: -f1-2 | paste -sd'|')\" = 'PROBLEM spi1: no load witness|PROBLEM spi1: no end record' ] \
     && aet_framed removed-console rcc && ! grep -aq 'spi1: {\"tviburi\"' '$work/removed-console/renode.out'"
}

t_crash-console() {
  # A crash: Renode killed (SIGKILL, exit 137) once spi1's witness is on Aethelgard's console, and the check on that console.
  aet_console crash-console "$src" modeled kill
  check "crash, at the records-only check on Aethelgard's console: Renode killed (137) by the case once spi1's witness was on the console (seen before the kill, not after 120 s), which the check reads; CHECK FAIL, no end record (gate clause 3)" \
    "grep -qx 'witness-seen-before-kill' '$work/crash-console.stdout' && grep -qx 'renode-exit=137' '$work/crash-console.stdout' && aet_framed crash-console spi1 && grep -qx 'CHECK FAIL' '$work/crash-console.stdout' \
     && grep -q '^PROBLEM spi1: no end record' '$work/crash-console.stdout' && ! grep -q '^PROBLEM spi1: no load witness' '$work/crash-console.stdout'"
}

t_crash-runner() {
  # A crash at Tviburi's own runner, unchanged: the board's prelude hooks spi1's first write to kill Renode (SIGKILL) there,
  # after every witness and before any end record. The hook flushes the logger first: the log file is written in blocks, and a
  # kill with the witnesses still buffered would fail the run on "no load witness", a removed guard's reason, not a crash's.
  # The runner must not PASS, and must report Renode's 137, not a timeout's 124.
  fixture crash-runner scripts/prelude.resc "$prelude_line" "$prelude_line
sysbus SetHookBeforePeripheralWrite spi1 \"(__import__('Antmicro.Renode.Logging').Renode.Logging.Logger.Flush(), __import__('os').kill(__import__('os').getpid(), 9))\""
  run crash-runner modeled "$work/crash-runner.tree"
  check "crash, at Tviburi's runner: Renode killed at spi1's first write (exit 137, not a timeout), after its witness: the run does not PASS (1); the check on its log finds no end record (gate clause 3)" \
    "[ \$rc -eq 1 ] && grep -qx 'VERDICT FAIL (check exit 1, renode exit 137, after-marker=none)' '$work/crash-runner.stdout' \
     && grep -q '^PROBLEM spi1: no end record' '$work/crash-runner.stdout' && ! grep -q '^PROBLEM spi1: no load witness' '$work/crash-runner.stdout'"
}

t_nomark() {
  fixture nomark firmware/spi1.rs '        write_volatile(MARK_AFTER, 0xAF7E_0002);' ''
  run nomark modeled "$work/nomark.tree"
  check "modeled firmware without its end marker does not PASS (1)" '[ $rc -eq 1 ]'
}

need_check() { # build the reference check once, into $work/check-build, for the direct-Renode tests
  [ -d "$work/check-build" ] && return
  pod check-build "$src" -- sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home;
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out'
}

t_conditions() {
  need_check
  renode_in conditions "$src" /repo/tests/conditions.resc
  check "refuse: every rule branch refuses as declared, with its kind, in order, and the pass cases do not" "records '$work/conditions.stdout' '
[(r[\"rule\"], r[\"kind\"], r[\"bit\"], r[\"access\"][\"offset\"], r[\"access\"][\"width\"]) for r in recs] == [
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.MASTER (bit 22) = 0\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.SP[2:0] (bits 21:19) != 000\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.SSM (bit 26) = 0, CFG2.SSOE (bit 29) = 0\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.SSIOP (bit 28) = 1\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"predicted-fault\", \"CR1.SSI (bit 12) = 0\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2 read after a master state other than the passing one, since reset: CR1=0x00000000, CFG2=0x04400000\", \"0xC\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"a master state other than the passing one, since reset: CR1=0x00000000, CFG2=0x04400000\", \"0x0\", 32),
 (\"TVI-SPI-CFG2-SPE\", \"predicted-fault\", \"CR1.SPE (bit 0) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"predicted-fault\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16), read\", \"0x0\", 32),
 (\"TVI-SPI-I2SMOD\", \"unmodeled\", \"I2SCFGR.I2SMOD (bit 0) = 1\", \"0x50\", 32),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned write\", \"0x2\", 16),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned write\", \"0xE\", 8),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned write\", \"0x51\", 8),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned write\", \"0xD\", 32),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned read\", \"0x0\", 16),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned read\", \"0xD\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.MASTER (bit 22) = 0\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.MASTER (bit 22) = 0\", \"0x0\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-IOLOCK\", \"unmodeled\", \"CR1.IOLOCK (bit 16) = 1\", \"0xC\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2 read after IFCR.MODFC written after such a state, and CFG2 not written since\", \"0xC\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.MASTER unknown: IFCR.MODFC written after a master state other than the passing one, and CFG2 not written since\", \"0x0\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"a master state other than the passing one, since reset: CR1=0x00000000, CFG2=0x04400000\", \"0x0\", 32),
 (\"TVI-SPI-CFG1-SPE\", \"unmodeled\", \"CR1.SPE (bit 0) = 1\", \"0x8\", 32),
 (\"TVI-SPI-CFG1-SPE\", \"predicted-fault\", \"CR1.SPE (bit 0) = 1\", \"0x8\", 32),
 (\"TVI-SPI-FIELD\", \"unmodeled\", \"SPI_CFG1.DSIZE (4:0) = 00000 at the enable\", \"0x0\", 32),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"32-bit write, frame 8 bits\", \"0x20\", 32),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"16-bit read, frame 8 bits\", \"0x30\", 16),
 (\"TVI-SPI-WIDTH\", \"unmodeled\", \"sub-word or unaligned write\", \"0x4\", 16),
 (\"TVI-SPI-ORDER\", \"unmodeled\", \"CR1.SPE (bit 0) = 0, TXDR written\", \"0x20\", 8),
 (\"TVI-SPI-ORDER\", \"unmodeled\", \"CR1.CSTART (bit 9) = 1 with SPE = 0\", \"0x0\", 32),
 (\"TVI-SPI-ORDER\", \"unmodeled\", \"CR1.CSTART (bit 9) = 1 with SPE = 0\", \"0x0\", 32),
 (\"TVI-SPI-ORDER\", \"unmodeled\", \"CR1.SPE (bit 0) = 1, CR2 written\", \"0x4\", 32),
 (\"TVI-SPI-MODF\", \"unmodeled\", \"CFG2.MASTER unknown: IFCR.MODFC written after a master state other than the passing one, and CFG2 not written since\", \"0x0\", 32),
 (\"TVI-SPI-READ\", \"unmodeled\", \"no register at offset 0x1C\", \"0x1C\", 32),
 (\"TVI-SPI-READ\", \"unmodeled\", \"write-only register\", \"0x18\", 32),
 (\"TVI-SPI-READ\", \"unmodeled\", \"write-only register\", \"0x20\", 8),
 (\"TVI-SPI-READ\", \"unmodeled\", \"SR.RXP (bit 0) = 0, RXDR read\", \"0x30\", 8),
 (\"TVI-SPI-READ\", \"unmodeled\", \"SR.EOT (bit 3) set by the stock model at CSUSP\", \"0x14\", 32),
 (\"TVI-SPI-ORDER\", \"unmodeled\", \"CR1.CSUSP (bit 10) = 1 with SPE = 0\", \"0x0\", 32),
 (\"TVI-SPI-ENABLE\", \"predicted-fault\", \"RCC_APB2ENR.SPI1EN = 0\", \"0xC\", 32),
 (\"TVI-SPI-KERNEL\", \"predicted-fault\", \"RCC_D2CCIP1R.SPI123SEL = 000\", \"0x0\", 32),
 (\"TVI-SPI-KERNEL\", \"predicted-fault\", \"RCC_D2CCIP1R.SPI123SEL = 001\", \"0x0\", 32),
 (\"TVI-SPI-EOTC\", \"unmodeled\", \"SPI_IFCR.EOTC = 1 with CR1.CSTART = 1\", \"0x18\", 32),
 (\"TVI-SPI-EOTC\", \"unmodeled\", \"SR.CTSIZE after EOTC with TSIZE = 4\", \"0x14\", 32)]' \
      && grep -qx 'CHECK REFUSED' '$work/conditions.stdout'"
  check "bench: every predicted-fault the conditions produce, and every clock-off read they record (TVI-WO-1311 stage 2), has a bench row in the release's ledger, and every bench row is produced (RUL-18)" \
    "python3 -I - '$work/conditions.stdout' '$work/conditions/release/LEDGER.jsonl' <<'EOF'
import json, sys
faults = {(r['rule'], r['bit']) for r in (json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith('REFUSAL ')) if r['kind'] == 'predicted-fault'}
faults |= {(r['rule'], r['bit']) for r in (json.loads(l[13:]) for l in open(sys.argv[1]) if l.startswith('ACKNOWLEDGED ')) if r['peripheral'] == 'sysbus.spi1' and 'rule' in r}
bench = {(r['rule'], r['bit']) for r in (json.loads(l) for l in list(open(sys.argv[2]))[1:]) if r['row'] == 'bench' and r['peripheral'] == 'Tviburi.GuardedSTM32H7_SPI'}
print('predicted-fault', sorted(faults), 'bench', sorted(bench))
sys.exit(0 if faults and faults == bench else 1)
EOF
"
  local console; console=$("$src/scripts/monitor-output" "$work/conditions/renode.out")
  check "end: the conditions script reached its end" 'grep -qx TVIBURI-END <<<"$console"'
  check "silicon: reads return silicon's value: CR1.SSI from the copy, CFG2 from the copy" \
    "[ \"\$(grep -A1 -x READ-CR1 <<<\"\$console\" | tail -n1)\" = 0x00001000 ] && [ \"\$(grep -A1 -x READ-CFG2 <<<\"\$console\" | tail -n1)\" = 0x10000000 ]"
  local r; r() { grep -A1 -x "$1" <<<"$console" | tail -n1; }
  check "copies: reads from the copies: IOLOCK from the latch (L2), CFG1 and CRCPOLY at reset, MASRX, IER.OVRIE (C2, C4)" \
    '[ "$(r READ-CR1-L2)" = 0x00001001 ] && [ "$(r READ-CFG1)" = 0x00070007 ] && [ "$(r READ-CRCPOLY)" = 0x00000107 ] && [ "$(r READ-CR1-MASRX)" = 0x00000100 ] && [ "$(r READ-IER)" = 0x00000040 ] && [ "$(r READ-IER-RESET)" = 0x00000000 ]'
}

t_allowlist() { # TVI-WO-1300a (6): the RCC allow-list and its field sweep regenerate from the committed tables, byte for byte
  local out; rc=0; out=$(container -v "$src:/repo:ro,Z" "$IMAGE" python3 -I /repo/tests/1300/allowlist.py check 2>&1) || rc=$?   # in the pinned image (TVI-WO-1316)
  printf '%s\n' "$out" >"$work/allowlist.stdout"   # all of it, for tests/mutants.sh's container sign
  echo "$out" | tail -n 3
  check "the RCC allow-list (the guard's Fields) and tests/1300/fields.resc regenerate from tests/1300/data, byte for byte" '[ $rc -eq 0 ]'
}

t_fields() {
  # Gate clause 6 (RUL-17), with the cases generated from the release's ledger, not from a second list: each
  # field row's disallowed value refuses TVI-SPI-FIELD, unmodeled, naming the field; each allowed value passes
  # the allow-list; every offset with no register refuses. MASKED lists the cases where another rule, evaluated
  # before the allow-list, answers first; each must occur, so the list cannot go stale.
  need_check
  pod fields-cases "$src" -- sh -c '/repo/scripts/build-release >/dev/null &&
    /out/release.target/debug/tviburi-release cases /out/release/LEDGER.jsonl Tviburi.GuardedSTM32H7_SPI 0x40013000 0x400 0x580244F0 0x1000 >/out/cases.txt'
  local cases; mapfile -t cases <"$work/fields-cases/cases.txt"
  { echo "include @/repo/scripts/prelude.resc"; plant_lines - "${cases[@]}"; echo 'echo "TVIBURI-END"'; echo quit; } >"$work/fields.resc"
  renode_in fields "$src" /cases/fields.resc -v "$work/fields.resc:/cases/fields.resc:ro,Z"
  check "rows: every ledger row: the disallowed value refuses by name, unmodeled; allowed values pass; no-register offsets refuse (gate clause 6)" \
    "python3 -I - '$work/fields.resc' '$work/fields.stdout' <<'EOF' &&
import json, sys
cases = {}
for l in open(sys.argv[1]):
    if l.startswith('# CASE '):
        kind, name, off, val = l.split()[2:6]
        cases[(int(off, 16), int(val, 16))] = (kind, name)
recs = [json.loads(l[8:]) for l in open(sys.argv[2]) if l.startswith('REFUSAL ')]
MASKED = {('SPI_CR1.CSUSP', 'TVI-SPI-ORDER'), ('SPI_CR1.CSTART', 'TVI-SPI-ORDER'), ('SPI_CR1.SPE', 'TVI-SPI-MODF'),
          ('SPI_TXDR.baseline', 'TVI-SPI-WIDTH'), ('SPI_TXDR.TXDR', 'TVI-SPI-WIDTH'), ('SPI_RXDR.baseline', 'TVI-SPI-WIDTH'),
          ('SPI_RXDR.RXDR', 'TVI-SPI-WIDTH'), ('SPI_I2SCFGR.I2SMOD', 'TVI-SPI-I2SMOD')}
seen, masked, bad = {}, set(), []
for r in recs:
    k = (int(r['access']['offset'], 16), int(r['access']['value'], 16))
    if k not in cases or k in seen:
        bad.append(('not one record per case', r['bit'])); continue
    seen[k] = r
    kind, name = cases[k]
    if (name, r['rule']) in MASKED:
        masked.add((name, r['rule']))
    elif kind == 'pass' or r['rule'] != 'TVI-SPI-FIELD' or r['kind'] != 'unmodeled':
        bad.append((kind, name, r['rule'], r['bit']))
    elif not (r['bit'].startswith(name + ' (') if name != 'none' else r['bit'] == 'no register at offset 0x%X' % k[0]):
        bad.append(('wrong field', name, r['bit']))
missing = [v for k, v in cases.items() if v[0] == 'refuse' and k not in seen]
print('fields: %d cases, %d refuse, %d records, %d masked' % (len(cases), sum(v[0] == 'refuse' for v in cases.values()), len(recs), len(masked)))
ok = not bad and not missing and masked == MASKED and len(cases) > 300
print(bad[:5], missing[:5], MASKED - masked) if not ok else None
sys.exit(0 if ok else 1)
EOF
grep -qx 'CHECK REFUSED' '$work/fields.stdout'"
  local console; console=$("$src/scripts/monitor-output" "$work/fields/renode.out")
  check "end: the field sweep reached its end" 'grep -qx TVIBURI-END <<<"$console"'
}

t_load() {
  need_check
  fixture badmode model/tviburi-nucleo-h753zi.repl "$spi1_mode" "${spi1_mode/enforcing/Recorded}"
  renode_in load "$work/badmode.tree" /repo/tests/conditions.resc
  local accesses; accesses=$(grep -cE '^sysbus (Write|Read)[A-Za-z]* 0x4001' "$src/tests/conditions.resc")
  check "mode \"Recorded\" in the platform: a TVI-LOAD refusal at seq 0, no witness, every SPI1 access refused (3) (gate clause 7)" \
    "grep -qx 'CHECK REFUSED' '$work/load.stdout' && ! grep -q 'spi1: {\"tviburi\":\"witness' '$work/load/renode-log.txt' \
     && records '$work/load.stdout' 'recs[0][\"seq\"] == 0 and recs[0][\"bit\"] == \"none\" and len(recs) == $((accesses + 1)) and all(r[\"rule\"] == \"TVI-LOAD\" for r in recs)'"
}

t_crash() {
  need_check
  pod crash "$src" -v "$work/check-build:/check:ro,Z" -- sh -c '
    v=$(/repo/scripts/build-release) || exit 9
    printf "include @/repo/scripts/prelude.resc\nemulation RunFor \"100\"\nquit\n" >/out/long.resc
    renode --disable-gui --console --plain /out/long.resc <"$(/repo/scripts/renode-held --fifo /tmp)" >/out/renode.out 2>&1 & pid=$!
    # the whole witness line, its closing brace included: the log is flushed in blocks, and a kill inside the line leaves it
    # malformed (TVI-WO-1304: after the DMA and flash witnesses, spi1'"'"'s line straddled a block on every run)
    for i in $(seq 600); do grep -q "spi1: {\"tviburi\":\"witness\".*}\$" /out/renode-log.txt 2>/dev/null && break; sleep 0.1; done
    kill -9 $pid; wait $pid; echo renode-exit=$?
    /check/debug/tviburi-check $v /out/renode-log.txt $(/repo/scripts/guards)'
  check "a simulator killed after its witness does not PASS (1, no end record, the witness seen)" \
    "grep -qx 'renode-exit=137' '$work/crash.stdout' && grep -qx 'CHECK FAIL' '$work/crash.stdout' \
     && grep -q '^PROBLEM spi1: no end record' '$work/crash.stdout' && ! grep -q '^PROBLEM spi1: no load witness' '$work/crash.stdout'"
}

t_identity() {
  # RUL-10, gate clauses 2 and 3: the witness reports the release hash, whatever the environment says, and one
  # changed byte in any model file or in the ledger's data changes it.
  [ -d "$work/modeled" ] || run modeled modeled
  local v; v=$(version_of modeled)
  check "hash: the modeled run's witness and end report the release hash of the release it built" \
    "spi1_records modeled '[r[\"tviburi\"] for r in recs] == [\"witness\", \"acknowledged\", \"end\"] and (recs[1][\"field\"], recs[1][\"value\"], recs[1][\"reset\"], recs[1][\"reset_value\"]) == (\"SPI_CR1.SPE\", \"1\", \"twin\", \"0\") and all(r[\"model_version\"] == \"$v\" for r in recs)'"
  # TVI-WO-1309 S5 (ruled 2026-12-06T06:51Z): the modeled run's records pinned exactly, its one acknowledged record
  # SPI_CR1.SPE set against the twin's reset 0; mutant S5-13 drops it.
  pod id-otherdir "$src" -e TVIBURI_MODEL_DIR=/tmp -- /repo/scripts/tviburi-spike modeled
  need_check
  pod id-empty "$src" -v "$work/check-build:/check:ro,Z" -- sh -c 'v=$(/repo/scripts/build-release) || exit 9
    printf "include @/repo/scripts/prelude.resc\nquit\n" >/out/empty.resc; cd /out
    env -i /opt/renode/renode --disable-gui --console --plain /out/empty.resc <"$(/repo/scripts/renode-held --fifo /tmp)" >/out/renode.out 2>&1
    /check/debug/tviburi-check $v /out/renode-log.txt $(/repo/scripts/guards)'
  check "envdir: the witness's version is the same with TVIBURI_MODEL_DIR at another directory (and the run PASSes), and with an empty environment" \
    "grep -qx 'VERDICT PASS' '$work/id-otherdir.stdout' && [ \$(version_of id-otherdir) = $v ] && spi1_records id-otherdir 'recs[0][\"model_version\"] == \"$v\"' \
     && [ \$(version_of id-empty) = $v ] && spi1_records id-empty 'recs[0][\"tviburi\"] == \"witness\" and recs[0][\"model_version\"] == \"$v\"'"
  fixture id-records model/Refusal.cs '// Tviburi records runtime' '// Tviburi records runtime.'
  fixture id-guard model/GuardedSTM32H7_SPI.cs "// Renode's STM32H7_SPI" "// Renode's STM32H7_SPI."
  local f
  for f in id-records id-guard; do
    run "$f" modeled "$work/$f.tree"
    check "$f: one byte changed in a model file ($f): PASS (0) with a different release hash, which its witness reports" \
      "[ \$rc -eq 0 ] && [ \$(version_of $f) != $v ] && spi1_records $f 'recs[0][\"model_version\"] == \"'\$(version_of $f)'\"'"
  done
  fixture id-bench model/bench-checks.tsv 'read SR, CFG2, CR1' 'read SR, CFG2 and CR1'
  pod id-bench "$work/id-bench.tree" -- /repo/scripts/build-release
  fixture id-platform model/tviburi-nucleo-h753zi.repl '// Tviburi overlay' '// Tviburi'"'"'s overlay'
  pod id-platform "$work/id-platform.tree" -- /repo/scripts/build-release
  check "source: a source the release reads but does not ship (the platform's comment) is a source line: the release hash changes (as ruled 13:45Z)" \
    "[ \$(version_of id-platform) != $v ] && [ \"\$(grep '^overlay ' '$work/id-platform/release/MANIFEST')\" = \"\$(grep '^overlay ' '$work/modeled/release/MANIFEST')\" ]"
  check "bench: one byte changed in the bench data (no C#): a different release hash, and different ledger rows" \
    "[ \$(version_of id-bench) != $v ] && ! cmp -s <(tail -n +2 '$work/id-bench/release/LEDGER.jsonl') <(tail -n +2 '$work/modeled/release/LEDGER.jsonl')"
  # TVI-WO-1316 F17: work-order prose is no source of the release. One word of TVI-WO-1206.rm0433.md changed (the planted edit
  # spike/1316/measure/prose-hash.sh made on Furnace): the same release hash.
  fixture id-prose docs/work-orders/TVI-WO-1206.rm0433.md 'the pinned build' 'teh pinned build'
  pod id-prose "$work/id-prose.tree" -- /repo/scripts/build-release
  check "id-prose: one word changed in a work order's prose (TVI-WO-1206.rm0433.md, F17): the same release hash" "[ \$(version_of id-prose) = $v ]"
}

t_verify() {
  # The consumer's binding check (RUL-10 (f)) on TVI-WO-1150 (iii)'s cases, for the one-file overlay. V2 is a
  # release whose model differs by one byte.
  [ -d "$work/id-records.tree" ] || fixture id-records model/Refusal.cs '// Tviburi records runtime' '// Tviburi records runtime.'
  pod verify "$src" -v "$work/id-records.tree:/repo2:ro,Z" -- sh -c '
    a=$(/repo/scripts/build-release) && b=$(/repo/scripts/build-release /repo2 /out/v2) || exit 9
    r=/out/release.target/debug/tviburi-release; ha=${a#sha256:}; hb=${b#sha256:}
    cp -r /out/release /out/A; $r verify /out/A $a >/out/A.txt; echo A=$?
    cp -r /out/release /out/B; sed -i "0,/records runtime/s//records runtimE/" /out/B/Tviburi.cs; $r verify /out/B $a >/out/B.txt; echo B=$?
    cp -r /out/release /out/C; sed -i "s/sha256:$ha\";/sha256:$hb\";/" /out/C/Tviburi.cs; $r verify /out/C $a >/out/C.txt; echo C=$?
    cp -r /out/v2 /out/E; sed -i "s/sha256:$hb\";/sha256:$ha\";/" /out/E/Tviburi.cs; $r verify /out/E $a >/out/E.txt; echo E=$?
    $r verify /out/E $b >/out/E2.txt; echo E2=$?
    cp -r /out/release /out/D; rm /out/D/Tviburi.cs; $r verify /out/D $a >/out/D.txt; echo D=$?
    cp -r /out/release /out/F; rm /out/F/tviburi-release.tar; sed -i "s/\"state\":\"inherited-unaudited\"/\"state\":\"guard\"/" /out/F/LEDGER.jsonl
    $r verify /out/F $a >/out/F.txt; echo F=$?
    cp -r /out/release /out/G; sed -i "0,/tviburiGpioA/s//tviburiGpioa/" /out/G/stm32h7-gpio-restate.repl; $r verify /out/G $a >/out/G.txt; echo G=$?
    cp -r /out/release /out/H; echo x >/out/H/Evil.cs; $r verify /out/H $a >/out/H.txt; echo H=$?
    $r verify /out/A $a /opt/renode >/out/I.txt; echo I=$?
    mkdir -p /out/J/platforms/cpus; echo a >/out/J/Renode.dll; echo b >/out/J/Infrastructure.dll; echo c >/out/J/platforms/cpus/stm32h7.repl
    $r verify /out/A $a /out/J >/out/J.txt; echo J=$?
    cp -r /out/release /out/L; mv /out/L/Tviburi.cs /out/L.cs; ln -s /out/L.cs /out/L/Tviburi.cs; $r verify /out/L $a >/out/L.txt; echo L=$?
    cp -r /out/release /out/M; rm /out/M/MANIFEST; mkfifo /out/M/MANIFEST; timeout 60 $r verify /out/M $a >/out/M.txt; echo M=$?
    cp -r /out/release /out/N; rm /out/N/LEDGER.jsonl; mkfifo /out/N/LEDGER.jsonl; timeout 60 $r verify /out/N $a >/out/N.txt; echo N=$?
    mkdir -p /out/O; mkfifo /out/O/Renode.dll; timeout 60 $r verify /out/A $a /out/O >/out/O.txt; echo O=$?
    cp -r /out/release /out/K; sed -i "/^build renode /d" /out/K/MANIFEST; $r verify /out/K sha256:$(sha256sum </out/K/MANIFEST | cut -c1-64) /opt/renode >/out/K.txt; echo K=$?
    grep -c "sha256:$hb\";" /out/C/Tviburi.cs /out/E/Tviburi.cs; grep -c "records runtimE" /out/B/Tviburi.cs'
  check "verify passes A and fails B (an edited model byte), C (a swapped constant), E (a stale manifest, either pin), D (no overlay), F (a ledger row edited, no tarball), G (a shipped restatement's byte edited, TVI-WO-1300d Q4), F and H (no tarball; an extra Evil.cs: TVI-WO-1312 F25); with a Renode root, the image's passes (I) and a fake one fails (J), each assembly and stock file by name, and so does a MANIFEST naming no Renode.dll (K); L, Tviburi.cs a symlink to its own right bytes, fails, never read through; M, N and O, a FIFO named MANIFEST, LEDGER.jsonl or the root's Renode.dll, fail at once, never read (#113 review, 4)" \
    "grep -qx A=0 '$work/verify.stdout' && grep -qx B=1 '$work/verify.stdout' && grep -qx C=1 '$work/verify.stdout' \
     && grep -qx E=1 '$work/verify.stdout' && grep -qx E2=1 '$work/verify.stdout' && grep -qx D=1 '$work/verify.stdout' \
     && grep -qx '/out/C/Tviburi.cs:1' '$work/verify.stdout' && grep -qx '/out/E/Tviburi.cs:0' '$work/verify.stdout' && grep -qx 1 '$work/verify.stdout' \
     && grep -q 'FAIL Tviburi.cs is not' '$work/verify/B.txt' && grep -q 'FAIL Tviburi.cs is not' '$work/verify/C.txt' \
     && grep -q 'FAIL MANIFEST sha256' '$work/verify/E.txt' && grep -q 'FAIL Tviburi.cs is not' '$work/verify/E2.txt' && grep -q 'FAIL Tviburi.cs' '$work/verify/D.txt' \
     && grep -qx F=1 '$work/verify.stdout' && grep -q \"FAIL LEDGER.jsonl's rows are not the manifest's\" '$work/verify/F.txt' \
     && grep -qx G=1 '$work/verify.stdout' && grep -qx 'FAIL stm32h7-gpio-restate.repl does not match the manifest' '$work/verify/G.txt' \
     && grep -q 'FAIL tviburi-release.tar: .*a release directory holds its tarball' '$work/verify/F.txt' \
     && grep -qx H=1 '$work/verify.stdout' && grep -qx 'FAIL the directory holds what the release does not: Evil.cs' '$work/verify/H.txt' \
     && grep -qx I=0 '$work/verify.stdout' && grep -qx \"ok   Renode.dll under the Renode root is the MANIFEST's\" '$work/verify/I.txt' \
     && grep -qx \"ok   platforms/cpus/stm32h743.repl under the Renode root is the MANIFEST's\" '$work/verify/I.txt' \
     && grep -qx J=1 '$work/verify.stdout' && grep -q '^FAIL Renode.dll under the Renode root is sha256' '$work/verify/J.txt' \
     && grep -q '^FAIL Infrastructure.dll under the Renode root is sha256' '$work/verify/J.txt' \
     && grep -q '^FAIL platforms/cpus/stm32h7.repl under the Renode root is sha256' '$work/verify/J.txt' \
     && grep -q '^FAIL platforms/cpus/stm32h753.repl under the Renode root: ' '$work/verify/J.txt' \
     && grep -qx K=1 '$work/verify.stdout' && grep -qx 'FAIL the MANIFEST names no sha256 for Renode.dll, so the Renode root cannot be checked' '$work/verify/K.txt' \
     && grep -qx L=1 '$work/verify.stdout' && grep -qx 'FAIL not regular files: Tviburi.cs' '$work/verify/L.txt' && grep -qx 'FAIL Tviburi.cs: not a regular file' '$work/verify/L.txt' \
     && grep -qx M=1 '$work/verify.stdout' && grep -qx 'FAIL no MANIFEST: not a regular file' '$work/verify/M.txt' \
     && grep -qx N=1 '$work/verify.stdout' && grep -qx 'FAIL LEDGER.jsonl: missing or not UTF-8' '$work/verify/N.txt' && grep -qx 'FAIL not regular files: LEDGER.jsonl' '$work/verify/N.txt' \
     && grep -qx O=1 '$work/verify.stdout' && grep -qx 'FAIL Renode.dll under the Renode root: not a regular file' '$work/verify/O.txt'"
}

t_manifest() { # TVI-WO-1203 (1): the MANIFEST restates or retypes onto a guard only an instance a committed replay runs under it
  # The release program is the check (RUL-14; R1, ruled 2026-11-26T10:15Z): it refuses a restated instance no committed
  # model/stm32h7-*-restate.repl declares under its guard, a restatement the committed replay does not load, and a retyped
  # instance the consumer's committed platform does not declare or the replay does not re-type. Here: it passes on this tree,
  # and refuses each planted break by name.
  pod manifest "$src" -- sh -c '/repo/scripts/build-release >/dev/null'
  check "builds: the release builds, restating and retyping onto guards (each instance checked by the release program itself)" \
    "[ \$rc = 0 ] && grep -q '^restate ' '$work/manifest/release/MANIFEST' && grep -q '^retype ' '$work/manifest/release/MANIFEST'"
  # TVI-WO-2100 Q23 (B), Q25: every property row, in pins.tsv's order, and each build line with its assembly's sha256.
  check "props: the MANIFEST carries every property row of pins.tsv in its order, and each build line its string and sha256" \
    "[ \"\$(sed -n 's/^property /property\t/p' '$work/manifest/release/MANIFEST')\" = \"\$(grep '^property' '$src/tools/tviburi-release/pins.tsv' | sed 's/\t/ /2g')\" ] \
     && [ \$(grep -c '^property ' '$work/manifest/release/MANIFEST') -gt 30 ] && grep -qx 'tviburi-release-manifest 4' '$work/manifest/release/MANIFEST' \
     && [ \"\$(grep '^build ' '$work/manifest/release/MANIFEST')\" = \"\$(grep '^build' '$src/tools/tviburi-release/pins.tsv' | tr '\t' ' ')\" ] \
     && [ \$(grep -cE '^build [a-z]+ [^ ]+ [0-9a-f]{64}\$' '$work/manifest/release/MANIFEST') = 2 ]"
  # TVI-WO-1316 R2 (Q7, ruled 2026-12-25T14:30Z): format 4 names the pinned image by digest, read from tests/spike.sh's one
  # IMAGE= line, which is not a source, so the rest of tests/spike.sh can change without moving the release hash.
  check "image: the MANIFEST names the pinned image's digest on its own line, from tests/spike.sh's IMAGE= line, which is no source" \
    "grep -qx \"image \$(sed -n 's/^IMAGE=.*@//p' '$src/tests/spike.sh') tests/spike.sh IMAGE\" '$work/manifest/release/MANIFEST' \
     && ! grep -q '^source [0-9a-f]* tests/spike.sh\$' '$work/manifest/release/MANIFEST'"
  # TVI-WO-1300d Q4: the ten restatements shipped, each a `file` line in load order (the core, then the units) and a member.
  local order="rcc gpio dmamux timer dma flash usart i2c adc pwr"
  check "restates: the MANIFEST lists the ten restatements as files in load order, each its committed bytes, and the tarball holds them after the four" \
    "[ \"\$(sed -n 's/^file [0-9a-f]\\{64\\} \\(stm32h7-.*\\)\$/\\1/p' '$work/manifest/release/MANIFEST' | tr '\\n' ' ')\" = \"\$(for u in \$order; do printf 'stm32h7-%s-restate.repl ' \$u; done)\" ] \
     && [ -z \"\$(for u in \$order; do grep -qx \"file \$(sha256sum < '$src/model/stm32h7-'\$u'-restate.repl' | cut -c1-64) stm32h7-\$u-restate.repl\" '$work/manifest/release/MANIFEST' || echo \$u; done)\" ] \
     && [ \"\$(tar -tf '$work/manifest/release/tviburi-release.tar' | tr '\\n' ' ')\" = \"MANIFEST Tviburi.cs TviburiRelease.cs.template LEDGER.jsonl \$(for u in \$order; do printf 'stm32h7-%s-restate.repl ' \$u; done)\" ]"
  local row=$'Tviburi.GuardedSTM32_Timer\ttimer1 timer8\t-' spi=$'Tviburi.GuardedSTM32H7_SPI\t-\tspi1 spi2'
  planted() { # planted <name> <file> <old> <new> <expected message>: a tree with one edit, whose release must refuse by that message
    fixture "manifest-$1" "$2" "$3" "$4"
    pod "manifest-$1" "$work/manifest-$1.tree" -- sh -c '/repo/scripts/build-release'
    [ "$rc" != 0 ] && grep -qF -- "$5" "$work/manifest-$1.stdout"
  }
  check "timer5-class: planted: the class row names timer5, which no committed restatement runs guarded: the release refuses, naming it" \
    "planted timer5 tools/tviburi-release/pins.tsv \"\$row\" $'Tviburi.GuardedSTM32_Timer\ttimer1 timer5 timer8\t-' 'restates timer5, which no committed restatement'"
  # TVI-WO-1300d Q4: a restatement the replay loads but the release's core and units do not name would be left out of the tarball.
  fixture manifest-eleventh tests/1301/replay-1301.sh '  if [ -f /repo/model/stm32h7-pwr-restate.repl ]; then' \
    $'  if [ -f /repo/model/stm32h7-extra-restate.repl ]; then cat /repo/model/stm32h7-extra-restate.repl; fi\n  if [ -f /repo/model/stm32h7-pwr-restate.repl ]; then'
  echo '// planted' >"$work/manifest-eleventh.tree/model/stm32h7-extra-restate.repl"
  pod manifest-eleventh "$work/manifest-eleventh.tree" -- sh -c '/repo/scripts/build-release'
  check "eleventh: planted: an eleventh restatement (loaded by the replay) that the release's core and units do not name: the release refuses, naming the set" \
    "[ \$rc != 0 ] && grep -qF 'not exactly the release' '$work/manifest-eleventh.stdout'"
  # timer5 again, with every form of a restatement that Renode would not load as the guard: commented out (block and one line), its
  # `as` in a trailing comment, an entry cancelled after, and a variable that is not one identifier (adversarial pass, 2a).
  fixture manifest-commented tools/tviburi-release/pins.tsv "$row" $'Tviburi.GuardedSTM32_Timer\ttimer1 timer5 timer8\t-'
  printf '%s\n' '' '// tviburiTimer5: Tviburi.GuardedSTM32_Timer @ {' '//         sysbus 0x40000C00;' '//     } as "timer5"' \
    '// tviburiTimer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as "timer5"' \
    'tviburiTimer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 // as "timer5"' \
    'tviburiTim5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as "timer5"' 'tviburiTim5: @none' \
    'tviburi Timer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as "timer5"' \
    >>"$work/manifest-commented.tree/model/stm32h7-timer-restate.repl"
  pod manifest-commented "$work/manifest-commented.tree" -- sh -c '/repo/scripts/build-release'
  check "timer5-comment: planted: a restatement of timer5 commented out (block, one line), with its name only in a comment, cancelled after, or under a variable that is not one identifier, does not qualify it: the release refuses, naming it" \
    "[ \$rc != 0 ] && grep -q 'restates timer5, which no committed restatement' '$work/manifest-commented.stdout'"
  fixture manifest-block tools/tviburi-release/pins.tsv "$row" $'Tviburi.GuardedSTM32_Timer\ttimer1 timer5 timer8\t-'
  printf '%s\n' '/*' 'tviburiTimer5: Tviburi.GuardedSTM32_Timer @ sysbus 0x40000C00 as "timer5"' '*/' \
    >>"$work/manifest-block.tree/model/stm32h7-timer-restate.repl"
  pod manifest-block "$work/manifest-block.tree" -- sh -c '/repo/scripts/build-release'
  check "block-comment: planted: a restatement inside a block comment: the release refuses the file by name" \
    "[ \$rc != 0 ] && grep -q 'stm32h7-timer-restate.repl: a block comment' '$work/manifest-block.stdout'"
  check "timer05: planted: a name the pinned chain does not declare (timer05) in the stock column: the release refuses it (adversarial pass, 2d)" \
    "planted typo tools/tviburi-release/pins.tsv \"\$row\" $'Tviburi.GuardedSTM32_Timer\ttimer1 timer05 timer8\t-' 'names timer05, which the pinned stock chain does not declare'"
  check "timer1-twice: planted: a class row naming timer1 twice: the release refuses it" \
    "planted dup tools/tviburi-release/pins.tsv \"\$row\" $'Tviburi.GuardedSTM32_Timer\ttimer1 timer8 timer1\t-' 'class row names timer1 twice'"
  # R1: a consumer instance qualifies by the consumer's committed platform and the replay's re-typing rule, case-sensitively.
  check "spi3: planted: spi3 as the consumer's, which the committed fixture does not declare: the release refuses, naming it (R1)" \
    "planted spi3 tools/tviburi-release/pins.tsv \"\$spi\" $'Tviburi.GuardedSTM32H7_SPI\t-\tspi1 spi2 spi3' 'retypes spi3, which no committed replay runs'"
  check "spi1-case: planted: Spi1 as the consumer's, which differs from the fixture's spi1 only by case: the release refuses, naming it (R1)" \
    "planted Spi1 tools/tviburi-release/pins.tsv \"\$spi\" $'Tviburi.GuardedSTM32H7_SPI\t-\tspi1 spi2 Spi1' 'retypes Spi1, which no committed replay runs'"
  # TVI-WO-2100 Q23 (B): the property rows against the guards' constructors, read from model/*.cs.
  local prow=$'property\tTviburi.GuardedSTM32H7_PWR\trevision\trequired\t'
  check "r3: planted (R3): the PWR guard's revision row commented out: the release refuses, naming the class map's guard and its parameter" \
    "planted norow tools/tviburi-release/pins.tsv \"\$prow\" \"# \$prow\" 'Tviburi.GuardedSTM32H7_PWR, a guard of the class map: its constructor parameter revision has no property row'"
  check "r2: planted (R2): a row naming revisions, which the PWR guard does not take: the release refuses the row by name" \
    "planted noparam tools/tviburi-release/pins.tsv \"\$prow\" $'property\tTviburi.GuardedSTM32H7_PWR\trevisions\trequired\t' 'the property row Tviburi.GuardedSTM32H7_PWR revisions names no public constructor parameter'"
  check "frequency: planted: the timer's frequency, which has no C# default, declared optional: the release refuses the row by name" \
    "planted nodefault tools/tviburi-release/pins.tsv $'property\tTviburi.GuardedSTM32_Timer\tfrequency\trequired' $'property\tTviburi.GuardedSTM32_Timer\tfrequency\toptional' 'Tviburi.GuardedSTM32_Timer frequency is optional, but the parameter has no C# default'"
  # R1: a peripheral Tviburi class the class map does not name (a bus interface in its base list) with a parameter and no row;
  # and Records, a helper with no bus interface, needs none (the tree builds above).
  fixture manifest-extra tools/tviburi-release/pins.tsv "$row" "$row"
  printf '%s\n' 'namespace Antmicro.Renode.Peripherals.Tviburi' '{' '    public class TviburiExtra : IBytePeripheral' '    {' \
    '        public TviburiExtra(IMachine machine, string mode = Records.Enforcing) { }' '    }' '}' >"$work/manifest-extra.tree/model/TviburiExtra.cs"
  pod manifest-extra "$work/manifest-extra.tree" -- sh -c '/repo/scripts/build-release'
  check "r1: planted (R1): a peripheral Tviburi class outside the class map, its parameter with no row: the release refuses, naming the class and the parameter" \
    "[ \$rc != 0 ] && grep -qF 'Tviburi.TviburiExtra, a peripheral Tviburi class: its public constructor parameter mode has no property row' '$work/manifest-extra.stdout'"
  # A restatement the committed replay does not load: the DMA guard's `cat`, commented out.
  check "replay-dma: planted: the replay's cat of model/stm32h7-dma-restate.repl commented out: the release refuses the restatement by name" \
    "planted unloaded tests/1301/replay-1301.sh '    { echo; cat /repo/model/stm32h7-dma-restate.repl; echo' '#    { echo; cat /repo/model/stm32h7-dma-restate.repl; echo' 'model/stm32h7-dma-restate.repl: no committed replay loads it'"
  # Every restatement is its generator's output from the pinned stm32h7.repl, byte for byte: so its addresses, registrations
  # and names are the stock entry's, not a hand edit's (adversarial pass, 2b).
  pod manifest-regen "$src" -- sh -c 'f=/opt/renode/platforms/cpus/stm32h7.repl; for g in /repo/model/stm32h7-*-restate.awk; do
      n=${g##*/}; awk -v sha=$(sha256sum $f | cut -c1-64) -f "$g" $f > "/out/${n%.awk}.repl" || exit 1; done'
  check "regen: every model/stm32h7-*-restate.repl regenerates from its model/stm32h7-*-restate.awk and the pinned stm32h7.repl, byte for byte, and none lacks a generator" \
    '[ $rc = 0 ] && ( for f in "$src"/model/stm32h7-*-restate.repl; do cmp -s "$f" "$work/manifest-regen/${f##*/}" || exit 1; done )'
}

t_lognames() {
  # TVI-WO-1203 (5): the access log names every register of the RCC and DMA guards, as it does a stock model's, never
  # `unknown`. Every offset of each guard's Fields table (DMA's stream rows at all eight streams) is read by the monitor
  # with LogPeripheralAccess on and DMA1 clocked (locked, a read is the bus's warning, not an access line).
  need_check
  python3 -I - "$src" >"$work/lognames.reads" <<'EOF'
import re, sys
for path, base, inst in (('model/GuardedSTM32H7_RCC.cs', 0x58024400, 'rcc'), ('model/GuardedSTM32DMA.cs', 0x40020000, 'dma1')):
    text = open(sys.argv[1] + '/' + path).read()
    table = text[text.index('private static readonly Row[] Fields ='):]
    offs = sorted({int(m.group(1), 16) for m in re.finditer(r'R\("\w+", (0x[0-9A-F]+),', table)})
    if inst == 'dma1':
        offs = sorted({o + 0x18 * k for o in offs for k in range(8 if 0x10 <= o < 0x28 else 1)})
    names = {int(v, 16): n for n, v in re.findall(r'^\s+(\w+) = (0x[0-9A-F]+),$', text[text.index('private enum Registers'):text.index('private enum Registers') + 6000].split('}')[0], re.M)}
    offs = sorted(set(offs) | set(names))   # and every offset the enum names (the RCC's C1_ aliases, adversarial pass 1f)
    for o in offs:
        print('%s 0x%X %s 0x%08X' % (inst, o, names.get(o, '-'), base + o))
EOF
  { echo "include @/repo/scripts/prelude.resc"; echo "sysbus WriteDoubleWord 0x580244D8 0x1"
    echo "sysbus LogPeripheralAccess sysbus.rcc true"; echo "sysbus LogPeripheralAccess sysbus.dma1 true"
    awk '{print "sysbus ReadDoubleWord " $4}' "$work/lognames.reads"; echo 'echo "TVIBURI-END"'; echo quit; } >"$work/lognames.resc"
  renode_in lognames "$src" /cases/lognames.resc -v "$work/lognames.resc:/cases/lognames.resc:ro,Z"
  check "every RCC and DMA guard register is named in the access log, the name its enum gives it, never unknown: each Fields offset read once by the monitor (TVI-WO-1203 (5))" \
    "python3 -I - '$work/lognames.reads' '$work/lognames/renode-log.txt' <<'EOF'
import re, sys
want = [l.split() for l in open(sys.argv[1])]
got = {}
for l in open(sys.argv[2], errors='replace'):
    m = re.search(r'\] (rcc|dma1): (?:\[cpu: [^\]]*\] )?Read\w* from (0x[0-9A-F]+) \(([^)]*)\)', l)
    if m: got.setdefault((m.group(1), int(m.group(2), 16)), m.group(3))
bad = [(i, o, n, got.get((i, int(o, 16)))) for i, o, n, a in want if n == '-' or got.get((i, int(o, 16))) != n]
unknown = [k for k, v in got.items() if v == 'unknown']
print('lognames:', len(want), 'offsets,', len(got), 'logged,', 'mismatched', bad[:5], 'unknown', unknown[:5])
sys.exit(0 if len(want) > 120 and not bad and not unknown else 1)
EOF"
}

t_guards() { # TVI-WO-1204 (6): scripts/guards is the one list, held to the committed board; no file keeps a copy
  board_guards() { # the instances a tree's board runs under a guard, sorted: the board and each `using "./…"` file it includes
    for f in $(awk '/^using "\.\// { s = $0; sub(/^using "\.\//, "", s); sub(/".*$/, "", s); print s }' "$1/model/tviburi-nucleo-h753zi.repl") \
      tviburi-nucleo-h753zi.repl; do awk -f "$src/tests/1204/board-guards.awk" "$1/model/$f"; done | sort | paste -sd' ' -
  }
  listed() { "$1/scripts/guards" | tr ' ' '\n' | sort | paste -sd' ' -; }
  check "list: scripts/guards, the one list, names exactly the instances the committed board runs under a guard ($(listed "$src" | wc -w))" \
    '[ "$(listed "$src")" = "$(board_guards "$src")" ] && [ "$(listed "$src" | wc -w)" -ge 31 ]'
  # Planted: a guard declared on the board and not in the list (as a work order adding a guard would leave it): the hold fails.
  fixture guards-extra model/tviburi-nucleo-h753zi.repl 'using "./stm32h7-adc-restate.repl"' 'using "./stm32h7-adc-restate.repl"'
  printf '\nspi2: Tviburi.GuardedSTM32H7_SPI @ sysbus 0x40003800\n' >>"$work/guards-extra.tree/model/tviburi-nucleo-h753zi.repl"
  check "unlisted: planted: a guard on the board (spi2) that the list does not name is caught" \
    '[ "$(listed "$work/guards-extra.tree")" != "$(board_guards "$work/guards-extra.tree")" ]'
  # No other file keeps the list, in any order: no runner, harness or CI line names ten or more guards (the replay's own USART
  # restatement loop names eight, for another purpose: their properties).
  # The listing is captured before it is judged (TVI-WO-1323): `! listing | grep -q .` passed, under pipefail, once a broken tree's
  # listing passed one 4 KiB block (grep -q exits at its first line, the writer takes SIGPIPE, the `!` passes). t_pipes plants it.
  copies() { grep -rIlE "($(scripts_guards_alt))( [A-Za-z0-9]+)*( ($(scripts_guards_alt))){9}" "$1/scripts" "$1/tests" "$1/.github" 2>/dev/null | grep -vxF "$1/scripts/guards"; }
  nocopies() { local c; c=$(copies "$1"); [ -z "$c" ]; }
  check "copies: no file but scripts/guards keeps a copy of the list (no line elsewhere names ten or more guards)" 'nocopies "$src"'
}
scripts_guards_alt() { "$src/scripts/guards" | tr ' ' '|'; }

t_teardown() {
  # TVI-WO-1204 (2): the teardown race, fixed at its cause (measure §1: a clean quit tears down the old emulation's asynchronous
  # logger with its queue undrained), and made deterministic (architect 15:48Z): the runner's own run, then three quits with
  # tests/1204/TeardownHold.cs holding the logging thread until the logger stops it, each required to write every guard's witness
  # and end record (tests/1204/teardown.sh). Without the flush in Records.End() every held quit loses them all; no load is used.
  pod teardown "$src" -- bash /repo/tests/1204/teardown.sh
  check "the runner's quit and three held quits each write every guard's witness and end record, in the log file and on the console (TVI-WO-1204 (2))" \
    "[ \$rc -eq 0 ] && grep -q '^teardown: 0 of 4 clean quits lost' '$work/teardown.stdout' && [ \"\$(awk 'NR > 1' '$work/teardown/teardown.tsv' | wc -l)\" = 3 ]"
}

t_splitline() { # TVI-WO-1309 S6b+S8 (ruled 2026-12-07T00:06Z): Renode logs from another thread, so an entry can land inside a
  # monitor line; a check reads monitor lines through scripts/monitor-output, which removes it. On the host: no container.
  # The plant is S6a's gate's adc `query` console, cut to the split line (an RCC acknowledged record inside `Q adc3: …`).
  local f=$src/tests/1309/split-line.out q='^Q adc3: running; pll2_p_ck'
  # The monitor's lines: a query (Q ...), the console with \r removed, a `peripherals` listing's "name (Class)", checks.py's
  # REGISTERED, and the hse16 print (HSE guard=).
  raw() { local fs=("$@"); [ $# -gt 0 ] || fs=("$src"/tests/13*/*.sh); grep -nE "grep -[a-z]+ '(\^?Q[^']*|[^']*\(\w+\)|REGISTERED[^']*|HSE guard=[^']*|TVICHK[^']*)' '[^']*renode\.out'|tr -d '\\\\r' < '[^']*renode\.out'" "${fs[@]}"; }
  check "plant: splitline: in the plant, a raw read of renode.out misses the query line the log entry split" "! grep -q '$q' '$f'"
  check "through: splitline: read through scripts/monitor-output, the same line is whole" "c=\$('$src/scripts/monitor-output' '$f') && grep -q '$q' <<<\"\$c\""
  # The lint is not vacuous: it finds the raw reads the suites made before this stage (usart.sh's registrations at main 38d4753).
  local old=$work/splitline-raw.sh
  printf '%s\n' "\"passed registrations && grep -q 'usart1 (GuardedSTM32F7_USART)' '\$work/registrations/renode.out'\"" > "$old"
  check "lint: splitline: the lint finds a raw read of a peripherals listing (usart.sh's, before TVI-WO-1309 S6b+S8)" "raw '$old' >/dev/null"
  # Captured before it is judged, as t_guards' copies (TVI-WO-1323); t_pipes plants it.
  rawnone() { local r; r=$(raw "$@"); [ -z "$r" ]; }
  check "raw: splitline: no case reads a monitor line from renode.out raw (a query line, a peripherals listing, REGISTERED, HSE guard=, or the console with \\r removed): $(raw | cut -d: -f1,2 | sed "s|^$src/||" | tr '\n' ' ')" 'rawnone'
}

t_mutstale() { # TVI-WO-1309 S7 (1309-F21, ruled 2026-12-21): a mutant row whose old text is not in its file exactly once fails as
  # that row (STALE), before any run, and the run goes on with the next row; it never aborts. On the host: the planted live
  # row's only test is splitline, which reads the file the row changes (its plant) but not the words it changes, so it runs and
  # stays alive; a mutant applied as anything but that one edit (the file emptied, say) fails splitline and reads as killed.
  # TVI-WO-1316 S1: the scan is tools/tviburi-route's, and it holds a row's new text to the same four escapes as its old.
  # TVI-WO-1324 (1323's F2): its nested runs drop TVIBURI_KEEP, so a red shard's artifact holds only real rows; planted here.
  # The nested call is the tree's own (from $src, as t_pipes' lists), so a mutant of it reaches this test.
  local t=$work/mutstale.tree rc=0 arc=0 o=$work/mutstale.out own; local -x TVIBURI_KEEP=$work/mutstale.keep
  nested() { env -u TVIBURI_MUTANTS -u TVIBURI_KEEP TVIBURI_SCRATCH="$work" "$src/tests/mutants.sh" "$t"; }
  own=$(grep -E '^  nested\(\) \{' "$src/tests/spike.sh") || true; eval "$own"
  mkdir "$t"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$t" -xf -
  printf 'stale-row\ttests/1309/split-line.out\tthree\tfour\tsplitline\tsplitline:raw\ngone-row\tno/such.file\tone\ttwo\tsplitline\tsplitline:raw\nlive-row\ttests/1309/split-line.out\tQ adc12: running\tQ adc12: stopped\tsplitline\tsplitline:raw\n' >"$t/tests/mutants.tsv"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' bad-row tests/1309/split-line.out 'Q\qx' Y splitline splitline:raw \
    trail-row tests/1309/split-line.out 'Q\' Y splitline splitline:raw badnew-row tests/1309/split-line.out Q 'Y\' splitline splitline:raw \
    >>"$t/tests/mutants.tsv"
  # #123 review, 2: a doubled tab, which bash's read collapses into a row of six and the router reads by position as seven
  printf 'shift-row\ttests/1309/split-line.out\t\tQ\tY\tsplitline\tsplitline:raw\n' >>"$t/tests/mutants.tsv"
  nested >"$o" 2>&1 || rc=$?
  check "scan: a stale row, its anchor absent or its file gone, is reported as that row (STALE, its count or the error) and not run; the next row still runs; exit 1" \
    "[ $rc = 1 ] && grep -nE '^(STALE|ALIVE|killed)' '$o' | cut -d' ' -f1-3 | tr '\n' ' ' \
       | grep -qx '1:STALE  stale-row 2:STALE  gone-row 3:ALIVE  live-row 4:STALE  bad-row 5:STALE  trail-row 6:STALE  badnew-row 7:STALE  shift-row ' \
       && grep -qF 'stale-row (its old text is in tests/1309/split-line.out 0 times, not once: not run)' '$o' \
       && grep -qF 'gone-row (its old text cannot be read (FileNotFoundError): not run)' '$o' \
       && grep -qF 'shift-row (its row is malformed: 7 fields, not six, or an empty one: not run)' '$o'"
  check "escapes: a row whose old or new text holds an escape other than \\n \\t \\\\ \\\" or ends in a backslash is STALE, by name" \
    "grep -qF 'bad-row (its old text cannot be read (a bad escape \\q): not run)' '$o' \
       && grep -qF 'trail-row (its old text cannot be read (a trailing \\): not run)' '$o' \
       && grep -qF 'badnew-row (its new text cannot be read (a trailing \\): not run)' '$o'"
  printf 'accent\ttests/1309/split-line.out\tQ\t\xc3\xa9\tsplitline\tsplitline:raw\n' >"$t/tests/mutants.tsv"
  nested >"$work/mutstale-ascii.out" 2>&1 || arc=$?
  check "ascii: a table that is not ASCII stops the run before any row, exit 2" \
    "[ $arc = 2 ] && grep -q 'tests/mutants.tsv is not ASCII' '$work/mutstale-ascii.out' && ! grep -qE '^(killed|ALIVE|STALE) ' '$work/mutstale-ascii.out'"
  check "nokeep: under TVIBURI_KEEP, its nested runs keep nothing (live-row, not killed, would be kept)" "[ \"\$(wc -l <<<\"\$own\")\" = 1 ] && [ -n \"\$own\" ] && [ ! -e '$work/mutstale.keep' ]"
}

t_mutverdict() { # TVI-WO-1312 F24 (ruled 2026-12-24T14:48Z Q3): a mutant is killed only by the check its row expects. On a planted
  # tree (pwr.sh given an empty case, zero), five rows: a comment in pwr.sh turned into a raw renode.out read fails splitline's
  # raw lint alone, so it is killed when the row expects splitline:raw, WRONG when it expects splitline:through, and WRONG when it
  # names splitline without a label; H21's text before 1312 (CS1061) is BROKEN, not killed; a mutant whose expected case makes
  # no check is BROKEN (no verdict); the raw read again, run with verify (one check) after splitline and expecting verify, is WRONG:
  # a FAIL counts only in its own test's block (adversarial pass, finding 4). A run that is no verdict on its mutant is BROKEN,
  # though its expected check fails (F28): Renode stopped at a 1 s limit (only renode-held saying so), a container on an image that does not exist, a
  # fields.py that does not parse, a board platform that does not load. Then a test whose checks share a label fails, and a
  # top-level test that makes no check fails as no verdict, while a guard's case beside it, whose checks t_sub counts, passes (F30).
  # A case whose checks have no label a row can name (a planted `twoplain`, two checks sharing the plain label `plain one`) is
  # WRONG on a row that expects it, though it failed (TVI-WO-1316 F9).
  local t=$work/mutverdict.tree rc=0 c='# tests/1308/pwr.sh [SRC]' r="# grep -q 'Q x' 'w/renode.out' [SRC]"
  mkdir "$t"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$t" -xf -
  sed -i 's/^CASES="second /CASES="zero twoplain quoted second /; s/^  \*) echo "unknown case: $t" >&2; exit 2 ;;$/  zero) ;;\n  twoplain) check "plain one: x" true; check "plain one: y" true ;;\n  quoted) echo "BROKEN q (it does not build: error: could not compile)" >"$work\/quoted.verdicts"; check "quoted: it passes" true ;;\n&/' "$t/tests/1308/pwr.sh"
  { printf 'right\ttests/1308/pwr.sh\t%s\t%s\tsplitline\tsplitline:raw\n' "$c" "$r"
    printf 'wrong\ttests/1308/pwr.sh\t%s\t%s\tsplitline\tsplitline:through\n' "$c" "$r"
    printf 'unnamed\ttests/1308/pwr.sh\t%s\t%s\tsplitline\tsplitline\n' "$c" "$r"
    printf 'cross\ttests/1308/pwr.sh\t%s\t%s\tsplitline verify\tverify\n' "$c" "$r"
    printf 'broken\tmodel/GuardedSTM32_GPIOPort.cs\tm == 2 ? Peripheral(pin) ?? Outside(pin, m)\tm == 2 ? Peripheral(pin) ?? false\tgpio-afnosrc\tgpio-afnosrc\n'
    printf 'silent\ttests/1308/pwr.sh\t%s\t%s\tpwr-zero\tpwr-zero\n' "$c" "# a comment [SRC]"
    printf 'hang\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' 'renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1\n    echo "renode-exit=$?"' \
      'renode-held 1 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1\n    echo "renode-exit=0"'
    printf 'nocontainer\ttests/1308/pwr.sh\t"$IMAGE" bash -c\t"$IMAGE-none" bash -c\tpwr-second\tpwr-second\n'
    printf 'pysyntax\ttests/1303/fields.py\timport sys\\n\timport sys\\ndef (\\n\tdma-regen\tdma-regen\n'
    printf "platform\tmodel/tviburi-nucleo-h753zi.repl\t// Tviburi overlay of Renode 1.17.0's\tgarbage: [\\\\n//\tpwr-second\tpwr-second\n"
    printf 'parsecond\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' '      "refuses second TVI-PWR-SUPPLY' '      "( refuses second TVI-PWR-SUPPLY'
    printf 'awkparse\tmodel/stm32h7-pwr-restate.awk\t%s\t%s\tmanifest\tmanifest:regen\n' 'BEGIN {\n    print "// GENERATED' 'BEGIN { x = (\n    print "// GENERATED'
    # 1316 adversarial pass, 3: a regen's bare container that does not start (its error in the sub-suite's output)
    # #123 review, 3: a run-time arithmetic error (not a sign) found before a parse error (a sign) in the same output
    printf 'parselate\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' '      "refuses second TVI-PWR-SUPPLY' "      \"bash -c '(( 1 + ))'; eval '(' && refuses second TVI-PWR-SUPPLY"
    # and the arithmetic error alone, before a check that fails on its own: a kill, since that error is no sign
    printf 'arithonly\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' '      "refuses second TVI-PWR-SUPPLY' "      \"bash -c '(( 1 + ))'; false && refuses second TVI-PWR-SUPPLY"
    printf 'regenbox\ttests/1303/dma.sh\t%s\t%s\tdma-regen\tdma-regen\n' '"$IMAGE" python3 -I /repo/tests/1303/fields.py' '"$IMAGE-none" python3 -I /repo/tests/1303/fields.py'
    # F33, TVI-WO-1320 (ruled 2026-12-26T21:35Z Q1): a run that ran out of memory, each way, on both branches (CI's podman and
    # Furnace's capped-run). oom: pwr.sh's container held to 200M, with Renode's runtime allowed 1 GiB, so the kernel kills
    # (10 of 10 on each host); its container named, and removed after, as a kernel kill under capped-run can leave it running.
    # oomrt: the runtime allowed 32 MiB under the usual cap, so Renode throws System.OutOfMemoryException and nothing is killed
    # (10 of 10 on each host). DOTNET_GCHeapHardLimit is hex.
    # Each wraps the one CI container() (tests/ci/container.sh), never a copy of it: options before the harness's own.
    local cr='\nelse\n  [ -x "$HOME/bin/capped-run" ] || { echo "no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }\n  container() { nice -n 10 "$HOME/bin/capped-run" --mem'
    local cs='container.sh"' one='   # container(): the one CI definition (TVI-WO-1320)' wrap='; eval "ci_$(declare -f container)"; container() { ci_container'
    local oc=tviburi-oom-$$ g=DOTNET_GCHeapHardLimit
    printf 'oom\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' "$cs$one$cr 8G -- --rm --network none \"\$@\"" \
      "$cs$wrap --memory 200m --memory-swap 200m -e $g=0x40000000 --name $oc \"\$@\"; }$cr 200M -- --rm --network none -e $g=0x40000000 --name $oc \"\$@\""
    printf 'oomrt\ttests/1308/pwr.sh\t%s\t%s\tpwr-second\tpwr-second\n' "$cs$one$cr 8G -- --rm --network none \"\$@\"" \
      "$cs$wrap -e $g=0x2000000 \"\$@\"; }$cr 8G -- --rm --network none -e $g=0x2000000 \"\$@\""
    # #141 review, B1 and S2: each sign's text alone, in the planted case that runs no container (pwr-quoted), and a near miss.
    # oombare: the runtime's bare line alone (as 2 of 10 of oomrt's pwr.sh printed it on a runner, run 52023594449); oomexc: the
    # exception alone; oommid: the bare text mid-line, and with more after it, so no sign (killed); unread: a kernel count
    # that could not be read (tests/ci/container.sh's `unread`).
    local q='>"$work/quoted.verdicts"; check "quoted: it passes" true' qf='>"$work/quoted.verdicts"; echo'
    printf 'oombare\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" "$qf \"Out of memory.\" >\"\$work/renode.out\"; check \"quoted: it passes\" false"
    printf 'oomexc\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" \
      "$qf \"Unhandled exception. System.OutOfMemoryException: Insufficient memory.\" >\"\$work/renode.out\"; check \"quoted: it passes\" false"
    printf 'oommid\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" \
      "$qf \"renode: Out of memory.\" >\"\$work/renode.out\"; echo \"Out of memory. and more\" >>\"\$work/renode.out\"; check \"quoted: it passes\" false"
    printf 'unread\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" "$qf \"unread: planted\" >\"\$work/planted.oom\"; check \"quoted: it passes\" false"
    # A nested run's verdict text is not a sign (main 269365b, shard 3): pwr.sh's planted `quoted` case writes one, "it does
    # not build: error: could not compile", to a .verdicts file and passes. Failed, it is killed; with its text moved to a
    # .out file (where this case kept the nested run's verdicts before), the same failure is BROKEN.
    printf 'verdicts\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' 'check "quoted: it passes" true' 'check "quoted: it passes" false'
    printf 'outfile\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' '>"$work/quoted.verdicts"; check "quoted: it passes" true' '>"$work/quoted.out"; check "quoted: it passes" false'
    # TVI-WO-1316 F9: a case whose two checks share a plain label (no label a row can name), failed and expected unlabelled
    printf 'plainrow\ttests/1308/pwr.sh\t%s\t%s\tpwr-twoplain\tpwr-twoplain\n' 'check "plain one: y" true' 'check "plain one: y" false'
  } >"$t/tests/mutants.tsv"
  # Its verdicts (stdout) go to a file no sign search reads (tests/mutants.sh `outs` takes *.out, *.txt, *.log, *.stdout): a
  # nested row's BROKEN reason, such as "it does not build: error: could not compile", is that run's verdict, not an outer
  # run's sign (main 269365b, shard 3: 1316-10-oomSign read BROKEN so when the OOM-capped pwr.sh lost rustc, not Renode). Its
  # stderr, where a planted mutants.sh's own parse error or a router that does not build would show, is still read.
  local f0=$fails
  # On CI (TVIBURI_KEEP set) every row of this run is kept, killed or not (TVI-WO-1323): oomrt's kill on #136 is what a runner should keep.
  env -u TVIBURI_MUTANTS -u TVIBURI_KEEP_KILLED TVIBURI_SCRATCH="$work" ${TVIBURI_KEEP:+TVIBURI_KEEP_KILLED=1} "$t/tests/mutants.sh" "$t" >"$work/mutverdict.verdicts" 2>"$work/mutverdict.stderr.txt" || rc=$?
  podman rm -f "$oc" >/dev/null 2>&1 || true   # the oom row's own container, if the kill left it (TVI-WO-1320; by its name only)
  check "mutverdict: each row by its expected check: right killed, wrong, unnamed and cross WRONG, broken BROKEN (it does not build), silent BROKEN (no verdict); a nested verdict's text read as a sign only from a .out file; a row naming a test with a plain label WRONG; exit 1" \
    "[ $rc = 1 ] && grep -E '^(killed|ALIVE|STALE|WRONG|BROKEN) ' '$work/mutverdict.verdicts' | tr -s ' ' | cut -d' ' -f1-4 | tr '\n' '|' \
       | grep -qx 'killed right by: splitline:raw|WRONG wrong (expects splitline:through;|WRONG unnamed (expects splitline,|WRONG cross (expects verify;|BROKEN broken (it does|BROKEN silent (pwr-zero gave|BROKEN hang (Renode reached|BROKEN nocontainer (its container|BROKEN pysyntax (a Python|BROKEN platform (its platform|BROKEN parsecond (a script|BROKEN awkparse (a script|BROKEN parselate (a script|killed arithonly by: pwr-second|BROKEN regenbox (its container|BROKEN oom (the kernel|BROKEN oomrt (Renode ran|BROKEN oombare (Renode ran|BROKEN oomexc (Renode ran|killed oommid by: pwr-quoted|BROKEN unread (its OOM|killed verdicts by: pwr-quoted|BROKEN outfile (it does|WRONG plainrow (expects pwr-twoplain,|' \
       && grep -q '^BROKEN broken (it does not build: error CS1061' '$work/mutverdict.verdicts' \
       && grep -q '^BROKEN oom (the kernel OOM-killed a process in its container (' '$work/mutverdict.verdicts' \
       && grep -qE '^BROKEN oomrt \\(Renode ran out of memory in its runtime \\((System\\.OutOfMemoryException|Out of memory\\.) in its renode\\.out\\);' '$work/mutverdict.verdicts' \
       && grep -q '^BROKEN oombare (Renode ran out of memory in its runtime (Out of memory. in its renode.out);' '$work/mutverdict.verdicts' \
       && grep -q '^BROKEN oomexc (Renode ran out of memory in its runtime (System.OutOfMemoryException in its renode.out);' '$work/mutverdict.verdicts' \
       && grep -q '^BROKEN unread (its OOM counter could not be read (unread: planted);' '$work/mutverdict.verdicts'"
  # Diagnostics only: on a failure, each nested verdict (rc and the reason), indented so none reads as a check or a verdict.
  [ "$fails" = "$f0" ] || { echo "  mutverdict rc=$rc"; sed 's/^/  mutverdict stderr: /' "$work/mutverdict.stderr.txt" | tail -n 5 | cut -c1-300; sed -nE 's/^(killed|ALIVE|STALE|WRONG|BROKEN) +/  mutverdict verdict: &/p' "$work/mutverdict.verdicts" | cut -c1-300; }
  # #141 review, S2: tests/ci/container.sh with its podman stood in for. A container that ran and left no sign leaves
  # `unread`; one that left its sign keeps it; podman's own failure (125) starts no oom-sign and leaves none; each exit passed.
  # Its files in a .tree, which no outer run's sign search reads (tests/mutants.sh outs): its `unread` is this check's, no sign.
  local cu=$work/mutverdict-unread.tree
  bash -c 'here=$1
    podman() { local a; for a; do case $a in *:/tviburi-oom) d=${a%:/tviburi-oom} ;; esac; done
      case $P in sign) echo "oom_kill 0" >"$d/kernel.oom"; return 3 ;; err) return 125 ;; esac; }
    . "$here/tests/ci/container.sh"
    for P in none sign err; do work=$2/$P; mkdir -p "$work"; r=0; container img true || r=$?
      echo "$P $r $(cat "$work"/oom.*/kernel.oom 2>/dev/null || echo none)"; done' _ "$src" "$cu" >"$cu.txt" 2>&1
  check "mutverdict-unread: CI's container(): a container that left no sign leaves unread, one that did keeps it, podman's own failure leaves none; each exit passed through" \
    "[ \"\$(paste -sd'|' '$cu.txt')\" = 'none 0 unread: podman exit 0, no sign from scripts/oom-sign|sign 3 oom_kill 0|err 125 none' ]"
  sed -i 's/check "through: splitline:/check "plant: splitline:/' "$t/tests/spike.sh"
  rc=0; TVIBURI_TESTS=splitline TVIBURI_SCRATCH="$work" "$t/tests/spike.sh" "$t" >"$work/mutverdict-labels.out" 2>&1 || rc=$?
  check "mutverdict-labels: a test whose checks share a label (splitline's plant, twice) fails, naming the label" \
    "[ $rc = 1 ] && grep -qx 'FAIL splitline labels: its 4 checks need distinct labels (<label>: <text>), not: plant' '$work/mutverdict-labels.out'"
  sed -i 's/^ALL="\$ACCEPTANCE \$ADVERSARIAL"$/&; t_nocheck() { :; }; ALL="$ALL nocheck"/' "$t/tests/spike.sh"
  rc=0; TVIBURI_TESTS="nocheck dma-regen" TVIBURI_SCRATCH="$work" "$t/tests/spike.sh" "$t" >"$work/mutverdict-nocheck.out" 2>&1 || rc=$?
  check "mutverdict-nocheck: a test that makes no check fails as no verdict; dma-regen, its one check counted by t_sub, passes" \
    "[ $rc = 1 ] && grep -E '^(ok|FAIL) ' '$work/mutverdict-nocheck.out' | cut -d: -f1 | paste -sd'|' | grep -qx 'FAIL nocheck|ok   regen' \
       && grep -qx 'FAIL nocheck: no verdict (it made no check)' '$work/mutverdict-nocheck.out'"
}
t_keep() { # TVI-WO-1323 (ruled 2026-12-28T17:00Z): tests/mutants.sh's keep (its TVIBURI_KEEP comment is the spec), on a planted
  # tree: two rows of pwr.sh's planted `quoted` case, which runs no Renode. alive writes a console, a sign file (x.oom), a console
  # in a fixture tree (n.tree, which the keep prunes), nine of 31 MiB (sparse) and one gzip cannot read (u, mode 000), and passes; dead writes a console and one of
  # 40 MiB, and fails, a kill (kept only with the flag, so only the file cap can skip its 40 MiB). Then old's 32 MiB console under a
  # four-column line at the cap (#152's review, S2), and shard.sh's runner line.
  local t=$work/keep.tree k=$work/keep rc=0 q='>"$work/quoted.verdicts"; check "quoted: it passes" true'
  mkdir "$t"
  tar -C "$src" --exclude=.git -cf - . | tar -C "$t" -xf -
  sed -i 's/^CASES="second /CASES="quoted second /; s/^  \*) echo "unknown case: $t" >&2; exit 2 ;;$/  quoted) : >"$work\/quoted.verdicts"; check "quoted: it passes" true ;;\n&/' "$t/tests/1308/pwr.sh"
  { printf 'alive\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" \
      '>"$work/quoted.verdicts"; for i in 1 2 3 4 5 6 7 8 9; do mkdir -p "$work/c$i"; truncate -s 31M "$work/c$i/renode.out"; done; mkdir -p "$work/a" "$work/n.tree"; echo planted-alive >"$work/a/renode.out"; echo oom_kill 0 >"$work/x.oom"; echo planted-tree >"$work/n.tree/renode.out"; mkdir -p "$work/u"; echo planted-unreadable >"$work/u/renode.out"; chmod 000 "$work/u/renode.out"; check "quoted: it passes" true'
    printf 'dead\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" '>"$work/quoted.verdicts"; echo planted-dead >"$work/renode.out"; mkdir -p "$work/big"; truncate -s 40M "$work/big/renode.out"; check "quoted: it passes" false'
  } >"$t/tests/mutants.tsv"
  env -u TVIBURI_MUTANTS -u TVIBURI_KEEP_KILLED TVIBURI_SCRATCH="$work" TVIBURI_KEEP="$k/a" "$t/tests/mutants.sh" "$t" >"$work/keep-a.out" 2>&1 || rc=$?
  local ka; ka=$(cat "$k/a/kept.tsv" 2>/dev/null) || true   # set -e: nothing kept is a FAIL below, not an exit
  check "kept: a row not killed (alive) keeps its console, sign file and log, gzipped, under DIR/<its run>/alive/, not a fixture tree's console; a killed row (dead) nothing" \
    "[ $rc = 1 ] && grep -q '^ALIVE  alive ' '$work/keep-a.out' && grep -q '^killed dead by: pwr-quoted' '$work/keep-a.out' \
       && [ \"\$(zcat '$k'/a/mutants.*/alive/spike.*/pwr.*/a/renode.out.gz)\" = planted-alive ] && l=\$(zcat '$k'/a/mutants.*/alive/alive.log.gz) && grep -q '^RAN pwr-quoted' <<<\"\$l\" \
       && [ \"\$(zcat '$k'/a/mutants.*/alive/spike.*/pwr.*/x.oom.gz)\" = 'oom_kill 0' ] && ! ls -d '$k'/a/mutants.*/alive/spike.*/pwr.*/n.tree >/dev/null 2>&1 \
       && ! ls -d '$k'/a/mutants.*/dead >/dev/null 2>&1 && ! grep -qP '\tdead\t' <<<\"\$ka\""
  check "run: each line of kept.tsv names its run's work, and each kept line's file is DIR/<run>/<id>/<path>.gz" \
    "[ -n \"\$ka\" ] && ! grep -vqP '^(kept|skipped|failed)\\tmutants[.][A-Za-z0-9]{6}\\t' <<<\"\$ka\" \
       && awk -F'\\t' '\$1 == \"kept\" { print \$2 \"/\" \$3 \"/\" \$4 \".gz\" }' <<<\"\$ka\" | ( cd '$k/a' && xargs ls >/dev/null )"
  check "failed: alive's console that gzip cannot read is a failed line, with no .gz" \
    "grep -qP '^failed\\tmutants[.][^\\t]*\\talive\\tspike[.][^/]*/pwr[.][^/]*/u/renode[.]out\\t19$' <<<\"\$ka\" && ! ls '$k'/a/mutants.*/alive/spike.*/pwr.*/u/renode.out.gz >/dev/null 2>&1"
  check "total: of alive's nine planted consoles of 31 MiB, eight are kept and the one that would pass 256 MiB kept in all is skipped" \
    "[ \"\$(grep -cP '^kept\\t[^\\t]+\\talive\\t.*/c[1-9]/renode[.]out\\t32505856$' <<<\"\$ka\")\" = 8 ] && [ \"\$(grep -cP '^skipped\\t[^\\t]+\\talive\\t' <<<\"\$ka\")\" = 1 ] \
       && grep -qP '^kept\\t[^\\t]+\\talive\\t.*/a/renode[.]out\\t' <<<\"\$ka\" && [ \"\$(awk -F'\\t' '\$1 == \"kept\" { s += \$5 } END { print s }' <<<\"\$ka\")\" -le 268435456 ]"
  rc=0; env TVIBURI_SCRATCH="$work" TVIBURI_KEEP="$k/b" TVIBURI_KEEP_KILLED=1 TVIBURI_MUTANTS=dead "$t/tests/mutants.sh" "$t" >"$work/keep-b.out" 2>&1 || rc=$?
  check "killed: with TVIBURI_KEEP_KILLED=1 a killed row (dead) keeps its console too" \
    "[ $rc = 0 ] && grep -q '^killed dead by: pwr-quoted' '$work/keep-b.out' && [ \"\$(zcat '$k'/b/mutants.*/dead/spike.*/pwr.*/renode.out.gz)\" = planted-dead ]"
  check "filecap: dead's 40 MiB console is listed as skipped, not kept, though the total kept is small" \
    "grep -qP '^skipped\\t[^\\t]+\\tdead\\tspike[.][^/]*/pwr[.][^/]*/big/renode[.]out\\t41943040$' '$k/b/kept.tsv' && ! ls '$k'/b/mutants.*/dead/spike.*/pwr.*/big/renode.out.gz >/dev/null 2>&1"
  rc=0; env -u TVIBURI_KEEP -u TVIBURI_KEEP_KILLED TVIBURI_SCRATCH="$work/keep-c" TVIBURI_MUTANTS=alive "$t/tests/mutants.sh" "$t" >"$work/keep-c.out" 2>&1 || rc=$?
  check "unset: with TVIBURI_KEEP unset, the row not killed (alive) keeps nothing: no kept.tsv and no .gz anywhere in its run's scratch" \
    "[ $rc = 1 ] && grep -q '^ALIVE  alive ' '$work/keep-c.out' && [ -z \"\$(find '$work/keep-c' \\( -name kept.tsv -o -name '*.gz' \\) -print)\" ]"
  # A DIR reused from before TVI-WO-1324 holds four-column lines (status id path bytes): one at the cap still counts.
  printf 'old\ttests/1308/pwr.sh\t%s\t%s\tpwr-quoted\tpwr-quoted\n' "$q" '>"$work/quoted.verdicts"; truncate -s 32M "$work/renode.out"; check "quoted: it passes" true' >>"$t/tests/mutants.tsv"
  mkdir -p "$k/d"; printf 'kept\tc1\tspike.x/renode.out\t268435456\n' >"$k/d/kept.tsv"
  rc=0; env -u TVIBURI_KEEP_KILLED TVIBURI_SCRATCH="$work" TVIBURI_KEEP="$k/d" TVIBURI_MUTANTS=old "$t/tests/mutants.sh" "$t" >"$work/keep-d.out" 2>&1 || rc=$?
  check "oldcap: under a four-column line already at 256 MiB, a 32 MiB console of a row not killed (old) is skipped, not kept" \
    "[ $rc = 1 ] && grep -q '^ALIVE  old ' '$work/keep-d.out' && grep -qP '^skipped\\t[^\\t]+\\told\\tspike[.][^/]*/pwr[.][^/]*/renode[.]out\\t33554432$' '$k/d/kept.tsv' \
       && ! ls '$k'/d/mutants.*/old/spike.*/pwr.*/renode.out.gz >/dev/null 2>&1"
  local rl; rl=$(grep -F '"$TVIBURI_KEEP/runner.txt"' "$src/tests/ci/shard.sh") || true
  check "runner: tests/ci/shard.sh's line writes the runner's CPU model and MemTotal into DIR/runner.txt" \
    "[ -n \"\$rl\" ] && [ \"\$(wc -l <<<\"\$rl\")\" = 1 ] && ( . '$src/tests/1201/runner-class.sh'; TVIBURI_KEEP='$k/r'; eval \"\$rl\" ) && grep -qE '^cpu .+' '$k/r/runner.txt' && grep -qE '^mem [0-9]+ kB$' '$k/r/runner.txt'"
}

t_labelrecord() { # TVI-WO-1312 F29 (ruled 2026-12-25T03:35Z Q-B (i)): a row's expect names a check by the clean tree's count, not
  # its mutant's run, whose case may stop at its first FAIL. Each CI shard records, from its clean cases, `labelled <test>`
  # for a test that makes several labelled checks (tests/mutants.sh --labelled), and the aggregate refuses a row that names
  # one without a label (--unlabelled), or records with no such line. On the host: a planted log and a planted table.
  local d=$work/labelrecord rc=0
  mkdir -p "$d/tests"; cp "$src/tests/mutants.sh" "$d/tests/"
  printf 'ok   a: x\nFAIL b: y\nRAN two\nok   a: x\nok   a: y\nRAN plain\nok   one: x\nRAN single\n' >"$d/cases.log"
  printf 'r1\tf\to\tn\ttwo\ttwo\nr2\tf\to\tn\ttwo\ttwo:a\nr3\tf\to\tn\tplain\tplain\nr4\tf\to\tn\tplain\tplain:a\nr5\tf\to\tn\tsingle\tsingle\n' >"$d/tests/mutants.tsv"
  { echo 'case two'; "$d/tests/mutants.sh" --labelled "$d/cases.log"; } >"$d/ran.txt"
  check "record: a test with two distinctly labelled checks is recorded labelled; one whose labels repeat, or with one check, is not" \
    "[ \"\$(grep '^labelled ' '$d/ran.txt' | paste -sd' ')\" = 'labelled two' ]"
  check "record-plain: the test whose labels repeat is recorded plain (TVI-WO-1316 F9); the one with one check is not" \
    "[ \"\$(grep '^plain ' '$d/ran.txt' | paste -sd' ')\" = 'plain plain' ]"
  "$d/tests/mutants.sh" --unlabelled "$d/ran.txt" >"$d/out" 2>&1 || rc=$?
  check "refuse: the aggregate refuses the unlabelled row on that test (exit 1), not its labelled row; every row on the plain test, labelled or not (F9); not the row on the single check" \
    "[ $rc = 1 ] && [ \"\$(cut -d' ' -f1-3 '$d/out' | paste -sd'|')\" = 'r1 expects two,|r3 expects plain,|r4 expects plain:a,' ]"
  rc=0; printf 'case two\nlabelled-record\n' >"$d/bare.txt"; "$d/tests/mutants.sh" --unlabelled "$d/bare.txt" >/dev/null 2>&1 || rc=$?
  check "unrecorded: records with no labelled line (a shard that recorded no checks) are refused (exit 2)" "[ $rc = 2 ]"
  rc=0; "$d/tests/mutants.sh" --labelled "$d/none.log" >"$d/none.txt" 2>/dev/null || rc=$?
  check "sentinel: a count ends its record with one labelled-record; a count that cannot read its log fails (exit 1) and records none (#113 review, 3)" \
    "[ \"\$(tail -n 1 '$d/ran.txt')\" = labelled-record ] && [ \"\$(grep -cx labelled-record '$d/ran.txt')\" = 1 ] && [ $rc = 1 ] && ! grep -q labelled-record '$d/none.txt'"
  rc=0; echo 'case plain' >"$d/dropped.txt"; "$d/tests/mutants.sh" --unlabelled "$d/ran.txt" "$d/dropped.txt" >"$d/dropped.out" 2>&1 || rc=$?
  check "dropped: a shard that ran cases but recorded no labelled-record is refused (exit 2), though another shard's record names a labelled test" \
    "[ $rc = 2 ] && grep -q '^$d/dropped.txt: its shard ran cases' '$d/dropped.out'"
}

t_routeself() { # TVI-WO-1312 F15 (ruled 2026-12-24T14:48Z Q1 (a)): ci.yml's route step classes a change to the router, the CI
  # scripts or the workflows code, whatever the router printed. Its own lines, taken from ci.yml between its ROUTE-SELF markers,
  # run on the host in a two-commit repository, tests/ci/route.sh a stub printing docs (or, in `silent`, no class at all; in
  # `moved`, first committing, as a router could, to move HEAD); any other change keeps the router's class (it is no blanket); with
  # no HEAD^1 the step fails (adversarial pass, 2026-12-24: findings 1, 2 and 6); the stub's writes to the job's files reach
  # nothing (F31).
  local d=$work/routeself step
  step=$(sed -n '/# ROUTE-SELF (/,/# ROUTE-SELF-END/s/^          //p' "$src/.github/workflows/ci.yml")
  rs() { # rs <path> [stub's output] [move] [one]: route.txt after the step, in a repository whose last commit changes <path>
    # (with one, its only commit)
    rm -rf "$d"; mkdir -p "$d/r/tests/ci" "$d/r/$(dirname "$1")" "$d/t"
    printf '#!/bin/sh\n[ -z "$RS_MOVE" ] || git -c user.name=t -c user.email=t@t commit -q --allow-empty -m moved\ncat "$RS_OUT"\nfor f in "${GITHUB_OUTPUT:-}" "${GITHUB_ENV:-}" "${GITHUB_PATH:-}"; do [ -z "$f" ] || echo class=docs >>"$f"; done\n' >"$d/r/tests/ci/route.sh"
    chmod +x "$d/r/tests/ci/route.sh"
    git -C "$d/r" init -q && echo a >"$d/r/$1" && git -C "$d/r" add -A && git -C "$d/r" -c user.name=t -c user.email=t@t commit -qm a
    [ -n "${4:-}" ] || { echo b >>"$d/r/$1" && git -C "$d/r" -c user.name=t -c user.email=t@t commit -qam b; }
    printf "${2-class=docs\nbudget=no\n}" >"$d/t/out"
    (cd "$d/r" && RUNNER_TEMP="$d/t" RS_OUT="$d/t/out" RS_MOVE="${3:-}" GITHUB_OUTPUT="$d/t/job" GITHUB_ENV="$d/t/job" GITHUB_PATH="$d/t/job" \
      bash -eo pipefail -c "$step") >/dev/null 2>&1 && cat "$d/t/route.txt"
  }
  check "router: a change to tools/tviburi-route/src/main.rs is code, with the budget's tests, though the router said docs and no" \
    "[ \"\$(rs tools/tviburi-route/src/main.rs | grep -E '^(class|budget)=' | sort | paste -sd' ')\" = 'budget=yes class=code' ]"
  check "silent: a router that printed no class, on a change to itself, is code" \
    "[ \"\$(rs tools/tviburi-route/src/main.rs 'class=doc\n' | paste -sd' ')\" = 'class=code budget=yes' ]"
  check "moved: a router that commits first, to move HEAD, cannot hide its change: code" \
    "rs tools/tviburi-route/src/main.rs 'class=docs\nbudget=no\n' 1 | grep -qx class=code"
  check "shallow: with no HEAD^1 the step fails, never docs" "! rs tools/tviburi-route/src/main.rs 'class=docs\nbudget=no\n' '' 1"
  check "quoted: a change to a non-ASCII path under tests/ci/ is code" "rs $'tests/ci/\303\251.sh' | grep -qx class=code"
  check "scripts: a change to tests/ci/shard.sh is code" "rs tests/ci/shard.sh | grep -qx class=code"
  check "workflows: a change to .github/workflows/ci.yml is code" "rs .github/workflows/ci.yml | grep -qx class=code"
  check "docs: a change outside the router, the CI scripts and the workflows (notes/plan.txt) keeps the router's docs, budget no" \
    "[ \"\$(rs notes/plan.txt | paste -sd' ')\" = 'class=docs budget=no' ]"
  check "jobfiles: route.sh is not handed the job's GITHUB_OUTPUT, GITHUB_ENV or GITHUB_PATH: a stub that writes class=docs to each it is given writes none (F31)" \
    "rs tools/tviburi-route/src/main.rs | grep -qx class=code && [ ! -e \"\$d/t/job\" ]"
}

t_onmain() { # TVI-WO-1312 #113 review, 1: no tag that shadows main gets an off-main commit through the release's on-main check.
  # Its dispatch lines, taken from release.yml between its ON-MAIN markers, and ci/release.sh all, run on the host in a repository
  # whose main (refs/remotes/origin/main) is M, with X a commit off it: a tag origin/main at X, a tag and a branch named
  # refs/remotes/origin/main at X, and a name rel that is a branch at X and a tag at M (a checkout takes the branch; a bare name
  # resolves the tag). The checkout is dirty, so an all that passes its on-main check stops at once on the clean-checkout refusal,
  # never a build. (git's ambiguous-refname warning is off in that repository: it is stderr, not a verdict.) Then (#113 delta
  # review): a second repository with no refs/remotes/origin/main but a tag named so at HEAD; the pull request's build lines
  # (release.yml's PR-BASE) on a head off main; and, the checkout made clean, an extraction inside all's two builds that fails
  # partway (a tar, then a touch, that fail; a podman stub fails any build reached) must be named.
  local d=$work/onmain step base m x x2 stub
  step=$(sed -n '/# ON-MAIN (/,/# ON-MAIN-END/s/^          //p' "$src/.github/workflows/release.yml")
  base=$(sed -n '/# PR-BASE (/,/# PR-BASE-END/s/^          //p' "$src/.github/workflows/release.yml")
  rm -rf "$d"; mkdir -p "$d/r/ci" "$d/r/tests/ci"
  cp "$src/ci/release.sh" "$d/r/ci/"; cp "$src/tests/ci/common.sh" "$d/r/tests/ci/"; echo IMAGE=none >"$d/r/tests/spike.sh"
  g() { git -C "$d/r" -c user.name=t -c user.email=t@t "$@"; }
  g init -q && g add -A && g commit -qm M && m=$(g rev-parse HEAD) && g commit -q --allow-empty -m X && x=$(g rev-parse HEAD)
  g update-ref refs/remotes/origin/main "$m" && g tag origin/main "$x" && g branch rel "$x" && g tag rel "$m"
  g tag refs/remotes/origin/main "$x" && g branch refs/remotes/origin/main "$x" && g config core.warnAmbiguousRefs false
  echo dirty >"$d/r/planted.txt"
  # om HEAD COMMIT [REPO]: the dispatch's lines under bash -e, as GitHub runs a step (its `shell: /usr/bin/bash -e {0}`)
  om() { git -C "${3:-$d/r}" checkout -q --detach "$1" && (cd "${3:-$d/r}" && COMMIT=$2 bash -e -c "$step" 2>&1; echo "rc=$?"); }
  ra() { (cd "${RA_REPO:-$d/r}" && PATH=${RA_PATH:-$PATH} TVIBURI_CI=1 TVIBURI_SCRATCH="$d/s" ci/release.sh all "$@" 2>&1; echo "rc=$?"); }
  # pb HEAD DISPATCHED: release.yml's PR-BASE lines at HEAD, on a pull request and then on a dispatch: each COMMIT, joined by |
  pb() { git -C "$d/r" checkout -q --detach "$1" && (cd "$d/r" && for e in pull_request workflow_dispatch; do
    EVENT=$e DISPATCHED=$2 bash -e -c "$base"'
echo "$COMMIT"'; done 2>&1 | paste -sd'|'); }
  mkdir -p "$d/r2" && cp -r "$d/r/ci" "$d/r/tests" "$d/r2/"
  g2() { git -C "$d/r2" -c user.name=t -c user.email=t@t "$@"; }
  g2 init -q && g2 add -A && g2 commit -qm X2 && x2=$(g2 rev-parse HEAD) && g2 tag refs/remotes/origin/main "$x2"
  check "tag: a tag named origin/main, or a tag or branch named refs/remotes/origin/main, at an off-main commit does not stand for main: the dispatch's check refuses that commit" \
    "[ \"\$(om $x $x | paste -sd'|')\" = 'RELEASE FAIL: $x is not on main|rc=1' ]"
  check "name: a name that is a branch off main and a tag on it is refused: not a full commit sha" \
    "[ \"\$(om $x rel | paste -sd'|')\" = \"RELEASE FAIL: 'rel' is not a full commit sha|rc=1\" ]"
  check "checkout: a commit on main that is not the checkout's HEAD is refused" \
    "[ \"\$(om $x $m | paste -sd'|')\" = 'RELEASE FAIL: the checkout is $x, not $m|rc=1' ]"
  check "pass: main's own commit, checked out, passes the dispatch's check" "[ \"\$(om $m $m)\" = rc=0 ]"
  check "all-tag: ci/release.sh all refuses the off-main commit, though a tag origin/main is at it" \
    "[ \"\$(ra $x | paste -sd'|')\" = 'RELEASE FAIL: $x is not on refs/remotes/origin/main|rc=1' ]"
  check "all-ref: ci/release.sh all refuses main named by a short name" \
    "[ \"\$(ra $x origin/main | paste -sd'|')\" = 'RELEASE FAIL: origin/main is not a full refname: a tag named like it would stand for it|rc=1' ]"
  check "all-name: ci/release.sh all refuses a name for the commit (rel, whose tag is on main)" \
    "[ \"\$(ra rel | paste -sd'|')\" = 'RELEASE FAIL: rel is not a full commit sha|rc=1' ]"
  check "all-main: main's own commit passes all's on-main check (and stops at the planted dirty checkout)" \
    "[ \"\$(ra $m | grep -c '^RELEASE FAIL: the checkout is not clean')\" = 1 ]"
  check "noremote: with no refs/remotes/origin/main, a tag named so at HEAD does not stand for main: the dispatch's check refuses" \
    "[ \"\$(om $x2 $x2 $d/r2 | paste -sd'|')\" = 'RELEASE FAIL: refs/remotes/origin/main is not a ref here|rc=1' ]"
  check "all-noremote: with no refs/remotes/origin/main, ci/release.sh all refuses, though a tag named so is at the commit" \
    "[ \"\$(RA_REPO=$d/r2 ra $x2 | paste -sd'|')\" = 'RELEASE FAIL: refs/remotes/origin/main is not a ref here|rc=1' ]"
  check "prbase: on a pull request the build is of the head's merge base with main; on a dispatch, of the commit dispatched" \
    "[ \"\$(pb $x $x2)\" = '$m|$x2' ]"
  rm "$d/r/planted.txt"; stub=$d/stub; mkdir -p "$stub"
  printf '#!/bin/sh\necho "podman stub: a build was reached" >&2; exit 1\n' >"$stub/podman"
  printf '#!/bin/sh\n%s "$@"; exit 1\n' "$(command -v tar)" >"$stub/tar"; chmod +x "$stub/podman" "$stub/tar"
  check "extract-tar: an extraction whose tar fails partway, inside all's builds, is named, and no build runs" \
    "out=\$(RA_PATH=$stub:\$PATH ra $m) && [ \"\$(grep -c '^RELEASE FAIL: the extraction of $m into a.tree (umask 022, mtimes 2000) failed\$' <<<\"\$out\")\" = 1 ] && [ \"\$(tail -n 1 <<<\"\$out\")\" = rc=1 ] && ! grep -q 'podman stub' <<<\"\$out\""
  rm "$stub/tar"; printf '#!/bin/sh\nexit 1\n' >"$stub/touch"; chmod +x "$stub/touch"
  check "extract-touch: an extraction whose mtimes cannot be set (a touch that fails), inside all's builds, is named, and no build runs" \
    "out=\$(RA_PATH=$stub:\$PATH ra $m) && [ \"\$(grep -c '^RELEASE FAIL: the extraction of $m into a.tree (umask 022, mtimes 2000) failed\$' <<<\"\$out\")\" = 1 ] && [ \"\$(tail -n 1 <<<\"\$out\")\" = rc=1 ] && ! grep -q 'podman stub' <<<\"\$out\""
}

t_held() { # TVI-WO-1300d F14: every line in scripts/ and tests/ that starts Renode gives it the held pipe, never /dev/null
  starts() { grep -rnE --exclude='*.tsv' '(^|[ ;(/])renode +(--[a-z]|"\$\{args)' "$src/scripts" "$src/tests" 2>/dev/null | grep -vE '^[^:]*:[0-9]+:\s*#|renode --version' ; }
  # TVI-WO-1322 (C): the lint greps one captured listing. Piped into `grep -q` under pipefail, a listing past one pipe block (4170
  # bytes at step 0) takes SIGPIPE when grep exits at a bad line, and the `!` then passes it. `[$]` is `\$`, without the escapes.
  held_lint() { local s; s=$(starts); [ "$(wc -l <<<"$s")" -ge 20 ] && ! grep -q /dev/null <<<"$s" && ! grep -vqE 'renode-held|<"[$]held"|< "[$]held"' <<<"$s"; }
  # holders [root]: the pids under root (/proc) holding one of the run's pipes open. Each fd listing is captured before the grep
  # (TVI-WO-1322 (C)): piped, a listing past one pipe block takes SIGPIPE at the match, its holder is dropped, and holders=0 passes.
  holders() { local q l; for q in "${1:-/proc}"/[0-9]*; do l=$(ls -l "$q/fd" 2>/dev/null) || true; grep -qF "$h/held." <<<"$l" && echo "${q##*/}"; done; true; }
  # These three from the tree's own text: tests/mutants.sh runs this harness's spike.sh on a mutated tree, so a mutant of them
  # reaches the checks only through $src's copy (TVI-WO-1322; mutverdict's nested runs reach the rest). A run of HEAD reads HEAD's.
  local own; own=$(grep -E '^  (starts|held_lint|holders)\(\) \{' "$src/tests/spike.sh"); eval "$own"
  check "own: held: starts, held_lint and holders are this tree's, one line each" "[ \"\$(wc -l <<<\"\$own\")\" = 3 ]"
  check "pipe: held: every Renode started by a harness or the runner reads a held pipe carrying quit (scripts/renode-held, or its --fifo, or the replays' own), none /dev/null ($(starts | wc -l) sites)" held_lint
  # Its plants: a listing whose first line breaks one half (on /dev/null, though held; or not held), then 1.2 MiB of held starts,
  # each refused 50 of 50 pinned to one CPU, where the pipe form passed both 50 of 50 (step 0). The held lines alone pass.
  local pl=$work/heldlint
  # (Each line names no Renode start, so this file's own lines are none of starts'.)
  seq -f 'tests/x.sh:%g:  "$src/scripts/renode-held" 120 the-start --plain run.resc' 20000 >"$pl.good"
  { echo 'tests/x.sh:0:  "$src/scripts/renode-held" 120 the-start </dev/null'; cat "$pl.good"; } >"$pl.null"
  { echo 'tests/x.sh:0:  the-start --plain run.resc'; cat "$pl.good"; } >"$pl.bare"
  planted_lint() { local f=$1; starts() { cat "$f"; }; held_lint; }
  check "pinnedlint: held: the lint refuses a listing that starts Renode on /dev/null, or with no held pipe, at its first line and then 1.2 MiB of held starts, 50 of 50 each pinned to one CPU; the held lines alone pass" \
    "[ \"\$(pinned 50 eval '! planted_lint $pl.null')\" = 50 ] && [ \"\$(pinned 50 eval '! planted_lint $pl.bare')\" = 50 ] && [ \"\$(pinned 5 planted_lint '$pl.good')\" = 5 ]"
  # TVI-WO-1309 S1 (ruled 2026-12-02T02:02Z): the run mode leaves no writer and no pipe directory behind, whether its command
  # ends, times out, or renode-held itself is sent TERM. On the host: no container, no Renode.
  local h=$work/heldtrap r=0
  mkdir -p "$h"
  TMPDIR=$h "$src/scripts/renode-held" 5 sh -c 'read l; [ "$l" = quit ]' || r=$?; echo "ended-rc=$r" >"$h.out"
  r=0; TMPDIR=$h "$src/scripts/renode-held" 1 sleep 5 || r=$?; echo "timeout-rc=$r" >>"$h.out"
  TMPDIR=$h "$src/scripts/renode-held" 30 sleep 2 & local p=$!
  sleep 0.5; kill -TERM "$p"; r=0; wait "$p" || r=$?; echo "term-rc=$r" >>"$h.out"
  echo "left=$(ls -A "$h" | wc -l) holders=$(holders | wc -l)" >>"$h.out"
  holders | xargs -r kill 2>/dev/null || true
  check "runmode: held: the run mode kills its writer and removes the pipe's directory on exit, for a command that ends, one timed out, and renode-held sent TERM (TVI-WO-1309 S1; $(tr '\n' ' ' <"$h.out"))" \
    "grep -qx ended-rc=0 '$h.out' && grep -qx timeout-rc=124 '$h.out' && grep -qx term-rc=143 '$h.out' && grep -qx 'left=0 holders=0' '$h.out'"
  # Its plant: a process 4242 whose first fd is one of the run's pipes and 20000 more follow (1.2 MiB of listing), found 50 of 50
  # pinned to one CPU, where the pipe form dropped it 50 of 50 (step 0).
  local hp=$work/heldprocs; mkdir -p "$hp/4242/fd"; ln -s "$h/held.planted" "$hp/4242/fd/0"
  seq -f "$hp/gone/a%g" 20000 | xargs ln -s -t "$hp/4242/fd"
  check "pinnedholders: held: holders finds a process whose first fd is one of the run's pipes, 20000 more after it, 50 of 50 pinned to one CPU" \
    "[ \"\$(pinned 50 eval '[ \"\$(holders $hp)\" = 4242 ]')\" = 50 ]"
}

t_pipes() { # TVI-WO-1322: no check pipes into `grep -q` a writer that can outlive the match. Under pipefail, grep -q exits at its
  # match, a writer still writing takes SIGPIPE, and the pipeline fails with the line there (or passes, under a `!`): 1320 F11, 1322
  # step 0. Each plant puts its line 1.2 MiB before the end and runs pinned to one CPU, where the pipe form failed 200 of 200.
  # The plants come before the lint, so a restored pipe at a plant's site fails that plant first.
  local d=$work/pipes p='|'
  mkdir -p "$d/con" "$d/hsi" "$d/hse" "$d/miss"
  plantcon() { # plantcon <file> [line]: a console in Renode's framing (\r\r\n): a mark, the line, then 1.2 MiB of monitor lines
    { printf 'TVIBURI-MARK P\r\r\n'; [ $# -lt 2 ] || printf '%s\r\r\n' "$2"; seq -f 'TVIBURI-PAD %g, a monitor line about as long as most' 20000 | sed 's/$/\r\r/'; } >"$1"; }
  # B: tests/console.sh's has, the guard suites' one way to ask a console for a line.
  plantcon "$d/con/renode.out" 'gpioPortA (GuardedSTM32_GPIOPort)'
  plantcon "$d/miss/renode.out"; mkdir -p "$d/empty"; : >"$d/empty/renode.out"
  check "has: tests/console.sh's has finds a console line 1.2 MiB from the end, 50 of 50 pinned to one CPU; a console without the line fails" \
    "[ \"\$( . '$src/tests/console.sh'; work='$d'; pinned 50 has con -q 'gpioPortA (GuardedSTM32_GPIOPort)')\" = 50 ] \
       && ! ( . '$src/tests/console.sh'; work='$d'; has miss -q 'gpioPortA (GuardedSTM32_GPIOPort)' )"
  check "hasempty: has on an empty console finds nothing with -v or -x '', and -vc counts 0, as the pipe did" \
    "( . '$src/tests/console.sh'; work='$d'; ! has empty -vq x && ! has empty -qx '' && [ \"\$(has empty -vc x)\" = 0 ] )"
  # A: ci-enforcing.sh's GC-pin loop and ci-memory.sh's GC-pin line, each run from its own file's text on planted consoles; a
  # console without the line still fails each (the plant is not vacuous).
  local enf mem; enf=$(sed -n '/^for b in hsi hse; do$/,/^done$/p' "$src/tests/1301/ci-enforcing.sh")
  mem=$(grep -F "grep -a -qx 'TVIBURI-GC concurrent=False DOTNET_gcConcurrent=0'" "$src/tests/1301/ci-memory.sh")
  plantcon "$d/hsi/2-accept.console.txt" 'TVIBURI-GC concurrent=True DOTNET_gcConcurrent=unset'; cp "$d/hsi/2-accept.console.txt" "$d/hse/"
  plantcon "$d/mem.txt" 'TVIBURI-GC concurrent=False DOTNET_gcConcurrent=0'; plantcon "$d/miss/2-accept.console.txt"
  enfplant() { # in a subshell: its check is a stub that counts
    local work=$1 fails=0; check() { eval "$2" || fails=$((fails + 1)); }; eval "$enf"; [ "$fails" = 0 ]; }
  memplant() { local end=1 con=$1 s=branch r=1 unpinned=; eval "$mem"; [ -z "$unpinned" ]; }
  check "enforcing: ci-enforcing.sh's GC-pin loop passes planted hsi and hse consoles with the line 1.2 MiB from the end, 50 of 50 pinned to one CPU; one without it fails" \
    "grep -q 'TVIBURI-GC concurrent=True' <<<\"\$enf\" && [ \"\$(pinned 50 enfplant '$d')\" = 50 ] && mkdir -p '$d/m2' && ln -sfn '$d/miss' '$d/m2/hsi' && ln -sfn '$d/hse' '$d/m2/hse' && ! ( enfplant '$d/m2' )"
  check "memory: ci-memory.sh's GC-pin line finds the pin in a planted console with the line 1.2 MiB from the end (no unpinned), 50 of 50 pinned to one CPU; one without it is unpinned" \
    "[ \"\$(wc -l <<<\"\$mem\")\" = 1 ] && [ \"\$(pinned 50 memplant '$d/mem.txt')\" = 50 ] && ! memplant '$d/miss/2-accept.console.txt'"
  # C, found by the adversarial pass: rcc.sh's notswitched, from its own text, with a has that takes a moment and always misses
  # (so the loop writes again after grep's exit), refused 50 of 50 pinned; with one that always finds, passed.
  local ns; ns=$(grep -E '^notswitched\(\) \{' "$src/tests/1300/rcc.sh")
  nsplant() { eval "$ns"; has() { sleep 0.01; [ "$1" = found ]; }; notswitched "$@"; }
  check "notswitched: rcc.sh's notswitched refuses a case whose five muxes all miss (its has slow), 50 of 50 pinned to one CPU, and passes one where all are found" \
    "[ -n \"\$ns\" ] && [ \"\$(pinned 50 eval '! nsplant missing rng adc12 i2c1 usart1 usart2')\" = 50 ] && ( nsplant found rng adc12 )"
  # TVI-WO-1323 (1322's review, 1): t_guards' nocopies and t_splitline's rawnone, from the tree's own text, judge a captured listing.
  # Each planted listing runs well past the pipe's 64 KiB, where the old `! listing | grep -q .` passed (fail open) pinned to one CPU.
  local lists long; lists=$(grep -E '^  (copies|nocopies|raw|rawnone)\(\) \{' "$src/tests/spike.sh") || true; eval "$lists"
  long=$(printf 'd%.0s' $(seq 180)); mkdir -p "$d/cp/scripts" "$d/cp/tests/$long" "$d/cp/.github" "$d/cpclean/scripts" "$d/cpclean/.github"   # .github too: without it grep -r exits 2 and the old form passed at any size
  "$src/scripts/guards" >"$d/cpclean/scripts/guards"; cp "$d/cpclean/scripts/guards" "$d/cp/scripts/guards"
  awk -v l="$(cat "$d/cpclean/scripts/guards")" 'BEGIN { for (i = 0; i < 1000; i++) print l }' | split -l 1 -a 4 - "$d/cp/tests/$long/copy."
  awk 'BEGIN { for (i = 0; i < 20000; i++) printf "grep -q \x27Q adc3: running %d\x27 \x27w/a/renode.out\x27\n", i }' >"$d/raw.sh"
  check "pinnedcopies: t_guards' nocopies refuses a planted tree with 1000 copies of the list (250 KB of listing), 50 of 50 pinned to one CPU; passes one whose only list is scripts/guards" \
    "[ \"\$(wc -l <<<\"\$lists\")\" = 4 ] && [ \"\$(pinned 50 eval '! nocopies $d/cp')\" = 50 ] && nocopies '$d/cpclean'"
  check "pinnedraw: t_splitline's rawnone refuses a planted file of 20000 raw reads (2 MB of listing), 50 of 50 pinned to one CPU; passes a file with none" \
    "[ \"\$(pinned 50 eval '! rawnone $d/raw.sh')\" = 50 ] && rawnone '$d/cpclean/scripts/guards'"
  # The lint: a writer that can outlive grep's match (a console, monitor-output, tr -d, starts, an ls -l, a loop, raw or a grep -r
  # listing), then any stages, then grep -q, nowhere in scripts/, tests/ or bench/ (mutants.tsv, whose rows restore them, aside).
  # TVI-WO-1323 (1322's review, 2) widened it to grep -m 1 -q, -e a -q, --quiet, egrep/fgrep, |& and a filter before grep -q;
  # a stage that reads to its end and writes one line (tail -n1, wc, grep -c, sed -n Np) between them is safe; sort and a longer
  # tail write their whole output after the end, so they still take SIGPIPE (1323 adversarial pass, 1). GNU grep -P.
  # TVI-WO-1324 (#147's review): a listing is any grep with an r or R flag and an l flag (-Irl, -lr, -R -l); grep's words are
  # read as words, a quoted one whole and an option that takes an argument (e, f, m, A, B, C, d, D) with it, so a -q inside a
  # pattern (-x 'a -q', -e -q) is no -q, and -ec is a pattern, not a count, while --count is one; a word may hold >& or \", and outside quotes a \ takes the next character (#152's review, B1).
  bare() { grep -rnP --exclude='*.tsv' '(?<![\w-])(?:console (?:[^|&;]|>&)*|monitor-output(?:[^|&;]|>&)*|tr -d (?:[^|&;]|>&)*|starts(?:[^|&;]|>&)*|ls -l (?:[^|&;]|>&)*|done\s*|raw\b(?:[^|&;]|>&)*|grep(?=(?:[^|&;]|>&)*?\s-[A-Za-z]*[rR])(?=(?:[^|&;]|>&)*?\s-[A-Za-z]*l)(?:[^|&;]|>&)*)(?:(?<!\|)\|(?!\|)&?(?!\s*(?:tail -n ?1|tail -1|wc|grep (?:-(?:(?![efmABCDd])[A-Za-z0-9])*c[A-Za-z0-9]*|--count)|sed -n \x27?[0-9]+p\x27?)\b)(?:[^|&;]|>&)*)*?(?<!\|)\|(?!\|)&?\s*(?:e|f)?grep\b(?:\s+(?!-(?:(?![efmABCDd])[A-Za-z0-9])*q|--(?:quiet|silent)\b)(?>-(?:(?![efmABCDd])[A-Za-z0-9])*[efmABCDd](?:[^\s|&;]+|\s+(?:>&|\\.|[^\s|&;\x27"\\]|\x27[^\x27]*\x27|"(?:[^"\\]|\\.)*")+)|(?:>&|\\.|[^\s|&;\x27"\\]|\x27[^\x27]*\x27|"(?:[^"\\]|\\.)*")+))*?\s+(?:-(?:(?![efmABCDd])[A-Za-z0-9])*q|--(?:quiet|silent)\b)' "$@"; }
  local own; own=$(grep -E '^  bare\(\) \{' "$src/tests/spike.sh") || true; eval "$own"   # the tree's own, as t_held's
  printf '%s\n' "x=\$(has registrations -q 'a') $p grep -c a" "console registrations $p grep -q 'gpioPortA'" "\"\$src/scripts/monitor-output\" f $p grep -qx TVIBURI-END" \
    "tr -d '\\r' <f $p grep -a -qx 'TVIBURI-GC'" "! starts $p grep -q /dev/null" "ls -l \"\$q/fd\" $p grep -qF held." "for p in a b; do echo miss; done $p grep -q miss" "console x $p grep -A1 -x M $p tail -n1 $p grep -qx V" \
    "console x $p grep -m 1 -q a" "console x $p grep --quiet a" "console x $p egrep -q a" "console x $p& grep -q a" "console x $p grep -e a -q" "console x $p grep '^Q a:' $p grep -q b" \
    "! raw $p grep -q ." "! grep -rIlE x d $p grep -v y $p grep -q ." "console x $p grep -A2 -x M $p sed -n 2p $p grep -qx V" "[ \$(console x $p grep -c a) = 1 ] && has x -q b" \
    "restarts $p grep -q a" "console x $p grep -c a $p grep -qx 3" "console x $p sort $p grep -q a" "console x $p tail -n +2 $p grep -q a" \
    "! grep -Irl x d $p grep -q ." "! grep -lr x d $p grep -q ." "! grep -R -l x d $p grep -q ." "console x $p grep -ec a $p grep -qx 3" \
    "console x $p grep -x 'a -q'" "console x $p grep -e -q" "console x $p grep --count a $p grep -qx 3" "console x $p grep -A1 x >&2 -q" \
    "console x $p grep \"a\\\"b\" -q" "console x $p grep -x \\\"a\\\" -q" >"$d/bare.sh"
  check "lint: no line in scripts/, tests/ or bench/ pipes a writer that can outlive the match into grep -q (has, or a captured variable)" \
    "bare '$src/scripts' '$src/tests' '$src/bench'; [ \$? = 1 ]"
  check "lintplant: the lint finds each bare form and spelling in its plant (six writers and five listings; -m 1, --quiet, egrep, |&, -e, a filter, sort, tail -n +2, -ec, a >&2 or an escaped quote before -q), and neither a captured read, a one-line stage, --count, a -q inside a pattern, nor restarts" \
    "[ -n \"\$own\" ] && [ \"\$(wc -l <<<\"\$own\")\" = 1 ] && [ \"\$(bare '$d/bare.sh' | cut -d: -f1 | paste -sd' ')\" = '2 3 4 5 6 7 9 10 11 12 13 14 15 16 21 22 23 24 25 26 30 31 32' ]"
}

t_reporters() { # TVI-WO-1324 (4), ruled 2026-12-29T02:05Z (a): a line beginning `FAIL ` or `ok  ` in a test's block is a check to
  # tests/mutants.sh, so only a reporter prints one: each print of either under tests/ is on tests/reporters.tsv (by path and
  # exact text, once per line that prints), and each entry there is still in its file. prints DIR LIST lists `new` prints and
  # `gone` entries. A print is a line with a print verb and a string literal (any Python prefix) that begins FAIL or ok, or
  # holds one after a \n; or a bare FAIL or ok word (a quoted word read whole) after echo or printf (#152's review, S1).
  prints() { grep -rnP --exclude='*.tsv' --exclude='*.md' '^(?:(?=.*(?<![\w-])(?:echo|printf|fprintf|print|eprint|println|eprintln|puts|fputs|write|writeln|write_all|Write|WriteLine)\b).*?(?<![\w\\])[bBfFrRuU]{0,2}["\x27](?:[^"\x27\n]*?\\n)?(?:FAIL|ok)[ "\x27,]|.*?(?<![\w-])(?:echo|printf)(?:\s+(?>[^\s|&;\x27"]|\x27[^\x27]*\x27|"(?:[^"\\]|\\.)*")+)*?\s+(?:FAIL|ok)(?=\s|$))' "$1/tests" | sed -E "s#^$1/([^:]*):[0-9]+:#\1\t#" | awk -F'\t' 'NR == FNR { if ($0 !~ /^#/) a[$0]++; next } { if (a[$0] > 0) a[$0]--; else print "new\t" $0 } END { for (k in a) if (a[k] > 0) print "gone\t" k }' "$2" -; }
  local own d=$work/reporters F=FAIL O='ok  ' l; own=$(grep -E '^  prints\(\) \{' "$src/tests/spike.sh") || true; eval "$own"   # the tree's own
  check "prints: every FAIL or ok print under tests/ is a reporter on tests/reporters.tsv, and every entry is still in its file" \
    "[ -n \"\$own\" ] && [ \"\$(wc -l <<<\"\$own\")\" = 1 ] && l=\$(prints '$src' '$src/tests/reporters.tsv') && [ -z \"\$l\" ]"
  # Plants: runner-class.sh's listed site, with its entry alone as the list; a helper's nineteen prints (Python, shell, C and
  # Rust, each quote, a Python prefix, a first argument or a later one, after a \n, a bare word) beside two greps that print nothing; a new print in that listed
  # file, and its listed line twice; an entry for a line no file holds.
  mkdir -p "$d/a/tests/1201" "$d/b/tests/1201" "$d/c/tests/1201" "$d/e/tests/1201"
  cp "$src/tests/1201/runner-class.sh" "$d/a/tests/1201/"; cp "$src/tests/1201/runner-class.sh" "$d/b/tests/1201/"
  grep -P '^tests/1201/runner-class\.sh\t' "$src/tests/reporters.tsv" >"$d/list" || true
  cat >"$d/b/tests/helper.py" <<EOF
    print("$F " + f)
    print('$O  %s' % f)
    print(f"$F {f}")
    print("$F", f)
    sys.stdout.write("$F x\n")
echo -e "$F x"
echo >&2 "$F x"
printf '%s\n' "$F x"
printf 'a\n$F b\n'
    print!("$F x");
    writeln!(o, "$F x");
echo "$O done"
echo $F x
printf '%s %s\n' $F "\$x"
    print(Rf"$F {f}")
    eprint!("$F x");
fprintf(stderr, "$F x\n");
fputs("$F x\n", stdout);
    o.write_all(b"$F x\n")?;
grep -q '^$F ' x
grep -qx '$F splitline labels' f
EOF
  { cat "$src/tests/1201/runner-class.sh"; grep -F "  echo \"$F planted-256-MiB:" "$src/tests/1201/runner-class.sh"; } >"$d/e/tests/1201/runner-class.sh"
  { cat "$src/tests/1201/runner-class.sh"; echo "  echo \"$F x\""; } >"$d/c/tests/1201/runner-class.sh"
  { cat "$d/list"; printf 'tests/x.sh\techo "%s y"\n' "$F"; } >"$d/gone.list"
  check "printplant: a listed site passes; a helper's nineteen prints (each form), a new print in a listed file, a listed line twice, and an entry for no line are each refused, by name" \
    "[ \"\$(wc -l <'$d/list')\" = 1 ] && l=\$(prints '$d/a' '$d/list') && [ -z \"\$l\" ] \
       && [ \"\$(prints '$d/b' '$d/list' | cut -f1,2 | sort | uniq -c | tr -s ' ' | paste -sd' ')\" = \"\$(printf ' 19 new\\ttests/helper.py')\" ] \
       && [ \"\$(prints '$d/e' '$d/list')\" = \"\$(printf 'new\\t%s' \"\$(cat '$d/list')\")\" ] \
       && [ \"\$(prints '$d/c' '$d/list')\" = \"\$(printf 'new\\ttests/1201/runner-class.sh\\t  echo \"%s x\"' \"\$F\")\" ] \
       && [ \"\$(prints '$d/a' '$d/gone.list')\" = \"\$(printf 'gone\\ttests/x.sh\\techo \"%s y\"' \"\$F\")\" ]"
}

t_witnessed() {
  # TVI-WO-1204 (6): tests/1301/witnessed.sh, which the budget job runs on each branch boot of the consumer's fixture, names the
  # instances, never counts them. Consoles in RUL-11's framing, made from this tree's own MANIFEST: one witness per instance
  # passes; one missing fails naming it; as many witnesses under other names fails; a planted restatement with no witness fails.
  pod witnessed "$src" -- sh -c '/repo/scripts/build-release >/dev/null'
  local m=$work/witnessed/release/MANIFEST d=$work/witnessed
  awk '$1 == "restate" || $1 == "retype" {printf "[00:00:00.000000000] [INFO] %s: {\"tviburi\":\"witness\",\"seq\":0}\n", $3}' "$m" >"$d/all.txt"
  grep -v '\] timer8: ' "$d/all.txt" >"$d/less.txt"
  sed 's/\] \([A-Za-z0-9_]*\): /] x\1: /' "$d/all.txt" >"$d/renamed.txt"
  { cat "$m"; echo 'restate Timers.STM32_Timer timer5 platforms/cpus/stm32h7.repl'; } >"$d/planted.MANIFEST"
  check "each: witnessed: a witness for each instance the MANIFEST restates or retypes passes; one missing (timer8), the same count under other names, or a planted restatement (timer5) with no witness each fails, naming what lacks one" \
    "[ \$rc = 0 ] && [ \$(wc -l <'$d/all.txt') -ge 30 ] && bash '$src/tests/1301/witnessed.sh' '$d/all.txt' '$m' >/dev/null \
     && ! bash '$src/tests/1301/witnessed.sh' '$d/less.txt' '$m' >'$d/less.out' && grep -q 'no witness for timer8 (of ' '$d/less.out' \
     && ! bash '$src/tests/1301/witnessed.sh' '$d/renamed.txt' '$m' >/dev/null \
     && ! bash '$src/tests/1301/witnessed.sh' '$d/all.txt' '$d/planted.MANIFEST' >'$d/planted.out' && grep -q 'no witness for timer5 (of ' '$d/planted.out'"
  # TVI-WO-1300d (Q4's subset contract): a run with the DMA unit left out. witnessed.sh given the restated instances and tviburi-check
  # given the same list agree (both pass); against every instance the MANIFEST puts under a guard, both fail.
  need_check
  local v="sha256:$(sha256sum <"$m" | cut -c1-64)" all sub i
  all=$(awk '$1 == "restate" || $1 == "retype" {print $3}' "$m" | sort -u | paste -sd' ' -)
  sub=$(printf '%s\n' $all | grep -vx 'dma[12]' | paste -sd' ' -)
  for i in $sub; do
    printf '[00:00:00.000000000] [INFO] %s: {"tviburi":"witness","seq":0,"guard":"G","model_version":"%s","mode":"enforcing"}\n' "$i" "$v"
    printf '[00:00:01.000000000] [INFO] %s: {"tviburi":"end","seq":1,"guard":"G","model_version":"%s"}\n' "$i" "$v"
  done >"$d/subset.txt"
  pod witnessed-agree "$src" -v "$work/check-build:/check:ro,Z" -v "$d:/d:ro,Z" -- sh -c "/check/debug/tviburi-check $v /d/subset.txt $sub >/dev/null; echo C1=\$?; /check/debug/tviburi-check $v /d/subset.txt $all >/dev/null; echo C2=\$?"
  check "subset: witnessed: on a subset run (the DMA unit left out), witnessed.sh given the restated instances and tviburi-check given the same list both pass; against every instance under a guard both fail (dma1 dma2 named)" \
    "bash '$src/tests/1301/witnessed.sh' '$d/subset.txt' '$m' $sub >/dev/null && ! bash '$src/tests/1301/witnessed.sh' '$d/subset.txt' '$m' >'$d/subset.out' \
     && grep -q 'no witness for dma1 dma2 (of ' '$d/subset.out' && grep -qx C1=0 '$work/witnessed-agree.stdout' && grep -qx C2=1 '$work/witnessed-agree.stdout' \
     && ! bash '$src/tests/1301/witnessed.sh' '$d/subset.txt' '$m' timer5 >/dev/null"
}

t_reproducible() {
  # Two release builds from one commit, in two checkouts with different mtimes and umasks: byte-identical.
  local t
  for t in r1:022:200001010000 r2:077:203012312359; do
    IFS=: read -r name mask stamp <<<"$t"
    mkdir "$work/$name.tree"
    (umask "$mask" && tar -C "$src" --exclude=.git -cf - . | tar -C "$work/$name.tree" -xf - -m --no-same-permissions)
    find "$work/$name.tree" -exec touch -h -t "$stamp" {} +
    pod "$name" "$work/$name.tree" -- /repo/scripts/build-release
  done
  check "two release builds, two checkouts (umask 022 and 077, mtimes 2000 and 2030): tarball, manifest, overlay, ledger identical" \
    "for f in tviburi-release.tar MANIFEST Tviburi.cs LEDGER.jsonl; do cmp -s '$work/r1/release/'\$f '$work/r2/release/'\$f || exit 1; done"
}

t_recorded() {
  # RUL-19, gate clause 7: a recorded run logs would-refuse records, goes on, and is never a pass.
  [ -d "$work/recorded.tree" ] || fixture recorded model/tviburi-nucleo-h753zi.repl "$spi1_mode" "${spi1_mode/enforcing/recorded}"
  run recorded modf "$work/recorded.tree"
  check "modf: modf, recorded: a recorded witness, would-refuse TVI-SPI-MODF predicted-fault first, the after-marker, an end; not a pass (1)" \
    "[ \$rc -eq 1 ] && grep -q 'after-marker=0xAF7E0002' '$work/recorded.stdout' && grep -qx 'CHECK FAIL' '$work/recorded.stdout' \
     && spi1_records recorded '(recs[0][\"tviburi\"] == \"witness\" and recs[0][\"mode\"] == \"recorded\" and recs[1][\"tviburi\"] == \"would-refuse\"
          and recs[1][\"rule\"] == \"TVI-SPI-MODF\" and recs[1][\"kind\"] == \"predicted-fault\" and recs[-1][\"tviburi\"] == \"end\"
          and not any(r[\"tviburi\"] == \"refusal\" for r in recs))'"
  need_check
  { echo 'include @/repo/scripts/prelude.resc'; plant_lines - 'sysbus WriteDoubleWord 0x580244F0 0x1000' 'sysbus WriteDoubleWord 0x4001300C 0x02000000' 'echo "READ-CFG2"' \
    'sysbus ReadDoubleWord 0x4001300C' 'sysbus WriteDoubleWord 0x40013020 0x41' 'sysbus WriteDoubleWord 0x40013000 0x400' \
    'echo "READ-SR"' 'sysbus ReadDoubleWord 0x40013014' 'echo "TVIBURI-END"' 'quit'; } >"$work/recorded-monitor.resc"
  renode_in recorded-monitor "$work/recorded.tree" /cases/r.resc -v "$work/recorded-monitor.resc:/cases/r.resc:ro,Z"
  local console; console=$("$src/scripts/monitor-output" "$work/recorded-monitor/renode.out")
  # SR: CSUSP with SPE = 0 (TVI-SPI-ORDER) goes on, so EOT is the suspend's, and the SR read refuses (TVI-SPI-READ);
  # recorded, it is served by the stock model, whose TXP is always 1, so it is not 0.
  # Every rule per access (model/Refusal.cs's contract; TVI-WO-1204 (3), ruled 12:21Z, which moved this check from "one record per
  # access"): the 32-bit TXDR write, with 8-bit frames, breaks two rules, TVI-SPI-WIDTH and TVI-SPI-ORDER, and records both.
  check "goes-on: recorded: refused accesses go on (CFG2's copy reads 0x02000000; the refused SR read is the stock value); every rule per access: the 32-bit TXDR write (8-bit frames) records TVI-SPI-WIDTH and TVI-SPI-ORDER" \
    "[ \"\$(grep -A1 -x READ-CFG2 <<<\"\$console\" | tail -n1)\" = 0x02000000 ] && grep -A1 -x READ-SR <<<\"\$console\" | tail -n1 | grep -qv '^0x00000000\$' \
     && spi1_records recorded-monitor '[(r[\"tviburi\"], r.get(\"rule\"), r.get(\"access\", {}).get(\"offset\")) for r in recs] == [(\"witness\", None, None), (\"would-refuse\", \"TVI-SPI-FIELD\", \"0xC\"), (\"would-refuse\", \"TVI-SPI-WIDTH\", \"0x20\"), (\"would-refuse\", \"TVI-SPI-ORDER\", \"0x20\"), (\"would-refuse\", \"TVI-SPI-ORDER\", \"0x0\"), (\"would-refuse\", \"TVI-SPI-READ\", \"0x14\"), (\"end\", None, None)]'"
  # Every rule inside the write chain too (model/Refusal.cs; TVI-WO-1204 adversarial pass): SPE set on the reset SPI, a slave with
  # SPI123SEL on pll1_q_ck and PLL1 off, breaks the enable's truth table (TVI-SPI-MODF) and has no kernel clock (TVI-SPI-KERNEL).
  { echo 'include @/repo/scripts/prelude.resc'; plant_lines - 'sysbus WriteDoubleWord 0x580244F0 0x1000' "${pins_spi1[@]}" 'sysbus WriteDoubleWord 0x40013000 0x1' 'echo "TVIBURI-END"' 'quit'; } \
    >"$work/recorded-write.resc"
  renode_in recorded-write "$work/recorded.tree" /cases/r.resc -v "$work/recorded-write.resc:/cases/r.resc:ro,Z"
  check "spe: recorded: SPE set on the reset SPI (a slave; no kernel clock) records TVI-SPI-MODF and TVI-SPI-KERNEL, both at that CR1 write" \
    "spi1_records recorded-write '[(r[\"tviburi\"], r.get(\"rule\"), r.get(\"access\", {}).get(\"offset\")) for r in recs] == [(\"witness\", None, None), (\"would-refuse\", \"TVI-SPI-MODF\", \"0x0\"), (\"would-refuse\", \"TVI-SPI-KERNEL\", \"0x0\"), (\"end\", None, None)]'"
}

# --- Adversarial (WO §5): a refusal or a missing witness that still passes; a firmware-written
# line taken as a record; a route around the guard. Each must not PASS.

t_adv-removed() {
  fixture rm-guard scripts/prelude.resc 'include @/out/release/Tviburi.cs' ''
  fixture rm-runtime model/Refusal.cs 'public sealed class Records' 'public sealed class RecordsGone'
  fixture renamed model/tviburi-nucleo-h753zi.repl 'Tviburi.GuardedSTM32H7_SPI' 'Tviburi.Missing'
  fixture no-overlay model/tviburi-nucleo-h753zi.repl "$guarded_spi1" ''
  local f
  for f in rm-guard rm-runtime renamed no-overlay; do
    run "adv-$f" modeled "$work/$f.tree"
    check "$f: guard removed ($f): the modeled path does not PASS (1)" '[ $rc -eq 1 ]'
  done
}

t_adv-extra-arg() {
  pod adv-extra-arg "$src" -- /repo/scripts/tviburi-spike modf --no-refuse
  check "an extra runner argument fails (1)" '[ $rc -eq 1 ]'
}

t_adv-bad-variant() {
  pod adv-bad-variant "$src" -- /repo/scripts/tviburi-spike "modf cfg2first"
  check "a variant that names no firmware path fails (1)" '[ $rc -eq 1 ]'
}

t_adv-hook() {
  fixture hook scripts/prelude.resc "$prelude_line" "$prelude_line
sysbus SetHookBeforePeripheralWrite spi1 \"value = value | 0x100\""
  run adv-hook modf "$work/hook.tree"
  # The hook ORs 0x100 into every spi1 write; in CFG2 that is a reserved bit, so the first refusal is the
  # allow-list's, at the CFG2 write, carrying the hooked value.
  check "a monitor write hook on spi1 is installed (it changed the value) and does not displace the guard: REFUSED (3)" \
    "[ \$rc -eq 3 ] && records '$work/adv-hook.stdout' 'recs[0][\"rule\"] == \"TVI-SPI-FIELD\" and recs[0][\"access\"][\"value\"] == \"0x4400100\"'"
}

t_adv-loglevel() {
  fixture loglevel-after scripts/prelude.resc "$prelude_line" "$prelude_line
logLevel 3"
  run adv-loglevel-modf modf "$work/loglevel-after.tree"
  check "after-refusal: logLevel 3 after load cannot hide a refusal (Error): REFUSED (3)" '[ $rc -eq 3 ]'
  run adv-loglevel-modeled modeled "$work/loglevel-after.tree"
  check "after-end: logLevel 3 after load hides the end record: the modeled path does not PASS (1)" '[ $rc -eq 1 ]'
  fixture loglevel-before scripts/prelude.resc 'emulation SetSeed 1' 'logLevel 3
emulation SetSeed 1'
  run adv-loglevel-before modeled "$work/loglevel-before.tree"
  check "before-witness: logLevel 3 before load hides the witness: the modeled path does not PASS (1)" \
    "[ \$rc -eq 1 ] && grep -q '^PROBLEM spi1: no load witness' '$work/adv-loglevel-before.stdout'"
}

t_adv-spray() {
  run adv-spray spray
  check "reach: record bytes written to SPI1 reach the log under spi1 (the test is not vacuous)" \
    "grep -q 'spi1: \[cpu: 0x[0-9A-F]*\] WriteUInt32 to 0x18 (InterruptStatusFlagsClear), value 0x7674227B' '$work/adv-spray/renode-log.txt'"
  check "none: ...and none is taken as a record: the modeled path PASSes (0) with no PROBLEM" \
    "[ \$rc -eq 0 ] && ! grep -q '^PROBLEM' '$work/adv-spray.stdout'"
}

t_adv-version() {
  [ -d "$work/modeled" ] || run modeled modeled
  need_check
  pod adv-version "$src" -v "$work/check-build:/check:ro,Z" -v "$work/modeled:/run:ro,Z" -- sh -c '
    v=sha256:$(sha256sum </run/release/MANIFEST | cut -c1-64); w=sha256:$(printf %064d 0)
    /check/debug/tviburi-check "$v" /run/renode-log.txt $(/repo/scripts/guards) >/dev/null; echo right=$?
    /check/debug/tviburi-check "$w" /run/renode-log.txt $(/repo/scripts/guards) >/dev/null; echo wrong=$?
    /check/debug/tviburi-check /run/renode-log.txt $(/repo/scripts/guards) >/dev/null; echo none=$?
    /check/debug/tviburi-check "$v" /run/renode-log.txt spi2 >/run-unnamed.txt; echo unnamed=$?; grep -c "not named" /run-unnamed.txt'
  check "version: the check passes the modeled run only with its expected version: wrong (1) and none (1) fail (gate clause 7)" \
    "grep -qx right=0 '$work/adv-version.stdout' && grep -qx wrong=1 '$work/adv-version.stdout' && grep -qx none=1 '$work/adv-version.stdout'"
  check "unnamed: spi1's records, with spi2 named instead, are records from an unnamed source: FAIL (1)" \
    "grep -qx unnamed=1 '$work/adv-version.stdout' && grep -qxE '[1-9][0-9]*' '$work/adv-version.stdout'"
}

t_adv-recorded() {
  [ -d "$work/recorded.tree" ] || fixture recorded model/tviburi-nucleo-h753zi.repl "$spi1_mode" "${spi1_mode/enforcing/recorded}"
  run adv-recorded modeled "$work/recorded.tree"
  check "a recorded-mode witness is never a pass: the modeled path FAILs (1) (gate clause 7; RUL-19)" \
    "[ \$rc -eq 1 ] && grep -q '^PROBLEM .*not in enforcing mode' '$work/adv-recorded.stdout'"
}

t_adv-noend() {
  # The script quits cleanly without its end marker: Renode disposes (an end record), so the check
  # passes, and only the runner's own end-of-script evidence can fail the run.
  fixture noend scripts/tviburi-spike 'echo "TVIBURI-END"
quit' 'quit'
  run adv-noend modeled "$work/noend.tree"
  check "ends-early: a script that ends before its end marker (Renode disposes cleanly) does not PASS (1)" \
    "[ \$rc -eq 1 ] && grep -qx 'CHECK PASS' '$work/adv-noend.stdout'"
  # A monitor error stops the script; Renode then exits on EOF, sometimes before it disposes (measured,
  # TVI-WO-0100b FEEDBACK), so the check may pass or fail; the run must not PASS either way.
  fixture noend-error scripts/tviburi-spike 'echo "TVIBURI-END"
quit' 'no_such_monitor_command
echo "TVIBURI-END"
quit'
  run adv-noend-error modeled "$work/noend-error.tree"
  check "monitor-error: a script stopped by a monitor error does not PASS (1)" '[ $rc -eq 1 ]'
}

t_adv-noname() {
  # RUL-10 (c): no model, script or test reads an environment variable, a path or the assembly's location as the
  # model's identity. The only TVIBURI_ name left is in the tests that set it to show it is ignored.
  check "env: no Environment, Assembly.Location or TVIBURI_MODEL_DIR in model/ or scripts/" \
    "! grep -rnE 'Environment\\.|Assembly\\.Location|GetExecutingAssembly|TVIBURI_MODEL_DIR' '$src/model' '$src/scripts'"
  check "runner: the runner's only identity input is the release it builds (no model-version script)" "[ ! -e '$src/tests/model-version' ]"
}

t_adv-bench() {
  # TVI-WO-1309 S7 (Q5, ruled 2026-12-02T11:57Z; the audit's F9): the release refuses a predicted-fault rule with no bench row
  # (a misspelt table entry among them), a guard with no PredictedFaults table or an entry not in quotes, and a malformed (sha,
  # date, board, read-back) or refuted result, never a row with no result; a
  # well-formed confirming result builds. And a rule refused as predicted-fault that its guard does not declare is refused
  # unmodeled, saying so (Records): SPI's table without TVI-SPI-CFG2-SPE, on the conditions.
  local tail=$'(HSION)\t-\t-\t-\t-\tunrun' sha=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
  fixture bench-norow model/bench-checks.tsv "$(grep -P '^Tviburi.GuardedSTM32DMA\tD3\t' "$src/model/bench-checks.tsv")"$'\n' ''
  fixture bench-table model/GuardedSTM32H7_SPI.cs '"TVI-SPI-ENABLE", "TVI-SPI-KERNEL" }' '"TVI-SPI-ENABLE", "TVI-SPI-KERNAL" }'
  fixture bench-unrun model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t-\t-\t-\tunrun'
  fixture bench-malformed model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t2026-12-24\tnot-a-sha\tDIVM2 reads 32\tconfirms'
  fixture bench-date model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t24-12-2026\t'$sha$'\tDIVM2 reads 32\tconfirms'
  fixture bench-noboard model/bench-checks.tsv "$tail" $'(HSION)\t-\t2026-12-24\t'$sha$'\tDIVM2 reads 32\tconfirms'
  fixture bench-noread model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t2026-12-24\t'$sha$'\t-\tconfirms'
  fixture bench-nodecl model/GuardedSTM32H7_SPI.cs 'string[] PredictedFaults = {' 'string[] PredictedFaultz = {'
  fixture bench-unquoted model/GuardedSTM32H7_SPI.cs '"TVI-SPI-ENABLE", "TVI-SPI-KERNEL" }' '"TVI-SPI-ENABLE", TVI-SPI-KERNEL }'
  fixture bench-refutes model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t2026-12-24\t'$sha$'\tDIVM2 reads 16\trefutes'
  fixture bench-confirms model/bench-checks.tsv "$tail" $'(HSION)\tNUCLEO-H753ZI\t2026-12-24\t'$sha$'\tDIVM2 reads 32\tconfirms'
  local f why
  for f in bench-norow:'with no row in model/bench-checks.tsv (RUL-18): Tviburi.GuardedSTM32DMA TVI-DMA-ROUTE$' \
      bench-table:'with no row in model/bench-checks.tsv (RUL-18): Tviburi.GuardedSTM32H7_SPI TVI-SPI-KERNAL$' \
      bench-nodecl:'GuardedSTM32H7_SPI.cs: declares .* 0 times, not once' bench-unquoted:'PredictedFaults holds TVI-SPI-KERNEL, not a rule' \
      bench-unrun:'R15: not a result' bench-malformed:'R15: not a result' bench-date:'R15: not a result' bench-noboard:'R15: not a result' \
      bench-noread:'R15: not a result' bench-refutes:'R15: refuted on silicon'; do
    why=${f#*:}; f=${f%%:*}
    pod "$f" "$work/$f.tree" -- /repo/scripts/build-release
    check "$f: the release refuses ($f): $why" "[ \$rc -ne 0 ] && grep -q 'REFUSED: .*$why' '$work/$f.stdout' && [ ! -e '$work/$f/release/MANIFEST' ]"
  done
  pod bench-confirms "$work/bench-confirms.tree" -- /repo/scripts/build-release
  check "bench-confirms: a row with a board, a date, a firmware sha256, a read-back and confirms builds, and its ledger row carries the five" \
    "[ \$rc = 0 ] && python3 -I -c 'import json, sys; r = [json.loads(l) for l in open(sys.argv[1])][1:]; b = [x for x in r if x[\"row\"] == \"bench\" and x[\"field\"] == \"R15\"]; sys.exit(0 if len(b) == 1 and (b[0][\"board\"], b[0][\"date\"], b[0][\"firmware_sha256\"], b[0][\"read_back\"], b[0][\"verdict\"]) == (\"NUCLEO-H753ZI\", \"2026-12-24\", \"$sha\", \"DIVM2 reads 32\", \"confirms\") and \"result\" not in b[0] else 1)' '$work/bench-confirms/release/LEDGER.jsonl'"
  need_check
  fixture bench-undeclared model/GuardedSTM32H7_SPI.cs '"TVI-SPI-IOLOCK", "TVI-SPI-CFG2-SPE", ' '"TVI-SPI-IOLOCK", '
  renode_in bench-undeclared "$work/bench-undeclared.tree" /repo/tests/conditions.resc
  check "bench-undeclared: with TVI-SPI-CFG2-SPE left out of SPI's table, its refusal is unmodeled and says why; MODF and IOLOCK stay predicted-fault" \
    "records '$work/bench-undeclared.stdout' '(lambda c, k: bool(c) and all(r[\"kind\"] == \"unmodeled\" and r[\"condition\"].endswith(\"(predicted-fault, but GuardedSTM32H7_SPI does not declare it: no bench row, so unmodeled)\") for r in c)
  and (\"TVI-SPI-MODF\", \"predicted-fault\") in k and (\"TVI-SPI-IOLOCK\", \"predicted-fault\") in k)([r for r in recs if r[\"rule\"] == \"TVI-SPI-CFG2-SPE\"], {(r[\"rule\"], r[\"kind\"]) for r in recs})'"
}

t_adv-release() {
  # The release refuses, by name, what it would otherwise miss or misread (WO §5: a release that differs from what
  # compiled; a ledger that lies). Each tree is the source with one change; none may build.
  mk() { mkdir "$work/$1.tree"; tar -C "$src" --exclude=.git -cf - . | tar -C "$work/$1.tree" -xf -; }
  mk rel-symlink; ln -s GuardedSTM32H7_SPI.cs "$work/rel-symlink.tree/model/Linked.cs"
  mk rel-subdir; mkdir "$work/rel-subdir.tree/model/more"; cp "$src/model/Refusal.cs" "$work/rel-subdir.tree/model/more/"
  mk rel-case; printf 'namespace X { }\n' >"$work/rel-case.tree/model/Extra.CS"
  fixture rel-alias model/Refusal.cs 'using System.Text;' 'using Text = System.Text;'
  fixture rel-late model/Refusal.cs 'namespace Antmicro.Renode.Peripherals.Tviburi
{' 'namespace Antmicro.Renode.Peripherals.Tviburi
{
    using System.Linq;'
  fixture rel-row model/GuardedSTM32H7_SPI.cs '            R("SPI_CR1", 0x00, "§50.11.1", "HDDIR", 11, 11, Zero, Tag, "0", 2215),
' ''
  fixture rel-class model/GuardedSTM32H7_SPI.cs '"SSOM", 30, 30, Zero, Tag,' '"SSOM", 30, 30, Zero, "modelled",'
  fixture rel-form model/GuardedSTM32H7_SPI.cs '"MSSI", 3, 0, Zero, Tag, "0000 (no delay)", 2222),' '"MSSI", 3, 0, Zero, Tag, "0000 (no delay)", 2222), // a comment'
  fixture rel-pin tools/tviburi-release/pins.tsv 'b85cb4af7a7e' 'b85cb4af7a7f'
  fixture rel-renode tools/tviburi-release/pins.tsv '5734eb0cd95a' '5734eb0cd95b'
  fixture rel-infra tools/tviburi-release/pins.tsv 'ddb19d7bf722' 'ddb19d7bf723'
  fixture rel-template tools/tviburi-release/TviburiRelease.cs.template 'public static readonly string' 'public const string'
  fixture rel-bench model/bench-checks.tsv 'Tviburi.GuardedSTM32H7_SPI	B4' 'Tviburi.GuardedSTM32H7_TIM	B4'
  # TVI-WO-1309 S6a: an audited row allowing more than TVI-WO-1206 read it for; a computed row naming no rule; a row's read set
  # deleted (the count of rows with none is pinned); a read value wider than its field
  fixture rel-wider model/GuardedSTM32H7_SPI.cs '"TSIZE", 15, 0, new uint[] { 0, 2, 4, 7 },' '"TSIZE", 15, 0, Any,'
  fixture rel-computed model/GuardedSTM32H7_RCC.cs ', "GuardedSTM32_Timer"),' ', "GuardedSTM32_Tim"),'
  fixture rel-readfor model/GuardedSTM32F7_I2C.cs 'read for 0x0,0x1,0x2 (the field' 'read 0x0,0x1,0x2 (the field'
  fixture rel-fit model/GuardedSTM32F7_I2C.cs 'read for 0x0,0x1,0x2 (the field' 'read for 0x0,0x1,0x2,0x4 (the field'
  local f why
  for f in rel-symlink:'not a regular file' rel-subdir:'not a regular file' rel-case:'another case' rel-alias:'alias' \
      rel-late:'after a declaration' rel-row:'in no row' rel-class:'a stop' rel-form:'not one' rel-pin:'not the pinned' \
      rel-renode:'Renode.dll is sha256 5734eb0cd95a[0-9a-f]*, not the pinned 5734eb0cd95b' rel-infra:'Infrastructure.dll is sha256 ddb19d7bf722[0-9a-f]*, not the pinned ddb19d7bf723' \
      rel-template:'exactly once' rel-bench:'not a guard' rel-wider:'SPI_CR2.TSIZE: allows any value, wider than it was read for' \
      rel-computed:'TIM8EN is computed by .GuardedSTM32_Tim., neither a rule of this file nor a guard' \
      rel-readfor:'236 audited rows name no read set, not 235' rel-fit:'I2C_ICR.Res2_1: read for 0x4, which does not fit bits 2:1'; do
    why=${f#*:}; f=${f%%:*}
    pod "$f" "$work/$f.tree" -- /repo/scripts/build-release
    check "$f: the release refuses ($f): $why" "[ \$rc -ne 0 ] && grep -q 'REFUSED: .*$why' '$work/$f.stdout' && [ ! -e '$work/$f/release/MANIFEST' ]"
  done
  fixture rel-build tools/tviburi-release/pins.tsv 'aet1605' 'aet1606'
  run adv-rel-build modeled "$work/rel-build.tree"
  check "other-build: a release naming another Renode build than the image's does not run: FAIL (1)" \
    "[ \$rc -eq 1 ] && grep -q 'VERDICT FAIL (Renode is not the build the release names' '$work/adv-rel-build.stdout'"
}

t_adv-cache() {
  # RUL-10 (g): with the compiler cache ON (the consumer keeps it off), a second boot of a changed release must
  # not report the first release's constant: it reports its own, or it fails closed with no witness.
  [ -d "$work/id-records.tree" ] || fixture id-records model/Refusal.cs '// Tviburi records runtime' '// Tviburi records runtime.'
  need_check
  pod adv-cache "$src" -v "$work/check-build:/check:ro,Z" -v "$work/id-records.tree:/repo2:ro,Z" -- sh -c '
    a=$(/repo/scripts/build-release /repo /out/a) && b=$(/repo/scripts/build-release /repo2 /out/b) || exit 9
    mkdir -p /out/home/.config/renode
    printf "[general]\ncompiler-cache-enabled = True\n" >/out/home/.config/renode/config
    for r in a b; do
      rm -rf /out/release; cp -r /out/$r /out/release
      printf "include @/repo/scripts/prelude.resc\nquit\n" >/out/boot.resc
      HOME=/out/home renode --disable-gui --console --plain /out/boot.resc <"$(/repo/scripts/renode-held --fifo /tmp)" >/out/$r.out 2>&1; echo boot-$r=$?
      mv /out/renode-log.txt /out/$r-log.txt
    done
    echo a=$a; echo b=$b; echo cached=$(find /out/home/.config/renode/compiler-cache -type f | wc -l)'
  check "own-hash: cache on, second boot of a changed release: its witness reports its own hash, or there is no witness" \
    "b=\$(sed -n 's/^b=//p' '$work/adv-cache.stdout'); a=\$(sed -n 's/^a=//p' '$work/adv-cache.stdout'); [ -n \"\$b\" ] && [ \"\$a\" != \"\$b\" ] \
     && grep -q \"spi1: {.tviburi.:.witness.*\$a\" '$work/adv-cache/a-log.txt' && grep -qE '^cached=[1-9]' '$work/adv-cache.stdout' \
     && ! grep -q \"spi1: {.tviburi.:.witness.*\$a\" '$work/adv-cache/b-log.txt'"
  # Measured, and stronger than fail-closed: one file means a new constant is a new compilation unit, so the
  # cache holds nothing to reuse, and the second boot reports its own release.
  check "reports: ...and it in fact reports its own release" "grep -q \"spi1: {.tviburi.:.witness.*\$(sed -n 's/^b=//p' '$work/adv-cache.stdout')\" '$work/adv-cache/b-log.txt'"
}

t_sub() { # t_sub <suite> <test> <case>: one case of a guard's suite (tests/13xx/<guard>.sh) on this source, its ok and FAIL lines
  # counted here. It passes only with at least one ok and no FAIL (TVI-WO-1312 F24); an exit or a run with no check line is a FAIL
  # of its own, "no verdict", which names no check, so tests/mutants.sh never counts it as a kill.
  local out rc=0 f n
  out=$(TVIBURI_TESTS="$3" TVIBURI_SCRATCH="$work" "$src/$1" "$src" 2>&1) || rc=$?
  printf '%s\n' "$out" >"$work/$2.sub.txt"   # all of it, for tests/mutants.sh's BROKEN (a Python SyntaxError: TVI-WO-1312 F28)
  labels=("$2")                               # its checks are counted here, not by check(): labelled() asks only that one ran
  grep -E '^(ok|FAIL) ' <<<"$out" || true
  f=$(grep -c '^FAIL ' <<<"$out" || true) n=$(grep -c '^ok ' <<<"$out" || true)
  if [ "$f" -eq 0 ] && { [ "$rc" -ne 0 ] || [ "$n" -eq 0 ]; }; then
    echo "FAIL $2: no verdict ($1 exited $rc with $n ok and no FAIL)"; f=1
  fi
  fails=$((fails + f))
}

for t in ${TVIBURI_TESTS:-acceptance}; do
  case "$t" in
    acceptance) sel=$ACCEPTANCE ;;
    adversarial) sel=$ADVERSARIAL ;;
    all) sel=$ALL ;;
    *) case " $ALL " in *" $t "*) sel=$t ;; *) echo "unknown test: $t" >&2; exit 2 ;; esac ;;
  esac
  for u in $sel; do labels=(); "t_$u"; labelled "$u"; echo "RAN $u"; done
done

echo "outputs: $work"
[ $fails -eq 0 ] && echo "ALL PASS" || { echo "$fails FAILED"; exit 1; }
