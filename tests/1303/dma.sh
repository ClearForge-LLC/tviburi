#!/usr/bin/env bash
# tests/1303/dma.sh [SRC] — TVI-WO-1303's acceptance cases for the DMA guard, run on the host as tests/1302/timer.sh is:
# each case one container in the pinned tools image (tests/spike.sh's IMAGE), no network, the source read-only. SRC
# defaults to a `git archive HEAD` export. tests/spike.sh runs each case as dma-<case> in its acceptance group.
#   TVIBURI_TESTS="axi tcm ..."  run only these cases.
#   TVIBURI_CI=1                 plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed. Pages: RM0433 Rev 9 §15.5 (DMA registers, pp. 659-667), §2.1.6 p108 (the
# TCMs), Table 7 p130-131, §17 (DMAMUX1, pp. 696-712). The rulings: TVI-WO-1303.measure.md §5, ruled 2026-11-24T14:10Z.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="axi tcm itcm partcm below wrap unmapped ndt0 reload reassert sizes fth fthzero reloadtcm en enoff done same disable width read field msize16 route0 route54 mux shared sharedx request txother usart23 fields ledger registrations irq config recorded reset clock offset offsetndt reflect regen circ circoff circen circodd htie circm2p circm2m adc adcoff htien tcie circhi circrec usart6 recordedsame minc"
MONITOR="fields ledger registrations irq config recorded reset clock offset offsetndt reflect regen circ circoff tcie circhi circrec recordedsame minc"
# The planted firmware's paths: every case but the monitor-driven ones.
PATHS=$(for c in $CASES; do case " $MONITOR " in *" $c "*) ;; *) printf '"%s",' "$c" ;; esac; done | sed 's/,$//')
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/dma.XXXXXX")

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
GUARDS=$("$src/scripts/guards")   # the one guard list (scripts/guards; TVI-WO-1204 (6))

fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# One container: build the check and (for a firmware case) the planted firmware, run Renode on the case's monitor
# script, then the check on the log, naming every guarded source. Outputs in $work/<name>. PLATFORM_SED: a sed script
# appended to the board's description for this case.
run_case() { # run_case <name> <firmware path or -> <monitor lines...>
  local name=$1 fw=$2; shift 2
  mkdir -p "$work/$name"
  sed -e 's#^using "\./#using "/repo/model/#' -e "${PLATFORM_SED:-\$a\\
}" "$src/model/tviburi-nucleo-h753zi.repl" > "$work/$name/platform.repl"
  {
    sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    [ "$fw" = - ] || { echo "sysbus LoadELF @/out/fw.elf"; echo "cpu VectorTableOffset 0x08000000"; }
    printf '%s\n' "$@"
    echo 'echo "TVIBURI-END"'
    echo "quit"
  } > "$work/$name/run.resc"
  rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    if [ "$1" != - ]; then
      rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 --cfg "path=\"$1\"" \
        --check-cfg "cfg(path, values($3))" -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf /repo/firmware/dma.rs || exit 91
    fi
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $2
  ' _ "$fw" "$GUARDS" "$PATHS" </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "--- $name ($fw): exit $rc"; grep -E '^(CHECK|PROBLEM)' "$work/$name.stdout" || true
}

