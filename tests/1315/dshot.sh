#!/usr/bin/env bash
# tests/1315/dshot.sh [SRC] — TVI-WO-1315's acceptance cases: a timer raises its update DMA request, and DMA moves data only on it
# (DShot's DMAR burst), run on the host as tests/1311/enable.sh is: each case one container in the pinned tools image (tests/spike.sh's
# IMAGE), no network, the source read-only. SRC defaults to a `git archive HEAD` export. tests/spike.sh runs each case as dshot-<case>
# in its acceptance group.
#   TVIBURI_TESTS="burst ..."  run only these cases.
#   TVIBURI_CI=1               plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed. The board as it is, with the consumer's request lines (`UpdateDmaRequest ->
# dmamux1@15` and `@51`, as the consumer's platform declares them) on the guards. Pages: RM0433 Rev 9 §15.3.4 p641 (a request is
# held until the DMA's access acknowledges it), §15.3.8 p644, §38.3.28 p1585-1586 (DMA burst mode), §38.4.21-22 p1615-1616.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="burst elf ug hole inflight partial ndt fifo notimer m2m chxn offstate"
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/dshot.XXXXXX")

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

# The board, with the timers' update requests on DMAMUX1's inputs 15 and 51 (Table 124 p697), as the consumer wires them.
wires='$a\
tviburiTimer1:\
    UpdateDmaRequest -> tviburiDmamux1@15\
tviburiTimer8:\
    UpdateDmaRequest -> tviburiDmamux1@51'

run_case() { # run_case <name> <firmware or -> <monitor lines...>: with firmware, firmware/<firmware>.rs is built and planted
  local name=$1 fw=$2; shift 2
  mkdir -p "$work/$name"
  sed -e 's#^using "\./#using "/repo/model/#' -e "${WIRES-$wires}" "$src/model/tviburi-nucleo-h753zi.repl" > "$work/$name/platform.repl"
  { sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    if [ "$fw" = - ]; then echo "include @/repo/tests/1309/supply.resc"; else echo "sysbus LoadELF @/out/fw.elf"; echo "cpu VectorTableOffset 0x08000000"; fi
    printf '%s\n' "$@"; echo 'echo "TVIBURI-END"'; echo "quit"; } > "$work/$name/run.resc"
  rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    if [ "$1" != - ]; then
      rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 \
        -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf "/repo/firmware/$1.rs" || exit 91
    fi
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards)
  ' _ "$fw" </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "--- $name: exit $rc"; grep -E '^(CHECK|PROBLEM)' "$work/$name.stdout" || true
}

readout() { "$src/scripts/monitor-output" "$work/$1/renode.out" | grep -A1 -x "R-$2" | tail -n1; }
is() { local v; v=$(readout "$1" "$2"); [ -n "$v" ] && [ $((v)) = $(($3)) ]; }   # is <name> <label> <value>
passed() { [ "$rc" = 0 ] && grep -qx 'CHECK PASS' "$work/$1.stdout" && "$src/scripts/monitor-output" "$work/$1/renode.out" | grep -qx TVIBURI-END; }
records() { # records <name> <python expr over recs, every record of the run's log, and bad, its refusals and would-refuses>
  python3 -I -c '
import json, sys
recs = [json.loads(l[l.index("{\"tviburi\""):]) for l in open(sys.argv[1]) if "{\"tviburi\"" in l]
bad = [r for r in recs if r["tviburi"] in ("refusal", "would-refuse")]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$work/$1/renode-log.txt" "$2"
}
w() { echo "sysbus WriteDoubleWord $1 $2"; }
r() { echo "echo \"R-$1\""; echo "sysbus ReadDoubleWord $2"; }

# DMA2 stream 3 (DMAMUX1 channel 11) and TIM1, at RM0433 Rev 9's addresses (Table 8 p134-135; DMA §15.5.11 Table 117 p668; TIM1
# §38.4.32 Table 338 p1628).
S3CR=0x40020458 S3NDTR=0x4002045C S3PAR=0x40020460 S3M0AR=0x40020464 S3FCR=0x4002046C DMA2LISR=0x40020400 C11CR=0x4002082C
TIM1=0x40010000
clocks=("$(w 0x580244F0 0x3)" "$(w 0x580244D8 0x3)")   # TIM1EN, TIM8EN (p470); DMA1EN, DMA2EN (p450)
buffer=("$(w 0x24000000 0x11)" "$(w 0x24000004 0x12)" "$(w 0x24000008 0x13)" "$(w 0x2400000C 0x14)"
        "$(w 0x24000010 0x21)" "$(w 0x24000014 0x22)" "$(w 0x24000018 0x23)" "$(w 0x2400001C 0x24)")