records() { # records <name> <python expr over `recs`, the check's REFUSAL lines parsed>
  python3 -I -c '
import json, sys
recs = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL ")]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$work/$1.stdout" "$2"
}
first() { records "$1" "len(recs) >= 1 and (lambda r: $2)(recs[0])"; }
console() { "$src/scripts/monitor-output" "$work/$1/renode.out"; }
after() { console "$1" | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'; }
readout() { console "$1" | grep -A1 -x "R-$2" | tail -n1; }
passed() { [ "$rc" = 0 ] && grep -qx 'CHECK PASS' "$work/$1.stdout"; }
passes() { passed "$1" && after "$1"; }
refuses() { [ "$rc" = 3 ] && first "$1" "r[\"rule\"] == \"$2\" and r[\"kind\"] == \"$3\" and r[\"access\"][\"pc\"] != \"none\" and $4"; }
marks=('echo "TVIBURI-MARK-AFTER"' 'sysbus ReadDoubleWord 0x20000104' 'echo "R-READ"' 'sysbus ReadDoubleWord 0x20000108' 'echo "R-READ2"' 'sysbus ReadDoubleWord 0x2000010C')
pulse=('sysbus.dmamux1 OnGPIO 41 true' 'sysbus.dmamux1 OnGPIO 41 false')   # one request on DMAMUX1 input 41, raised by hand
clk='sysbus WriteDoubleWord 0x580244D8 0x3'   # DMA1EN, DMA2EN (p455): since TVI-WO-1300a an unclocked peripheral is locked
# TVI-WO-1311: the USARTs the streams pace and write are clocked, as firmware clocks them (USART1EN, USART6EN p470; USART2EN,
# USART3EN p463), on the supply that allows APB at 64 MHz (TVI-RCC-VOS otherwise). The firmware enables only the DMAs; a TDR
# write with USARTxEN = 0 refuses TVI-USART-ENABLE since the bus lock went.
uclk=('include @/repo/tests/1309/supply.resc' 'sysbus WriteDoubleWord 0x580244F0 0x30' 'sysbus WriteDoubleWord 0x580244E8 0x60000')

for t in ${TVIBURI_TESTS:-$CASES}; do
  case " $MONITOR " in *" $t "*) mon=1 ;; *) mon=0 ;; esac
  if [ $mon = 0 ]; then
    # The ADC paths wait on the guarded ADC1 (TVI-WO-1307), which converts about every 102 us at the firmware's clock and sample
    # time; channel 0's level is declared by Renode's SetVoltage (1.2 V, a test value; ruled 2026-11-25T21:17Z Q10).
    case $t in adc|adcoff) rf=0.0125; lv='sysbus.adcM1S2 SetVoltage 1200000 0' ;; *) rf=0.001; lv='echo "no level"' ;; esac
    # TVI-WO-1309 S6a (ruled 2026-12-06T16:46Z): axi and msize16 are the probes the word size and PINC = 1 are read on, so they
    # read every destination word (D0-D3), not only the first
    case $t in
      axi) dst=0x24001000 ;; msize16) dst=0x24002000 ;; *) dst= ;;
    esac
    words=(); [ -n "$dst" ] && for i in 0 1 2 3; do words+=("echo \"R-D$i\"" "sysbus ReadDoubleWord $(printf 0x%08X $((dst + 4 * i)))"); done
    run_case "$t" "$t" "${uclk[@]}" "$lv" "emulation RunFor \"$rf\"" "${marks[@]}" "${words[@]}"
  fi
  case $t in
  axi) check "axi: a DMA1 memory-to-memory stream in AXI SRAM passes and moves its data (p108: AXI SRAM is reachable): its 4 destination words read the source's 4, in order (the word size's and PINC = 1's probe, TVI-WO-1309 S6a)" \
    "passes axi && [ \"\$(readout axi READ)\" = 0x11111111 ] && [ \"\$(readout axi D0) \$(readout axi D1) \$(readout axi D2) \$(readout axi D3)\" = '0x11111111 0x22222222 0x33333333 0x44444444' ]" ;;
  tcm) check "tcm: the same stream with its destination in DTCM refuses TVI-DMA-TCM, predicted-fault, at the EN write, naming the stream, the address, the region and p108" \
    "refuses tcm TVI-DMA-TCM predicted-fault 'r[\"bit\"] == \"DMA_S0M0AR = 0x20000400 (DTCM (0x20000000-0x2001FFFF))\" and \"p108\" in r[\"citation\"] and \"stream 0\" in r[\"condition\"] and r[\"access\"][\"offset\"] == \"0x10\"'" ;;
  itcm) check "itcm: a peripheral-to-memory stream with M0AR in ITCM refuses TVI-DMA-TCM, predicted-fault (p108)" \
    "refuses itcm TVI-DMA-TCM predicted-fault 'r[\"bit\"].startswith(\"DMA_S0M0AR = 0x00000100 (ITCM\")'" ;;
  partcm) check "partcm: a memory-to-peripheral stream with PAR in DTCM refuses TVI-DMA-TCM: the peripheral bus cannot reach it either (p108)" \
    "refuses partcm TVI-DMA-TCM predicted-fault 'r[\"bit\"].startswith(\"DMA_S0PAR = 0x20000400 (DTCM\")'" ;;
  below) check "below: a span starting below DTCM (0x1FFFFFF0, 8 words) and ending inside it refuses TVI-DMA-TCM" \
    "refuses below TVI-DMA-TCM predicted-fault 'r[\"bit\"].startswith(\"DMA_S0M0AR = 0x1FFFFFF0 (DTCM\")'" ;;
  wrap) check "wrap: a span that wraps past 0xFFFFFFFF refuses TVI-DMA-ADDRESS, unmodeled (ruled Q4)" \
    "refuses wrap TVI-DMA-ADDRESS unmodeled 'r[\"bit\"] == \"DMA_S0M0AR = 0xFFFFFFF0 (past 0xFFFFFFFF)\"'" ;;
  unmapped) check "unmapped: a span in Table 7's reserved 0xA0000000 refuses TVI-DMA-ADDRESS, unmodeled (p130; ruled Q4)" \
    "refuses unmapped TVI-DMA-ADDRESS unmodeled 'r[\"bit\"] == \"DMA_S0M0AR = 0xA0000000 (0xA0000000)\"'" ;;
  ndt0) check "ndt0: NDT = 0 with M0AR in DTCM passes: no item is addressed (p665)" "passes ndt0" ;;
  reload) check "reload: a stream enabled again with NDT = 0 after 4 items were programmed refuses TVI-DMA-RELOAD, unmodeled (p665: silicon reloads; the stock model does not)" \
    "refuses reload TVI-DMA-RELOAD unmodeled 'r[\"bit\"] == \"DMA_S0NDTR.NDT = 0 (programmed 4)\" and \"p665\" in r[\"citation\"]'" ;;
  reassert) check "reassert: CR written unchanged with EN = 1 after the twin completed the transfer refuses TVI-DMA-DONE, unmodeled (silicon starts a new transfer, p665)" \
    "refuses reassert TVI-DMA-DONE unmodeled '\"starts a new transfer\" in r[\"condition\"]'" ;;
  sizes) check "sizes: a stream enabled with PSIZE = word and MSIZE = byte refuses TVI-DMA-SIZE, unmodeled (p663: direct mode forces MSIZE to PSIZE)" \
    "refuses sizes TVI-DMA-SIZE unmodeled 'r[\"bit\"] == \"DMA_SxCR.PSIZE = 2, MSIZE = 0\" and \"p663\" in r[\"citation\"]'" ;;
  fth) check "fth: FCR.FTH changed while a stream runs refuses TVI-DMA-EN, predicted-fault (p667: protected under EN)" \
    "refuses fth TVI-DMA-EN predicted-fault 'r[\"register\"] == \"DMA_SxFCR\" and r[\"bit\"].startswith(\"DMA_SxFCR bits 0x00000001 of stream 0\") and \"p667\" in r[\"citation\"]'" ;;
  fthzero) check "fthzero: FTH = 00 in direct mode passes (p667: not used in direct mode); FCR reads 0x20" \
    "passes fthzero && [ \"\$(readout fthzero READ)\" = 0x00000020 ]" ;;
  reloadtcm) check "reloadtcm: a stream enabled again without NDTR, its M0AR moved into DTCM, refuses TVI-DMA-TCM on the reloaded span (p665, p108), not RELOAD" \
    "refuses reloadtcm TVI-DMA-TCM predicted-fault 'r[\"bit\"].startswith(\"DMA_S0M0AR = 0x20000400 (DTCM\")'" ;;
  en) check "en: PAR rewritten while a stream runs refuses TVI-DMA-EN, predicted-fault (p666)" \
    "refuses en TVI-DMA-EN predicted-fault 'r[\"register\"] == \"DMA_SxPAR\" and \"running\" in r[\"bit\"] and \"p666\" in r[\"citation\"]'" ;;
  enoff) check "enoff: one CR write clearing EN and changing DIR on a running stream refuses TVI-DMA-EN (judged against the state before it)" \
    "refuses enoff TVI-DMA-EN predicted-fault 'r[\"register\"] == \"DMA_SxCR\" and r[\"bit\"].startswith(\"DMA_SxCR bits 0x00000040 of stream 0\")'" ;;
  done) check "done: a memory-to-peripheral stream the twin completed at EN, then DIR changed with EN still set: TVI-DMA-DONE, unmodeled (ruled Q3 (c))" \
    "refuses done TVI-DMA-DONE unmodeled 'r[\"register\"] == \"DMA_SxCR\" and \"completed in the twin\" in r[\"bit\"]'" ;;
  same) check "same: PAR and CR written again unchanged on a running stream, then the stream disabled: passes (RUL-18 as amended)" "passes same" ;;
  disable) check "disable: ArduPilot's USART1 RX/TX patterns pass, the TX disable clearing EN and TCIE in one write (ruled Q2); S0CR reads 0x100417, its TRBUFF, TEIE and DMEIE kept by the copy; FCR reads 0x21 (p667)" \
    "passes disable && [ \"\$(readout disable READ)\" = 0x00100417 ] && [ \"\$(readout disable READ2)\" = 0x00000021 ]" ;;
  width) check "width: a byte write to a DMA register refuses TVI-DMA-WIDTH, unmodeled (p659: words only)" \
    "refuses width TVI-DMA-WIDTH unmodeled 'r[\"access\"][\"width\"] == 8'" ;;
  read) check "read: a read at 0xD0, where no register is, refuses TVI-DMA-READ, unmodeled" \
    "refuses read TVI-DMA-READ unmodeled 'r[\"bit\"] == \"no register at offset 0xD0\"'" ;;
  field) check "field: DBM = 1 refuses TVI-DMA-FIELD, unmodeled (double-buffer mode is not modeled)" \
    "refuses field TVI-DMA-FIELD unmodeled 'r[\"bit\"] == \"DMA_SxCR.DBM (bit 18) = 1\"'" ;;
  circen) check "circen: CIRC cleared while a circular stream runs refuses TVI-DMA-CIRC, unmodeled, naming the stream, the field and p664/p665 (ruled Q2)" \
    "refuses circen TVI-DMA-CIRC unmodeled 'r[\"bit\"] == \"DMA_SxCR.CIRC of stream 0 changed to 0 (EN = 1, running)\" and \"p664\" in r[\"citation\"] and \"p665\" in r[\"citation\"]'" ;;
  circodd) check "circodd: a circular stream enabled with NDT = 5 refuses TVI-DMA-HALF, unmodeled (p657 states no count for an odd NDT; ruled Q3)" \
    "refuses circodd TVI-DMA-HALF unmodeled 'r[\"bit\"] == \"DMA_S0NDTR.NDT = 5 (odd, circular)\" and \"p657\" in r[\"citation\"]'" ;;
  htie) check "htie: HTIE = 1 on a non-circular stream refuses TVI-DMA-HALF at EN, unmodeled (HTIF is modeled on circular streams only; ruled Q3)" \
    "refuses htie TVI-DMA-HALF unmodeled 'r[\"bit\"] == \"DMA_SxCR.HTIE = 1, CIRC = 0\" and r[\"access\"][\"offset\"] == \"0x10\"'" ;;
  htien) check "htien: HTIE set while a non-circular stream runs refuses TVI-DMA-HALF, unmodeled (no HTIF is modeled there; ruled Q3)" \
    "refuses htien TVI-DMA-HALF unmodeled 'r[\"bit\"] == \"DMA_SxCR.HTIE of stream 0 set (EN = 1, running, CIRC = 0)\"'" ;;
  circm2p) check "circm2p: CIRC = 1 on a memory-to-peripheral stream refuses TVI-DMA-CIRC at EN, unmodeled (the twin moves it unpaced; ruled Q5)" \
    "refuses circm2p TVI-DMA-CIRC unmodeled 'r[\"bit\"] == \"DMA_SxCR.CIRC = 1, DIR = 1\" and \"unpaced\" in r[\"condition\"]'" ;;
  circm2m) check "circm2m: CIRC = 1 on a memory-to-memory stream refuses TVI-DMA-CIRC at EN, unmodeled (p645: not allowed; ruled Q5)" \
    "refuses circm2m TVI-DMA-CIRC unmodeled 'r[\"bit\"] == \"DMA_SxCR.CIRC = 1, DIR = 2\" and \"p645\" in r[\"citation\"]'" ;;
  adc) check "adc: ArduPilot's ADC pattern, DMA1 stream 0 circular on the guarded ADC1's request (9, TVI-WO-1307): the firmware sees TCIF at each wrap with EN still 1 and NDT reloaded to 4 (p647, p665; EN and TCIF at a wrap inferred from p654 against p665), and HTIF at each half (p657); the run passes" \
    "passes adc && v=\$(readout adc READ) && [ \$(( v & 0xFF )) -ge 2 ] && [ \$(( v >> 8 & 0xFF )) -ge \$(( v & 0xFF )) ] && [ \$(( v >> 8 & 0xFF )) -le \$(( (v & 0xFF) + 1 )) ] && [ \$(( v >> 16 & 0xFF )) = \$(( v & 0xFF )) ] && [ \"\$(readout adc READ2)\" = 0x00000401 ]" ;;
  adcoff) check "adcoff: the same stream with CIRC = 0 ends after 4 requests with EN cleared (p654, p665; ruled Q4): one TCIF, seen with EN = 0 and NDT = 0; the run passes" \
    "passes adcoff && [ \"\$(readout adcoff READ)\" = 0x00000001 ] && [ \"\$(readout adcoff READ2)\" = 0x00000000 ]" ;;
  msize16) check "msize16: a memory-to-memory stream of half-words (PSIZE = MSIZE = 01) passes and moves its data (the probe ruling Q6 asked for): its 4 items fill the first 2 destination words with the source's, and the next 2 stay 0" \
    "passes msize16 && [ \"\$(readout msize16 READ)\" = 0x11111111 ] && [ \"\$(readout msize16 D0) \$(readout msize16 D1) \$(readout msize16 D2) \$(readout msize16 D3)\" = '0x11111111 0x22222222 0x00000000 0x00000000' ]" ;;
  route0) check "route0: a memory-to-peripheral stream whose DMAMUX1 channel selects no request refuses TVI-DMA-ROUTE, predicted-fault (p703)" \
    "refuses route0 TVI-DMA-ROUTE predicted-fault 'r[\"bit\"] == \"DMAMUX1_C0CR.DMAREQ_ID = 0 (no request)\" and \"p703\" in r[\"citation\"]'" ;;
  route54) check "route54: a stream on reserved request 54 refuses TVI-DMA-ROUTE, predicted-fault (Table 124 p697)" \
    "refuses route54 TVI-DMA-ROUTE predicted-fault 'r[\"bit\"] == \"DMAMUX1_C0CR.DMAREQ_ID = 54 (reserved)\" and \"p697\" in r[\"citation\"]'" ;;
  mux) check "mux: a stream on request generator id 3 refuses TVI-DMA-MUX, unmodeled" \
    "refuses mux TVI-DMA-MUX unmodeled 'r[\"bit\"] == \"DMAMUX1_C0CR.DMAREQ_ID = 3 (dmamux1_req_gen2)\"'" ;;
  shared) check "shared: a second stream enabled on the request a running stream's channel selects refuses TVI-DMA-SHARED, predicted-fault (p704)" \
    "refuses shared TVI-DMA-SHARED predicted-fault 'r[\"bit\"] == \"DMAMUX1_C1CR.DMAREQ_ID = 41 on channels 1 and 0\" and \"p704\" in r[\"citation\"]'" ;;
  sharedx) check "sharedx: the same across controllers, DMA2 stream 0 (channel 8) against DMA1 stream 0 (channel 0), refuses TVI-DMA-SHARED" \
    "refuses sharedx TVI-DMA-SHARED predicted-fault 'r[\"peripheral\"] == \"sysbus.dma2\" and r[\"bit\"] == \"DMAMUX1_C8CR.DMAREQ_ID = 41 on channels 8 and 0\"'" ;;
  request) check "request: a peripheral-to-memory stream on 61 (spi3_rx_dma, raised by no model) refuses TVI-DMA-REQUEST, unmodeled (ruled Q5 (c))" \
    "refuses request TVI-DMA-REQUEST unmodeled 'r[\"bit\"] == \"DMAMUX1_C0CR.DMAREQ_ID = 61 (spi3_rx_dma)\"'" ;;
  usart23) check "usart23: peripheral-to-memory streams on 43 and 45 (usart2_rx_dma, usart3_rx_dma) and a memory-to-peripheral stream on 46 (usart3_tx_dma), as ArduPilot's armed run enables them, pass: acknowledged by name (ruled 2026-11-24T18:55Z Q6)" \
    "passes usart23" ;;
  usart6) check "usart6: a peripheral-to-memory stream on 71 (usart6_rx_dma, raised by the USART guard) and a memory-to-peripheral stream on 72 (usart6_tx_dma, acknowledged unpaced as 42 and 46), Sentinel-03's WIFI MAVLink port, pass (TVI-WO-1300d Q2; p605)" \
    "passes usart6" ;;
  txother) check "txother: a memory-to-peripheral stream on 44 (usart2_tx_dma, not acknowledged) refuses TVI-DMA-REQUEST, unmodeled" \
    "refuses txother TVI-DMA-REQUEST unmodeled 'r[\"bit\"] == \"DMAMUX1_C0CR.DMAREQ_ID = 44 (usart2_tx_dma)\"'" ;;
  fields)
    # Gate clause 6 (RUL-17) for DMA1, the cases generated from the release's ledger: each field row's disallowed value
    # refuses TVI-DMA-FIELD, unmodeled, naming the field; each allowed value passes; every offset with no row refuses.
    mkdir -p "$work/fields-cases"
    container -v "$src:/repo:ro,Z" -v "$work/fields-cases:/out:Z" "$IMAGE" sh -c '/repo/scripts/build-release >/dev/null &&
      /out/release.target/debug/tviburi-release cases /out/release/LEDGER.jsonl Tviburi.GuardedSTM32DMA 0x40020000 0x400 0x580244D8 0x3 >/out/cases.txt' </dev/null >"$work/fields-cases.stdout" 2>&1
    mapfile -t lines < "$work/fields-cases/cases.txt"
    run_case fields - "${lines[@]}"
    check "fields: every ledger row's disallowed value refuses by name, unmodeled; allowed values pass, EN alone meeting TVI-DMA-ROUTE; streams 1-7 judged by stream 0's rows; no-register offsets refuse (gate clause 6)" \
      "python3 -I - '$work/fields-cases/cases.txt' '$work/fields.stdout' <<'EOF'