# TIM1 at PSC 0, ARR 99, DBA = CCR1 (13), DBL = 3 (four transfers), UDE, counting: its request is held from its first update.
timer=("$(w $((TIM1 + 0x28)) 0)" "$(w $((TIM1 + 0x2C)) 99)" "$(w $((TIM1 + 0x48)) 0x30D)" "$(w $((TIM1 + 0x0C)) 0x100)" "$(w $TIM1 0x1)")
# The stream as ArduPilot's send_pulses_DMAR sets it: request 15, PAR = TIM1_DMAR, FIFO with FTH full, word to word, MINC, M2P.
stream=("$(w $C11CR 15)" "$(w $S3PAR 0x4001004C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 8)" "$(w $S3FCR 0x7)")
# DMA2 stream 4 (DMAMUX1 channel 12) on TIM8 (0x40010400).
S4CR=0x40020470 S4NDTR=0x40020474 S4PAR=0x40020478 S4M0AR=0x4002047C S4FCR=0x40020484 C12CR=0x40020830 TIM8=0x40010400
ccrs() { r "$1-CCR1" $((TIM1 + 0x34)); r "$1-CCR2" $((TIM1 + 0x38)); r "$1-CCR3" $((TIM1 + 0x3C)); r "$1-CCR4" $((TIM1 + 0x40)); r "$1-NDTR" $S3NDTR; }