import json, sys
cases = {}
for l in open(sys.argv[1]):
    if l.startswith('# CASE '):
        kind, name, off, val = l.split()[2:6]
        o, v = int(off, 16), int(val, 16)
        # The generator knows one offset per register; streams 1-7's registers (0x28-0xCC) are stream 0's rows, which
        # allow 0 in every field, so a 0 written there passes.
        if name == 'none' and 0x28 <= o < 0xD0:
            kind, name = 'pass', 'stream'
        cases[(o, v)] = (kind, name)
recs = [json.loads(l[8:]) for l in open(sys.argv[2]) if l.startswith('REFUSAL ')]
seen, bad = {}, []
for r in recs:
    k = (int(r['access']['offset'], 16), int(r['access']['value'], 16))
    if k not in cases or k in seen:
        bad.append(('not one record per case', r['rule'], r['bit'])); continue
    seen[k] = r
    kind, name = cases[k]
    if k == (0x10, 1):
        # EN alone: the stream starts with DMAMUX1 channel 0 selecting no request, TVI-DMA-ROUTE's (p703).
        if r['rule'] != 'TVI-DMA-ROUTE': bad.append(('en', r['rule']))
        continue
    if kind == 'pass' or r['rule'] != 'TVI-DMA-FIELD' or r['kind'] != 'unmodeled':
        bad.append((kind, name, r['rule'], r['bit']))
    elif not (r['bit'].startswith(name + ' (') if name != 'none' else r['bit'] == 'no register at offset 0x%X' % k[0]):
        bad.append(('wrong field', name, r['bit']))