for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
    burst)
      # The request is held from the timer's first update event (p641), so the stream's EN serves one burst at once; the next update
      # event serves the second, which takes NDT to 0: TCIF3 (LISR bit 27, p659) and EN cleared (p654). Between them CR is written
      # again unchanged, EN = 1, as ChibiOS's read-modify-writes do: it moves nothing (the stock model would move the rest at once).
      run_case burst - "${clocks[@]}" "${buffer[@]}" "${timer[@]}" 'emulation RunFor "0.00001"' "${stream[@]}" "$(w $S3CR 0x5441)" \
        "$(ccrs EN)" "$(w $S3CR 0x5441)" 'emulation RunFor "0.00001"' "$(ccrs NEXT)" "$(r CR $S3CR)" "$(r LISR $DMA2LISR)" "$(r DIER $((TIM1 + 0x0C)))"
      check "burst-en: a held TIM1_UP is served at EN, one DBL + 1 burst into CCR1-CCR4 from DBA (p641, p1585-1586, p1616)" \
        'passed burst && is burst EN-CCR1 0x11 && is burst EN-CCR2 0x12 && is burst EN-CCR3 0x13 && is burst EN-CCR4 0x14 && is burst EN-NDTR 4'
      check "burst-next: the next update event serves the next burst, NDT reaches 0, TCIF3 is set and EN cleared (p654, p659)" \
        'passed burst && is burst NEXT-CCR1 0x21 && is burst NEXT-CCR4 0x24 && is burst NEXT-NDTR 0 && [ $(( $(readout burst CR) & 1 )) = 0 ] && [ $(( $(readout burst LISR) >> 27 & 1 )) = 1 ]'
      check "burst-dier: DIER reads UDE back, 0x100, kept by the guard (the stock model drops it, p1594)" 'passed burst && is burst DIER 0x100' ;;
    elf)
      # The planted ELF (firmware/dshot.rs): three frames, NDT 12, on a request held before EN. Each change of NDT the firmware
      # polls is one burst of DBL + 1 = 4; TIM1's CCR1-CCR4 end holding the last frame.
      run_case elf dshot 'emulation RunFor "0.05"' "$(r AFTER 0x20000104)" "$(r STEPS 0x20000108)" \
        "$(r END 0x2000010C)" "$(ccrs LAST)"
      check "elf-steps: the planted ELF's three frames move as three bursts of four, the first at EN on the held request, none other (p641, p1585-1586)" \
        'passed elf && is elf AFTER 0xAF7E0002 && is elf STEPS 0x80003 && is elf END 0'
      check "elf-ccrs: CCR1-CCR4 end holding the last frame, 0x31-0x34, written in DBA order (p1616)" \
        'passed elf && is elf LAST-CCR1 0x31 && is elf LAST-CCR2 0x32 && is elf LAST-CCR3 0x33 && is elf LAST-CCR4 0x34' ;;
    ug)
      # UG is an update event (p1599): with URS = 0 it raises TIM1's request with the counter stopped, and EN serves one burst;
      # TIM8 with URS = 1 raises none (only an overflow does, p1599), so its stream on request 51 (TIM8_UP) moves nothing; nor
      # does a UG with URS = 0 and UDE = 0 (p1594); with UDE = 1 one burst moves.
      t8=("$(w $((TIM8 + 0x48)) 0x30D)" "$(w $((TIM8 + 0x0C)) 0x100)" "$(w $TIM8 0x4)" "$(w $((TIM8 + 0x14)) 0x1)")
      s4=("$(w $C12CR 51)" "$(w $S4PAR 0x4001044C)" "$(w $S4M0AR 0x24000000)" "$(w $S4NDTR 8)" "$(w $S4FCR 0x7)" "$(w $S4CR 0x5041)")
      run_case ug - "${clocks[@]}" "${buffer[@]}" "$(w $((TIM1 + 0x48)) 0x30D)" "$(w $((TIM1 + 0x0C)) 0x100)" "$(w $((TIM1 + 0x14)) 0x1)" \
        "${stream[@]}" "$(w $S3CR 0x5441)" "$(ccrs UG)" "${t8[@]}" "${s4[@]}" "$(r T8 $S4NDTR)" \
        "$(w $TIM8 0)" "$(w $((TIM8 + 0x0C)) 0)" "$(w $((TIM8 + 0x14)) 0x1)" "$(r T8U $S4NDTR)" \
        "$(w $((TIM8 + 0x0C)) 0x100)" "$(w $((TIM8 + 0x14)) 0x1)" "$(r T8M $S4NDTR)" "$(r T8C1 $((TIM8 + 0x34)))" "$(r T8C4 $((TIM8 + 0x40)))"
      check "ug-tim1: UG with URS = 0 raises TIM1_UP with the counter stopped, and EN serves one burst (p1599, p641)" \
        'passed ug && is ug UG-CCR1 0x11 && is ug UG-CCR4 0x14 && is ug UG-NDTR 4'
      check "ug-tim8: on TIM8 with URS = 1, UG raises no request, so the stream on request 51 (TIM8_UP) moves nothing (p1599)" 'passed ug && is ug T8 8'
      check "ug-ude: then with URS = 0 but UDE = 0, UG raises no request either, and the stream still holds NDT 8 (p1594)" 'passed ug && is ug T8U 8'
      check "ug-tim8m: then with UDE = 1, UG raises TIM8_UP and one burst of the fixed source's item (MINC = 0) reaches TIM8's CCR1-CCR4 (p1594, p1616)" \
        'passed ug && is ug T8M 4 && is ug T8C1 0x11 && is ug T8C4 0x11'
      check "ug-minc: the paced stream with MINC = 0 records no MINC path: the guard moves it item by item, as silicon does (§15.3.8 p644)" \
        'passed ug && records ug "not [r for r in recs if r[\"tviburi\"] == \"acknowledged\" and r[\"field\"].endswith(\".MINC\")]"' ;;
    hole)
      # By the DMA's own access, on a request held (UG), a stream of one item: with DBA = 18, which names DCR itself (offset 0x48),
      # the burst's transfer refuses TVI-TIM-DMAR, unmodeled, and DCR keeps its value; then with DBA = 13 (CCR1) a half-word stream
      # (PSIZE = MSIZE = 01) makes a 16-bit DMA access to DMAR, which refuses the same.
      run_case hole - "${clocks[@]}" "${buffer[@]}" "$(w $((TIM1 + 0x48)) 0x12)" "$(w $((TIM1 + 0x0C)) 0x100)" "$(w $((TIM1 + 0x14)) 0x1)" \
        "$(w $C11CR 15)" "$(w $S3PAR 0x4001004C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 1)" "$(w $S3FCR 0x7)" "$(w $S3CR 0x5441)" "$(r DCR $((TIM1 + 0x48)))" \
        "$(w $((TIM1 + 0x48)) 0xD)" "$(w $((TIM1 + 0x14)) 0x1)" "$(w $S3NDTR 1)" "$(w $S3CR 0x2C41)"
      check "hole: a burst transfer reaching DCR (DBA = 18) refuses TVI-TIM-DMAR, unmodeled, and DCR keeps 0x12 (p1615, p1628)" \
        '[ $rc = 3 ] && records hole "len(bad) == 2 and bad[0][\"rule\"] == \"TVI-TIM-DMAR\" and bad[0][\"kind\"] == \"unmodeled\" and \", to offset 0x48\" in bad[0][\"bit\"]" && is hole DCR 0x12'
      check "hole-width: a 16-bit DMA access to DMAR (PSIZE = MSIZE = half-word) refuses TVI-TIM-DMAR, unmodeled (p1616: DMAR is 32 bits)" \
        '[ $rc = 3 ] && records hole "len(bad) == 2 and bad[1][\"rule\"] == \"TVI-TIM-DMAR\" and bad[1][\"kind\"] == \"unmodeled\" and \"16-bit\" in bad[1][\"bit\"]"' ;;
    inflight)
      # Writes to DMAR that are not a paced stream's access refuse TVI-TIM-DMAR, unmodeled, each named by its state: with UDE = 0;
      # with UDE = 1 before any update event; and with TIM1's request held (UG) and no stream, where whether a non-burst access
      # moves the DMA index RM0433 does not say, so it moves nothing and CCR1 keeps 0. Then UDE cleared with the request held
      # refuses the same.
      run_case inflight - "${clocks[@]}" "$(w $((TIM1 + 0x48)) 0x30D)" "$(w $((TIM1 + 0x4C)) 0x44)" "$(w $((TIM1 + 0x0C)) 0x100)" \
        "$(w $((TIM1 + 0x4C)) 0x45)" "$(w $((TIM1 + 0x14)) 0x1)" "$(w $((TIM1 + 0x4C)) 0x55)" "$(r C1 $((TIM1 + 0x34)))" "$(w $((TIM1 + 0x0C)) 0)"
      check "inflight-ccr1: a write to DMAR with the request held, not a paced stream's access, refuses TVI-TIM-DMAR, unmodeled, and moves nothing: CCR1 keeps 0 (p1616)" \
        '[ $rc = 3 ] && is inflight C1 0 && records inflight "len(bad) == 4 and bad[2][\"rule\"] == \"TVI-TIM-DMAR\" and bad[2][\"bit\"] == \"DMAB[31:0] = 0x55 with the update DMA request held, not a paced stream\x27s access\""'
      check "inflight-text: the DMAR writes with UDE = 0 and with UDE = 1 before any update event are named by those states (p1594, p1616)" \
        '[ $rc = 3 ] && records inflight "[r[\"bit\"] for r in bad[:2]] == [\"DMAB[31:0] = 0x44 with UDE = 0\", \"DMAB[31:0] = 0x45 with UDE = 1 and no update DMA request held\"]"'
      check "inflight-refusals: the three DMAR writes and UDE cleared with the request held refuse TVI-TIM-DMAR, unmodeled, in order" \
        '[ $rc = 3 ] && records inflight "[(r[\"rule\"], r[\"kind\"], r[\"register\"]) for r in bad] == [(\"TVI-TIM-DMAR\", \"unmodeled\", x) for x in (\"TIMx_DMAR\", \"TIMx_DMAR\", \"TIMx_DMAR\", \"TIMx_DIER\")]"' ;;
    partial)
      # TVI-WO-1318 (1315-F21): one item on bursts of 1 (DBL = 0), enabled before any request; DBL then set to 3 between bursts,
      # with that one item left, not a whole burst of 4, refuses TVI-TIM-DMAR, unmodeled, at the DCR write, which DCR does not
      # take: so UG's request moves the item as a whole burst of 1, NDT 0 and EN cleared, and no transfer ends part-served.
      p=("${clocks[@]}" "${buffer[@]}" "$(w $((TIM1 + 0x48)) 0xD)" "$(w $((TIM1 + 0x0C)) 0x100)" \
        "$(w $C11CR 15)" "$(w $S3PAR 0x4001004C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 1)" "$(w $S3FCR 0x7)" "$(w $S3CR 0x5441)" \
        "$(w $((TIM1 + 0x48)) 0x30D)" "$(w $((TIM1 + 0x14)) 0x1)" "$(r C1 $((TIM1 + 0x34)))" "$(r NDTR $S3NDTR)" "$(r DCR $((TIM1 + 0x48)))")
      run_case partial - "${p[@]}"
      check "partial-dbl: DBL set to 3 with one item left on the running paced stream refuses TVI-TIM-DMAR, unmodeled, naming the stream; DCR keeps 0xD and UG moves the item as a burst of 1 (p1585-1586, p1615)" \
        '[ $rc = 3 ] && is partial C1 0x11 && is partial NDTR 0 && is partial DCR 0xD && records partial "len(bad) == 1 and (bad[0][\"rule\"], bad[0][\"kind\"], bad[0][\"register\"]) == (\"TVI-TIM-DMAR\", \"unmodeled\", \"TIMx_DCR\") and bad[0][\"bit\"].startswith(\"TIMx_DCR.DBL = 3 (bursts of 4) with \") and bad[0][\"bit\"].endswith(\" stream 3 (NDT 1) left\")"'
      # Recorded (timer1 and dma2), where that write is recorded and passes, the transfer ends part-served at transfer 1 of 4, the
      # one route left to that state: then DCR changed (DBL 2) records TVI-TIM-DMAR, and the stream enabled again (NDT 3, a whole
      # burst of 3) records TVI-DMA-REQUEST at EN.
      WIRES="/^tviburiTimer1:\$/{n;s/enforcing/recorded/}
/^tviburiDma2:\$/{n;s/enforcing/recorded/}
$wires" run_case partialrec - "${p[@]}" "$(w $((TIM1 + 0x48)) 0x20D)" "$(w $S3NDTR 3)" "$(w $S3CR 0x5441)"
      check "partial-dcr: recorded, the one item ends the transfer at transfer 1 of 4; DCR changed then records TVI-TIM-DMAR, unmodeled (p1615)" \
        '[ $rc = 1 ] && is partialrec C1 0x11 && is partialrec NDTR 0 && records partialrec "len(bad) == 3 and [(r[\"rule\"], r[\"register\"]) for r in bad[:2]] == [(\"TVI-TIM-DMAR\", \"TIMx_DCR\")] * 2 and bad[1][\"bit\"].endswith(\"with 1 of 4 transfers served\")"'
      check "partial-en: recorded, the stream enabled with the burst part-served records TVI-DMA-REQUEST, unmodeled, at EN, though NDT 3 is a whole burst (p1585-1586)" \
        '[ $rc = 1 ] && records partialrec "len(bad) == 3 and bad[2][\"rule\"] == \"TVI-DMA-REQUEST\" and bad[2][\"kind\"] == \"unmodeled\" and bad[2][\"bit\"].endswith(\"with transfer 1 of 3 next\")"' ;;
    ndt)
      # NDT = 6 on bursts of 4: the transfer would end mid-burst; TVI-DMA-REQUEST, unmodeled, at EN.
      run_case ndt - "${clocks[@]}" "${timer[@]}" "$(w $C11CR 15)" "$(w $S3PAR 0x4001004C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 6)" "$(w $S3FCR 0x7)" "$(w $S3CR 0x5441)"
      check "ndt: NDT = 6 on a paced stream with bursts of 4 refuses TVI-DMA-REQUEST, unmodeled, at EN (p1585-1586)" \
        '[ $rc = 3 ] && records ndt "len(bad) == 1 and bad[0][\"rule\"] == \"TVI-DMA-REQUEST\" and bad[0][\"kind\"] == \"unmodeled\" and bad[0][\"bit\"].endswith(\"bursts of 4\")"' ;;
    fifo)
      # FIFO mode (DMDIS = 1) passes on a memory-to-memory stream (silicon sets DMDIS there itself, p667), which moves its 4 words,
      # and refuses TVI-DMA-FIELD, unmodeled, at EN on a peripheral-to-memory stream on 41, which no timer paces (p650-653), and on a
      # memory-to-peripheral stream on 42 (usart1_tx_dma, unpaced), which in direct mode first (DMDIS = 0, FCR = 0x21) passes and
      # moves its 4 words to its fixed PAR, which reads 0 before EN and the last word, 0x14, after. (On
      # the paced stream it passes: burst, FCR = 0x7.)
      run_case fifo - "${clocks[@]}" "${buffer[@]}" "$(w 0x40020024 0x7)" "$(w 0x40020018 0x24000000)" "$(w 0x4002001C 0x24001000)" "$(w 0x40020014 4)" \
        "$(w 0x40020010 0x5681)" "$(r D3 0x2400100C)" "$(w 0x40020804 41)" "$(w 0x40020030 0x40011024)" "$(w 0x40020034 0x38001900)" "$(w 0x4002002C 4)" \
        "$(w 0x4002003C 0x7)" "$(w 0x40020028 0x401)" "$(w 0x40020808 42)" "$(w 0x40020048 0x38001000)" "$(w 0x4002004C 0x24000000)" \
        "$(w 0x40020044 4)" "$(w 0x40020054 0x21)" "$(r M2P0 0x38001000)" "$(w 0x40020040 0x5441)" "$(r M2P 0x38001000)" "$(w 0x40020040 0x5440)" "$(w 0x40020044 4)" \
        "$(w 0x40020054 0x25)" "$(w 0x40020040 0x5441)"
      check "fifo-m2m: DMDIS = 1 on a memory-to-memory stream passes and moves its 4 words (p667)" 'is fifo D3 0x14'
      check "fifo-refuse: DMDIS = 1 on a peripheral-to-memory stream on 41 refuses TVI-DMA-FIELD, unmodeled, at EN, and nothing else (p650-653)" \
        '[ $rc = 3 ] && records fifo "len(bad) == 2 and bad[0][\"rule\"] == \"TVI-DMA-FIELD\" and bad[0][\"kind\"] == \"unmodeled\" and bad[0][\"bit\"].startswith(\"DMA_SxFCR.DMDIS\")"'
      check "fifo-m2p: on 42, memory to peripheral, DMDIS = 0 passes and moves its words (PAR reads 0 before EN, the last word 0x14 after), and DMDIS = 1 refuses TVI-DMA-FIELD, unmodeled, at EN, the run's only other record (p650-653)" \
        '[ $rc = 3 ] && is fifo M2P0 0 && is fifo M2P 0x14 && records fifo "len(bad) == 2 and bad[1][\"rule\"] == \"TVI-DMA-FIELD\" and bad[1][\"kind\"] == \"unmodeled\" and bad[1][\"bit\"].startswith(\"DMA_SxFCR.DMDIS\") and \"request 42\" in bad[1][\"bit\"]"' ;;
    notimer)
      # Request 15 with PAR = TIM8_DMAR refuses TVI-DMAMUX-PAIR (15 is TIM1_UP, whose register is TIM1_DMAR); request 51 with PAR in
      # memory passes the pair check but no guarded timer paces it: TVI-DMA-REQUEST, unmodeled, at EN.
      run_case notimer - "${clocks[@]}" "$(w $C11CR 15)" "$(w $S3PAR 0x4001044C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 8)" "$(w $S3CR 0x5441)" \
        "$(w $C12CR 51)" "$(w $S4PAR 0x24003000)" "$(w $S4M0AR 0x24000000)" "$(w $S4NDTR 8)" "$(w $S4CR 0x5441)"
      check "notimer: request 15 at TIM8_DMAR refuses TVI-DMAMUX-PAIR; request 51 with PAR in memory refuses TVI-DMA-REQUEST, unmodeled, naming no guarded timer" \
        '[ $rc = 3 ] && records notimer "[r[\"rule\"] for r in bad] == [\"TVI-DMAMUX-PAIR\", \"TVI-DMA-REQUEST\"] and \"no guarded timer\" in bad[1][\"condition\"]"'
      # And with the request lines unwired (the board as it is), the paced stream on 15 refuses the same at EN: the timer guard's
      # UpdateDmaRequest reaches no DMAMUX1 input, so after the first burst no request would arrive.
      WIRES='s/^$//' run_case unwired - "${clocks[@]}" "${timer[@]}" "${stream[@]}" "$(w $S3CR 0x5441)"
      check "notimer-unwired: unwired, the paced stream on 15 refuses TVI-DMA-REQUEST, unmodeled, at EN, naming DMAMUX1 input 15" \
        'records unwired "[r[\"rule\"] for r in bad] == [\"TVI-DMA-REQUEST\"] and \"not wired to DMAMUX1 input 15\" in bad[0][\"condition\"]"' ;;
    m2m)
      # D2: memory-to-memory clears EN at its end (p654, p665). F10: from a fixed source to a fixed destination (PINC = MINC = 0,
      # NDT = 4) the stock engine takes its wrong path, recorded as acknowledged DMA_SxCR.MINC naming TVI-DMA-MINC, non-failing, though
      # its DMAMUX1 channel still holds 15 (TIM1_UP) from earlier use: memory to memory takes no request, so it is not paced.
      run_case m2m - "${clocks[@]}" "${buffer[@]}" "$(w 0x40020018 0x24000000)" "$(w 0x4002001C 0x24001000)" "$(w 0x40020014 4)" "$(w 0x40020010 0x5681)" \
        "$(r CR0 0x40020010)" "$(r D3 0x2400100C)" "$(w 0x40020030 0x24000000)" "$(w 0x40020034 0x24002000)" "$(w 0x4002002C 4)" "$(w 0x40020804 15)" "$(w 0x40020028 0x5081)"
      check "m2m-en: a memory-to-memory copy moves its 4 words and EN reads 0 at its end (p654, p665)" 'passed m2m && is m2m D3 0x14 && is m2m CR0 0x5680'
      check "m2m-f10: PINC = MINC = 0 memory to memory records acknowledged DMA_S1CR.MINC naming TVI-DMA-MINC with request 15 on its channel, and nothing else (1309-F10)" \
        'passed m2m && records m2m "not bad and [(r[\"field\"], r.get(\"path\")) for r in recs if r[\"tviburi\"] == \"acknowledged\" and r[\"field\"].endswith(\".MINC\")] == [(\"DMA_S1CR.MINC\", \"TVI-DMA-MINC\")]"' ;;
    chxn)
      # Table 337 p1608: with CCxNE = 0 (the only value the timer guard allows) OCxN is not driven outside its off state (offstate). PB13 on AF1 (TIM1_CH1N, DS12117
      # Table 10) reads the not-driven level, low, with CH1 high and after it falls (an edge the stock port's AF receiver would write
      # inverted onto the pin); PB6 on AF1 (TIM16_CH1N, an unguarded stock timer) keeps the platform's inversion: high with CH1 low.
      # TIM1: PWM 1 with CCR1 > ARR (OC1REF held 1, p1558), CC1E, MOE, then CCR1 = 0 (held 0 from the next update). Then PA5 on
      # AF3 (TIM8_CH1N, undriven) moves by AFRL alone to AF1 (TIM2_CH1, a stock timer), and TIM2's OC1M force inactive then force
      # active (an edge at the CCMR write, STM32_Timer.cs L730-734) must reach the pin: the stock port connects its AF receiver
      # only at a MODER change (L141-144), so the guard connects it again when the pin leaves the undriven AF.
      run_case chxn - "$(w 0x580244E0 0x3)" "${clocks[@]}" "$(w 0x58020420 0x01000000)" "$(w 0x58020424 0x00100000)" "$(w 0x58020400 0xFBFFEEBF)" \
        "$(w $((TIM1 + 0x28)) 0)" "$(w $((TIM1 + 0x2C)) 99)" "$(w $((TIM1 + 0x34)) 200)" "$(w $((TIM1 + 0x18)) 0x68)" "$(w $((TIM1 + 0x20)) 0x1)" \
        "$(w $((TIM1 + 0x44)) 0x8000)" "$(w $((TIM1 + 0x14)) 0x1)" "$(w $TIM1 0x81)" 'emulation RunFor "0.00001"' "$(r HIGH 0x58020410)" \
        "$(w $((TIM1 + 0x34)) 0)" 'emulation RunFor "0.00001"' "$(r LOW 0x58020410)" \
        "$(w 0x580244E8 0x1)" "$(w 0x58020020 0x00300000)" "$(w 0x58020000 0xABFFFBFF)" "$(w 0x40000018 0x40)" "$(w 0x58020020 0x00100000)" \
        "$(w 0x40000018 0x50)" "$(r AFSW 0x58020010)"
      check "chxn-n: PB13 (TIM1_CH1N) reads low with CH1 high and after CH1 falls: OC1N is not driven with CC1NE = 0 (Table 337 p1608)" \
        'passed chxn && [ $(( $(readout chxn HIGH) >> 13 & 1 )) = 0 ] && [ $(( $(readout chxn LOW) >> 13 & 1 )) = 0 ]'
      check "chxn-stock: PB6 (TIM16_CH1N, an unguarded stock timer) keeps the platform's inversion of its low CH1: high" \
        'passed chxn && [ $(( $(readout chxn LOW) >> 6 & 1 )) = 1 ]'
      check "chxn-afsw: PA5 moved by AFRL alone from AF3 (TIM8_CH1N, undriven) to AF1 (TIM2_CH1) follows TIM2's forced rise: high" \
        'passed chxn && [ $(( $(readout chxn AFSW) >> 5 & 1 )) = 1 ]' ;;
    offstate)
      # Table 337 p1608 with CCxNE = 0: OCxN is driven in the channel's off state, CC1E = 1 with MOE = 1 and OSSR = 1, or MOE = 0
      # and OSSI = 1 (p1614-1615), so with PB13 on AF1 (TIM1_CH1N) each refuses, unmodeled, at the write that makes it so: from the
      # timer (TVI-TIM-CHXN) at BDTR = MOE | OSSR with CC1E = 1, and at CC1E = 1 with BDTR = OSSI; from the port (TVI-GPIO-CHXN)
      # at PB13 put on AF1 with the channel in each state. CC1E = 1 with BDTR = 0, OSSI with CC1E = 0, and either state with PB13
      # an input, pass.
      run_case offstate - "$(w 0x580244E0 0x3)" "${clocks[@]}" "$(w 0x58020424 0x00100000)" "$(w 0x58020400 0xFBFFFEBF)" \
        "$(w $((TIM1 + 0x20)) 0x1)" "$(w $((TIM1 + 0x44)) 0x8800)" "$(w $((TIM1 + 0x20)) 0)" "$(w $((TIM1 + 0x44)) 0x400)" "$(w $((TIM1 + 0x20)) 0x1)" \
        "$(w 0x58020400 0xF3FFFEBF)" "$(w $((TIM1 + 0x20)) 0x1)" "$(w 0x58020400 0xFBFFFEBF)" "$(w $((TIM1 + 0x44)) 0x8800)" "$(w 0x58020400 0xFBFFFEBF)"
      check "offstate-tim: BDTR = MOE | OSSR with CC1E = 1, then CC1E = 1 with BDTR = OSSI, refuse TVI-TIM-CHXN, unmodeled, naming PB13 (Table 337 p1608)" \
        '[ $rc = 3 ] && records offstate "[(r[\"rule\"], r[\"register\"]) for r in bad[:2]] == [(\"TVI-TIM-CHXN\", \"TIMx_BDTR\"), (\"TVI-TIM-CHXN\", \"TIMx_CCER\")] and all(r[\"kind\"] == \"unmodeled\" and \"PB13 (CH1N)\" in r[\"bit\"] for r in bad[:2])"'
      check "offstate-gpio: PB13 put on AF1 with CH1 in each off state (OSSI, then MOE | OSSR) refuses TVI-GPIO-CHXN, unmodeled, and nothing else refuses (p1614-1615)" \
        '[ $rc = 3 ] && records offstate "[(r[\"rule\"], r[\"register\"]) for r in bad[2:]] == [(\"TVI-GPIO-CHXN\", \"GPIOB_MODER\")] * 2 and all(r[\"kind\"] == \"unmodeled\" and r[\"bit\"].startswith(\"PB13 (CH1N)\") for r in bad[2:])"' ;;
    *) echo "unknown case $t" >&2; exit 2 ;;
  esac
done
[ "$fails" -eq 0 ]