missing = [v for k, v in cases.items() if v[0] == 'refuse' and k not in seen]
print(len(cases), 'cases;', len(recs), 'refusals;', 'bad', bad[:5], 'missing', missing[:5])
sys.exit(0 if not bad and not missing and len(cases) > 150 else 1)
EOF" ;;
  ledger)
    mkdir -p "$work/ledger"
    rc=0; container -v "$src:/repo:ro,Z" -v "$work/ledger:/out:Z" "$IMAGE" sh -c '/repo/scripts/build-release /repo /out/release >/dev/null' </dev/null >"$work/ledger.stdout" 2>&1 || rc=$?
    check "ledger: the release carries the DMA guard's field rows over its 10 registers, the acknowledged requests by name (41 to memory; 38, 40, 42 from memory) on DIR, EN's stock-wrong clear (p665) stated, bench rows D1-D6 with the (rule, bit) tcm, en, route0, shared and clock emit (D5 TVI-WO-1311), and the MANIFEST restating dma1 and dma2 only" \
      "[ \$rc = 0 ] && grep -qx 'class DMA.STM32DMA Tviburi.GuardedSTM32DMA' '$work/ledger/release/MANIFEST' && [ \"\$(grep -c '^restate DMA.STM32DMA dma[12] ' '$work/ledger/release/MANIFEST')\" = 2 ] && python3 -I -c '
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1]).read().splitlines()[1:]]
f = [r for r in rows if r.get(\"peripheral\") == \"Tviburi.GuardedSTM32DMA\" and r[\"row\"] == \"field\"]
by = {(r[\"register\"], r[\"field\"]): r for r in f}
ok = len(f) == 135 and len({r[\"register\"] for r in f}) == 10
d = by[(\"DMA_SxCR\", \"DIR[1:0]\")]
ok = ok and d[\"state\"] == \"stock-wrong\" and all(x in d[\"detail\"] for x in (\"41 usart1_rx_dma\", \"38 spi1_tx_dma\", \"40 spi2_tx_dma\", \"42 usart1_tx_dma\"))
ok = ok and d[\"allowed\"] == [0, 1, 2] and \"p665\" in by[(\"DMA_SxCR\", \"EN\")][\"behaves_as\"]
ok = ok and all(by[(\"DMA_SxCR\", n)][\"allowed\"] == \"any\" and by[(\"DMA_SxCR\", n)][\"state\"] == \"guard\" for n in (\"CIRC\", \"HTIE\"))
ok = ok and \"inferred from p654 against p665\" in by[(\"DMA_SxCR\", \"CIRC\")][\"behaves_as\"] and by[(\"DMA_LIFCR\", \"CHTIF0\")][\"state\"] == \"guard\"
ok = ok and by[(\"DMA_SxCR\", \"PL[1:0]\")][\"state\"] == \"stock-wrong\" and by[(\"DMA_SxFCR\", \"FTH[1:0]\")][\"allowed\"] == \"any\"
bench = sorted((r[\"field\"], r[\"rule\"], r[\"bit\"]) for r in rows if r.get(\"peripheral\") == \"Tviburi.GuardedSTM32DMA\" and r[\"row\"] == \"bench\")
ok = ok and bench == [(\"D1\", \"TVI-DMA-TCM\", \"DMA_S0M0AR = 0x20000400 (DTCM (0x20000000-0x2001FFFF))\"), (\"D2\", \"TVI-DMA-EN\", \"DMA_SxPAR bits 0x0000000C of stream 0 (EN = 1, running)\"), (\"D3\", \"TVI-DMA-ROUTE\", \"DMAMUX1_C0CR.DMAREQ_ID = 0 (no request)\"), (\"D4\", \"TVI-DMA-SHARED\", \"DMAMUX1_C1CR.DMAREQ_ID = 41 on channels 1 and 0\"), (\"D5\", \"TVI-DMA-ENABLE\", \"RCC_AHB1ENR.DMA1EN = 0\"), (\"D6\", \"TVI-DMA-ENABLE\", \"RCC_AHB1ENR.DMA1EN = 0, read\")]
sys.exit(0 if ok else 1)
' '$work/ledger/release/LEDGER.jsonl'" ;;
  registrations)
    # A request raised at DMAMUX1 reaches the guard's stream (D11 of the measurement, through the guard).
    run_case registrations - "$clk" 'peripherals' 'sysbus WriteDoubleWord 0x40020808 0x29' 'sysbus WriteDoubleWord 0x40020048 0x40011024' \
      'sysbus WriteDoubleWord 0x4002004C 0x38001900' 'sysbus WriteDoubleWord 0x40020044 0x4' 'sysbus WriteDoubleWord 0x40020040 0x401' \
      "${pulse[@]}" 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020044'
    check "registrations: peripherals lists dma1 and dma2 as the guard; a request on DMAMUX1 input 41 routed to channel 2 moves one item on DMA1 stream 2 (NDTR 4 -> 3)" \
      "passed registrations && console registrations | grep -q 'dma1 (GuardedSTM32DMA)' && console registrations | grep -q 'dma2 (GuardedSTM32DMA)' && [ \"\$(readout registrations NDTR)\" = 0x00000003 ]" ;;
  irq)
    # A completed transfer with TCIE raises the stream's interrupt at the NVIC through the guard (DMA1 stream 0 is IRQ 11,
    # stm32h7.repl; NVIC_ISPR0 bit 11).
    run_case irq - "$clk" 'sysbus WriteDoubleWord 0x24000000 0x5A5A5A5A' 'sysbus WriteDoubleWord 0x40020018 0x24000000' 'sysbus WriteDoubleWord 0x4002001C 0x24001000' \
      'sysbus WriteDoubleWord 0x40020014 0x1' 'sysbus WriteDoubleWord 0x40020010 0x5690' 'sysbus WriteDoubleWord 0x40020010 0x5691' 'echo "R-ISPR0"' 'sysbus ReadDoubleWord 0xE000E200'
    check "irq: a completed memory-to-memory transfer with TCIE sets DMA1 stream 0's interrupt (IRQ 11) pending at the NVIC, through the guard" \
      "passed irq && [ \$(( \$(readout irq ISPR0) >> 11 & 1 )) = 1 ]" ;;
  config)
    PLATFORM_SED='$a\
tviburiDma2:\
    dmamux: empty' run_case config - "$clk" 'sysbus ReadDoubleWord 0x40020400'
    check "config: a DMA guard given no dmamux refuses every access, TVI-DMA-CONFIG, unmodeled" \
      "[ \$rc = 3 ] && first config 'r[\"rule\"] == \"TVI-DMA-CONFIG\" and r[\"kind\"] == \"unmodeled\" and r[\"peripheral\"] == \"sysbus.dma2\"'" ;;
  recordedsame)
    # TVI-WO-1309 S6a (ruled 2026-12-02T11:57Z Q4 (ii), 2026-12-06T15:41Z): an audited row judges a field only when a write changes
    # it. Recorded, stream 0's CR is written MSIZE = 11 (reserved: the row allows 00-10), again unchanged, back to 00, and to 11 again
    # (TVI-WO-1315: on MSIZE, since DMDIS's row now allows 1, judged at EN).
    PLATFORM_SED='/^tviburiDma1:$/{n;s/enforcing/recorded/}' run_case recordedsame - "$clk" \
      'sysbus WriteDoubleWord 0x40020010 0x6000' 'sysbus WriteDoubleWord 0x40020010 0x6000' 'sysbus WriteDoubleWord 0x40020010 0x0' \
      'sysbus WriteDoubleWord 0x40020010 0x6000'
    check "recordedsame (TVI-WO-1309 S6a): dma1 recorded: MSIZE = 11 written, again unchanged, then 00, then 11: a would-refuse (TVI-DMA-FIELD, DMA_SxCR.MSIZE) at each change to 11 and none at the unchanged write" \
      "[ \$rc = 1 ] && [ \"\$(grep -c '\"tviburi\":\"would-refuse\"' '$work/recordedsame/renode-log.txt')\" = 2 ] && [ \"\$(grep '\"tviburi\":\"would-refuse\"' '$work/recordedsame/renode-log.txt' | grep -c 'TVI-DMA-FIELD.*MSIZE')\" = 2 ]" ;;
  recorded)
    PLATFORM_SED='/^tviburiDma1:$/{n;s/enforcing/recorded/}' run_case recorded - "$clk" \
      'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x40011024' 'sysbus WriteDoubleWord 0x4002001C 0x38001900' \
      'sysbus WriteDoubleWord 0x40020014 0x4' 'sysbus WriteDoubleWord 0x40020010 0x401' 'sysbus WriteDoubleWord 0x40020018 0x40011028' \
      'sysbus WriteDoubleWord 0x40020010 0x441' 'echo "R-PAR"' 'sysbus ReadDoubleWord 0x40020018' 'echo "R-CR"' 'sysbus ReadDoubleWord 0x40020010'
    check "recorded: dma1 recorded: PAR and DIR changed on a running stream each record a would-refuse (TVI-DMA-EN), and the access goes on with the protected fields kept as silicon keeps them: PAR and CR read their old values; never a pass at the check" \
      "[ \$rc = 1 ] && [ \"\$(grep -c '\"tviburi\":\"would-refuse\".*TVI-DMA-EN' '$work/recorded/renode-log.txt')\" = 2 ] && [ \"\$(readout recorded PAR)\" = 0x40011024 ] && [ \"\$(readout recorded CR)\" = 0x00000401 ]" ;;
  reset)
    run_case reset - "$clk" 'sysbus WriteDoubleWord 0x40020024 0x21' 'sysbus WriteDoubleWord 0x40020010 0x30400' 'machine Reset' "$clk" \
      'echo "R-CR"' 'sysbus ReadDoubleWord 0x40020010' 'echo "R-FCR"' 'sysbus ReadDoubleWord 0x40020024'
    check "reset: machine Reset clears the copies: CR reads 0 and FCR its reset value 0x21 (p662, p667)" \
      "passed reset && [ \"\$(readout reset CR)\" = 0x00000000 ] && [ \"\$(readout reset FCR)\" = 0x00000021 ]" ;;
  clock)
    # WO (2), ruled Q7: silicon ignores a write with DMA1EN = 0 (p373). TVI-WO-1311 (RUL-18, amended 2026-12-24): no bus lock;
    # the guard refuses a write that changes NDTR, by name, and drops it, so NDTR reads 0 once clocked.
    run_case clock - 'sysbus WriteDoubleWord 0x40020014 0x5' "$clk" 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020014'
    check "clock: NDTR written with DMA1EN = 0 refuses TVI-DMA-ENABLE, predicted-fault, naming DMA1EN and p373 (TVI-WO-1311; was the bus lock's silent drop, ruled Q7): dma1 is not locked, and NDTR reads 0 once clocked" \
      "[ \$rc = 3 ] && records clock 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-DMA-ENABLE\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"bit\"] == \"RCC_AHB1ENR.DMA1EN = 0\" and \"p373\" in recs[0][\"citation\"]' && ! grep -q 'locked peripheral: machine-0.dma1' '$work/clock/renode.out' && [ \"\$(readout clock NDTR)\" = 0x00000000 ]" ;;
  offset)
    # TVI-WO-1305 (ruled 2026-11-24T18:55Z Q6): software clearing EN while a stream runs suspends it as silicon does: TCIF
    # set (§15.3.16 p654), and the next transfer at the programmed base (p654, p666), not the stock model's old offset
    # (STM32DMA.cs L160, L256, L262). Three requests raised by hand on an 8-item P2M stream, a disable, LISR read; a new M0AR
    # over 0xFF bytes and NDTR, the enable, one request: the byte lands at the new base. Replaces TVI-DMA-OFFSET.
    run_case offset - "$clk" 'sysbus WriteDoubleWord 0x38001A00 0xFFFFFFFF' 'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x40011024' \
      'sysbus WriteDoubleWord 0x4002001C 0x38001900' 'sysbus WriteDoubleWord 0x40020014 0x8' 'sysbus WriteDoubleWord 0x40020010 0x401' \
      "${pulse[@]}" "${pulse[@]}" \
      "${pulse[@]}" 'echo "R-LISR0"' 'sysbus ReadDoubleWord 0x40020000' \
      'sysbus WriteDoubleWord 0x40020010 0x400' 'echo "R-LISR"' 'sysbus ReadDoubleWord 0x40020000' 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020014' \
      'sysbus WriteDoubleWord 0x40020008 0x3D' 'sysbus WriteDoubleWord 0x4002001C 0x38001A00' 'sysbus WriteDoubleWord 0x40020014 0x8' \
      'sysbus WriteDoubleWord 0x40020010 0x401' "${pulse[@]}" 'echo "R-BASE"' 'sysbus ReadDoubleWord 0x38001A00'
    check "offset: a stream disabled by software after 3 of 8 items has TCIF0 set (p654; it was clear before) and NDTR 5; re-armed on a new M0AR, its next item lands at the new base (p654, p666), and the run passes" \
      "passed offset && [ \"\$(readout offset LISR0)\" = 0x00000000 ] && [ \"\$(readout offset LISR)\" = 0x00000020 ] && [ \"\$(readout offset NDTR)\" = 0x00000005 ] && [ \"\$(readout offset BASE)\" = 0xFFFFFF00 ]" ;;
  offsetndt)
    # TVI-WO-1305 adversarial G2: re-enabled after a suspension with no NDTR write since. p654 has software rewrite NDTR;
    # p665 reloads NDT after a completed transfer, which TCIF declared this one: the twin cannot say which count runs.
    run_case offsetndt - "$clk" 'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x40011024' \
      'sysbus WriteDoubleWord 0x4002001C 0x38001900' 'sysbus WriteDoubleWord 0x40020014 0x8' 'sysbus WriteDoubleWord 0x40020010 0x401' \
      "${pulse[@]}" 'sysbus WriteDoubleWord 0x40020010 0x400' \
      'sysbus WriteDoubleWord 0x4002001C 0x38001A00' 'sysbus WriteDoubleWord 0x40020010 0x401'
    check "offsetndt: a stream re-enabled after a software suspension with no NDTR write refuses TVI-DMA-OFFSET, unmodeled (p654, p665)" \
      "[ \$rc = 3 ] && first offsetndt 'r[\"rule\"] == \"TVI-DMA-OFFSET\" and r[\"kind\"] == \"unmodeled\" and \"p654\" in r[\"citation\"]'" ;;
  circ)
    # TVI-WO-1303a (ruled 2026-11-25T18:49Z Q1, Q3): DMA1 stream 0, P2M on 41 (raised by hand), bytes from AXI SRAM into SRAM4,
    # NDT = 4, CR = 0x509 (CIRC, HTIE, MINC, EN; TCIE = 0, so the stream's line is the half-transfer interrupt alone). Two
    # requests: HTIF0 set at the second (p657), not the first, and IRQ 11 pending through the guard's line. Two more: the
    # wrap: NDT reloaded to 4 (p647, p665), EN still 1 and TCIF0 set (inferred from p654 against p665). A fifth lands at the
    # base (the stock offset reset). LIFCR clears both flags (p660) and the line falls (IRQ 11 cleared at the NVIC stays
    # clear); the sixth sets HTIF again (the second cycle's half); a reset clears the guard's HTIF.
    run_case circ - "$clk" 'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x24000000' 'sysbus WriteDoubleWord 0x4002001C 0x38001900' \
      'sysbus WriteDoubleWord 0x40020014 0x4' 'sysbus WriteDoubleWord 0x40020010 0x508' 'sysbus WriteDoubleWord 0x40020010 0x509' \
      'sysbus WriteDoubleWord 0x24000000 0x1' "${pulse[@]}" 'echo "R-LISR1"' 'sysbus ReadDoubleWord 0x40020000' 'sysbus WriteDoubleWord 0x24000000 0x2' "${pulse[@]}" 'echo "R-LISR2"' 'sysbus ReadDoubleWord 0x40020000' 'echo "R-ISPR0"' 'sysbus ReadDoubleWord 0xE000E200' \
      'sysbus WriteDoubleWord 0x24000000 0x3' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x4' "${pulse[@]}" 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020014' 'echo "R-CR"' 'sysbus ReadDoubleWord 0x40020010' \
      'echo "R-LISR4"' 'sysbus ReadDoubleWord 0x40020000' 'sysbus WriteDoubleWord 0x24000000 0x5' "${pulse[@]}" 'echo "R-BUF"' 'sysbus ReadDoubleWord 0x38001900' \
      'sysbus WriteDoubleWord 0x40020008 0x30' 'echo "R-LISRC"' 'sysbus ReadDoubleWord 0x40020000' \
      'sysbus WriteDoubleWord 0xE000E280 0x800' 'echo "R-ISPRC"' 'sysbus ReadDoubleWord 0xE000E200' \
      'sysbus WriteDoubleWord 0x24000000 0x6' "${pulse[@]}" 'echo "R-LISR6"' 'sysbus ReadDoubleWord 0x40020000' 'machine Reset' "$clk" 'echo "R-LISRR"' 'sysbus ReadDoubleWord 0x40020000'
    check "circ: a circular stream sets HTIF at half with its interrupt through the guard (p657), and at the wrap reloads NDT = 4 with EN still 1 and TCIF set (p647, p665; inferred from p654 against p665); the fifth item lands at the base; LIFCR clears both flags; a reset clears HTIF; the run passes" \
      "passed circ && [ \"\$(readout circ LISR1)\" = 0x00000000 ] && [ \"\$(readout circ LISR2)\" = 0x00000010 ] && [ \$(( \$(readout circ ISPR0) >> 11 & 1 )) = 1 ] && [ \"\$(readout circ NDTR)\" = 0x00000004 ] && [ \"\$(readout circ CR)\" = 0x00000509 ] && [ \"\$(readout circ LISR4)\" = 0x00000030 ] && [ \"\$(readout circ BUF)\" = 0x04030205 ] && [ \"\$(readout circ LISRC)\" = 0x00000000 ] && [ \$(( \$(readout circ ISPRC) >> 11 & 1 )) = 0 ] && [ \"\$(readout circ LISR6)\" = 0x00000010 ] && [ \"\$(readout circ LISRR)\" = 0x00000000 ]" ;;
  circoff)
    # TVI-WO-1303a (ruled Q4): the same stream with CIRC = 0 and TCIE (CR = 0x411): at the fourth request EN is cleared
    # (p654, p665), TCIF0 set, NDT 0, and the transfer-complete interrupt (IRQ 11) reaches the NVIC through the guard's line,
    # raised by a request, outside any register write (the tap); a fifth request moves nothing.
    run_case circoff - "$clk" 'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x24000000' 'sysbus WriteDoubleWord 0x4002001C 0x38001900' \
      'sysbus WriteDoubleWord 0x40020014 0x4' 'sysbus WriteDoubleWord 0x40020010 0x410' 'sysbus WriteDoubleWord 0x40020010 0x411' \
      'sysbus WriteDoubleWord 0x24000000 0x1' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x2' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x3' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x4' "${pulse[@]}" 'echo "R-CR"' 'sysbus ReadDoubleWord 0x40020010' 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020014' \
      'echo "R-LISR"' 'sysbus ReadDoubleWord 0x40020000' 'echo "R-ISPR0"' 'sysbus ReadDoubleWord 0xE000E200' 'sysbus WriteDoubleWord 0x24000000 0x5' "${pulse[@]}" 'echo "R-BUF"' 'sysbus ReadDoubleWord 0x38001900'
    check "circoff: the same stream with CIRC = 0 ends with EN cleared (CR reads 0x410), NDT 0 and TCIF set (p654, p665), its interrupt pending at the NVIC (IRQ 11); a fifth request moves nothing; the run passes" \
      "passed circoff && [ \"\$(readout circoff CR)\" = 0x00000410 ] && [ \"\$(readout circoff NDTR)\" = 0x00000000 ] && [ \"\$(readout circoff LISR)\" = 0x00000020 ] && [ \$(( \$(readout circoff ISPR0) >> 11 & 1 )) = 1 ] && [ \"\$(readout circoff BUF)\" = 0x04030201 ]" ;;
  tcie)
    # TVI-WO-1303a (adversarial pass): the guard drives the line from TCIE and TCIF (Table 116 p658). A P2M stream with TCIE = 0
    # ends after two requests (TCIF set, EN cleared, no interrupt); a CR write setting TCIE then raises IRQ 11, which the stock
    # model's line never did (it recomputes only when TCIF changes).
    run_case tcie - "$clk" 'sysbus WriteDoubleWord 0x40020800 0x29' 'sysbus WriteDoubleWord 0x40020018 0x24000000' 'sysbus WriteDoubleWord 0x4002001C 0x38001900' \
      'sysbus WriteDoubleWord 0x40020014 0x2' 'sysbus WriteDoubleWord 0x40020010 0x400' 'sysbus WriteDoubleWord 0x40020010 0x401' \
      'sysbus WriteDoubleWord 0x24000000 0x1' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x2' "${pulse[@]}" 'echo "R-ISPRA"' 'sysbus ReadDoubleWord 0xE000E200' 'echo "R-LISR"' 'sysbus ReadDoubleWord 0x40020000' \
      'sysbus WriteDoubleWord 0x40020010 0x410' 'echo "R-ISPRB"' 'sysbus ReadDoubleWord 0xE000E200'
    check "tcie: TCIE set after a transfer ended with TCIF pending raises the stream's interrupt at once (Table 116 p658), through the guard's line; the run passes" \
      "passed tcie && [ \$(( \$(readout tcie ISPRA) >> 11 & 1 )) = 0 ] && [ \"\$(readout tcie LISR)\" = 0x00000020 ] && [ \$(( \$(readout tcie ISPRB) >> 11 & 1 )) = 1 ]" ;;
  circhi)
    # TVI-WO-1303a (adversarial pass): a high stream, DMA1 stream 7 (HISR/HIFCR, group at bit 22: HTIF7 bit 26, TCIF7 bit 27,
    # p660-661; IRQ 47, ISPR1 bit 15), circular, NDT = 4, HTIE: two requests set HTIF7; HIFCR clears it; two more wrap.
    run_case circhi - "$clk" 'sysbus WriteDoubleWord 0x4002081C 0x29' 'sysbus WriteDoubleWord 0x400200C0 0x24000000' 'sysbus WriteDoubleWord 0x400200C4 0x38001900' \
      'sysbus WriteDoubleWord 0x400200BC 0x4' 'sysbus WriteDoubleWord 0x400200B8 0x508' 'sysbus WriteDoubleWord 0x400200B8 0x509' \
      'sysbus WriteDoubleWord 0x24000000 0x1' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x2' "${pulse[@]}" 'echo "R-HISR2"' 'sysbus ReadDoubleWord 0x40020004' 'echo "R-ISPR1"' 'sysbus ReadDoubleWord 0xE000E204' \
      'sysbus WriteDoubleWord 0x4002000C 0x4000000' 'echo "R-HISRC"' 'sysbus ReadDoubleWord 0x40020004' \
      'sysbus WriteDoubleWord 0x24000000 0x3' "${pulse[@]}" 'sysbus WriteDoubleWord 0x24000000 0x4' "${pulse[@]}" 'echo "R-HISR4"' 'sysbus ReadDoubleWord 0x40020004' 'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x400200BC'
    check "circhi: DMA1 stream 7, circular: HTIF7 at the half in HISR (bit 26) with IRQ 47 pending, cleared by HIFCR's CHTIF7; the wrap sets TCIF7 (bit 27) and reloads NDT (p660-661, p647); the run passes" \
      "passed circhi && [ \"\$(readout circhi HISR2)\" = 0x04000000 ] && [ \$(( \$(readout circhi ISPR1) >> 15 & 1 )) = 1 ] && [ \"\$(readout circhi HISRC)\" = 0x00000000 ] && [ \"\$(readout circhi HISR4)\" = 0x08000000 ] && [ \"\$(readout circhi NDTR)\" = 0x00000004 ]" ;;
  circrec)
    # TVI-WO-1303a (adversarial pass): dma1 recorded: CIRC cleared on a running circular stream records a would-refuse
    # (TVI-DMA-CIRC), and the access goes on with CIRC kept, as the twin cannot say what silicon does with it.
    PLATFORM_SED='/^tviburiDma1:$/{n;s/enforcing/recorded/}' run_case circrec - "$clk" 'sysbus WriteDoubleWord 0x40020800 0x29' \
      'sysbus WriteDoubleWord 0x40020018 0x24000000' 'sysbus WriteDoubleWord 0x4002001C 0x38001900' 'sysbus WriteDoubleWord 0x40020014 0x4' \
      'sysbus WriteDoubleWord 0x40020010 0x500' 'sysbus WriteDoubleWord 0x40020010 0x501' 'sysbus WriteDoubleWord 0x40020010 0x401' \
      'echo "R-CR"' 'sysbus ReadDoubleWord 0x40020010'
    check "circrec: dma1 recorded: CIRC cleared on a running circular stream records one would-refuse (TVI-DMA-CIRC) and CR keeps CIRC (reads 0x501); never a pass at the check" \
      "[ \$rc = 1 ] && [ \"\$(grep -c '\"tviburi\":\"would-refuse\".*TVI-DMA-CIRC' '$work/circrec/renode-log.txt')\" = 1 ] && [ \"\$(readout circrec CR)\" = 0x00000501 ]" ;;
  minc)
    # TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z item 1): MINC's row records only where the stock model's wrong path is taken
    # (TVI-DMA-MINC), never for a value. dma1 enforcing: S0 takes it (memory to a fixed memory address, MINC = 0, NDT = 4);
    # S1 (NDT = 1), S2 (MINC = 1) and S3 (PINC = 1 into memory) do not. dma2 recorded: S0 would take it, but its EN write
    # refuses (TVI-DMA-HALF, HTIE = 1), so no record. M2P requests 46, 42 and 72 (usart23, usart6); S0 and S1 are disabled to free 46 and 42 (TVI-DMA-SHARED otherwise).
    st() { printf 'sysbus WriteDoubleWord 0x%08X %s' $(($1 + 0x10 + 0x18 * $2 + $3)) "$4"; }
    on() { # on <dma base> <stream> <dmamux channel> <request> <PAR> <NDT> <CR without EN>
      printf '%s\n' "sysbus WriteDoubleWord $(printf 0x%08X $((0x40020800 + 4 * $3))) $4" "$(st $1 $2 8 $5)" "$(st $1 $2 12 0x38001900)" \
        "$(st $1 $2 4 $6)" "$(st $1 $2 0 $7)" "$(st $1 $2 0 $(printf 0x%X $(($7 | 1))))"
    }
    mapfile -t m < <(on 0x40020000 0 0 46 0x38001000 4 0x40; echo "$(st 0x40020000 0 0 0x40)"; on 0x40020000 1 1 42 0x38001000 1 0x40
      echo "$(st 0x40020000 1 0 0x40)"; on 0x40020000 2 2 72 0x38001000 4 0x440; on 0x40020000 3 3 46 0x38001000 4 0x240; on 0x40020400 0 8 42 0x38001000 4 0x48)
    PLATFORM_SED='/^tviburiDma2:$/{n;s/enforcing/recorded/}' run_case minc - "$clk" "${m[@]}"
    mincs() { python3 -I -c '
import json, sys
recs = [json.loads(l[l.index("{\"tviburi\""):]) for l in open(sys.argv[1]) if "{\"tviburi\"" in l]
a = [(r["peripheral"], r["field"], r.get("path")) for r in recs if r["tviburi"] == "acknowledged" and r["field"].endswith(".MINC")]
w = [r["rule"] for r in recs if r["tviburi"] in ("would-refuse", "refusal")]
sys.exit(0 if len(a) == 1 and "dma1" in a[0][0].lower() and a[0][1:] == ("DMA_S0CR.MINC", "TVI-DMA-MINC") and w == ["TVI-DMA-HALF"] else 1)
' "$work/minc/renode-log.txt"; }
    check "minc: MINC records at its path only: dma1 S0 (M2P, MINC = 0, NDT = 4, to memory at a fixed address) records one acknowledged DMA_S0CR.MINC naming TVI-DMA-MINC; NDT = 1, MINC = 1 and PINC = 1 into memory record none; on recorded dma2 an EN write that refuses (TVI-DMA-HALF, the run's only would-refuse) records none" \
      "[ \$rc = 1 ] && mincs" ;;
  reflect)
    # TVI-WO-1305 (ruled 2026-11-24T19:13Z): the suspension reaches the stock STM32DMA's private members by reflection; a
    # Renode build without one must refuse by name, never pass silently. Planted: a copy of the tree whose guard asks for a
    # member that does not exist.
    rsrc=$work/src-reflect; rm -rf "$rsrc"; mkdir -p "$rsrc"; cp -r "$src/." "$rsrc"
    sed -i 's/GetField("transferCompleteIrqStatus", Private)/GetField("transferCompleteIrqStatusPlanted", Private)/' "$rsrc/model/GuardedSTM32DMA.cs"
    grep -q 'transferCompleteIrqStatusPlanted' "$rsrc/model/GuardedSTM32DMA.cs" || { echo "reflect: the plant did not apply" >&2; exit 2; }
    tested=$src; src=$rsrc; run_case reflect - "$clk" 'sysbus ReadDoubleWord 0x40020010'; src=$tested
    check "reflect: with a stock STM32DMA member the suspension needs missing (planted), every DMA access refuses TVI-DMA-CONFIG, unmodeled, naming the members: Renode drift is a refusal, never a silent pass" \
      "[ \$rc = 3 ] && first reflect 'r[\"rule\"] == \"TVI-DMA-CONFIG\" and r[\"kind\"] == \"unmodeled\" and \"transferCompleteIrqStatus\" in r[\"condition\"]'" ;;
  regen)
    rc=0; container -v "$src:/repo:ro,Z" "$IMAGE" python3 -I /repo/tests/1303/fields.py > "$work/fields.cs" || rc=$?   # in the pinned image (TVI-WO-1316, RUL-14 as amended (a))
    check "regen: the guard's Fields table regenerates from tests/1303/fields.py, byte for byte (RUL-16)" \
      "[ \$rc = 0 ] && sed -n '/^        private static readonly Row\[\] Fields =$/,/^        };$/p' '$src/model/GuardedSTM32DMA.cs' | sed '1,2d;\$d' | cmp -s - '$work/fields.cs'" ;;
  *) echo "unknown case: $t" >&2; exit 2 ;;
  esac
done

echo "$fails failed"
[ $fails = 0 ]
