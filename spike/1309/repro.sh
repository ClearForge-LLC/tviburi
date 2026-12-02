#!/usr/bin/env bash
# spike/1309/repro.sh [CASE...] — TVI-WO-1309 stage (1): the audit's planted inputs for F2, F3 and F4, on main's tree as committed.
# One container per case (tests/1300/rcc.sh's shape): build the release, the check and (for a firmware case) the planted firmware,
# run Renode on the case's monitor script with stdin held (scripts/renode-held), then tools/tviburi-check on the log. Outputs in
# $TVIBURI_SCRATCH/repro.XXXXXX/<case>. Each case prints its records and the probes' lines; RESULTS.md reads them.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tvi-1309}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/repro.XXXXXX")
src=$work/src; mkdir "$src"; git -C "$here" archive HEAD | tar -x -C "$src"
# PROBE=1: the stage (1) probes patched into this copy (spike/1309/probe/patch.py, from the working tree).
[ -z "${PROBE:-}" ] || python3 -I "$here/spike/1309/probe/patch.py" "$src" >"$work/patch.txt"
container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }

# The board with the PWR restatement appended (tests/1308/pwr.sh's platform), for F4's second half.
{ sed -e 's#^using "\./#using "/repo/model/#' "$src/model/tviburi-nucleo-h753zi.repl"; echo; cat "$src/model/stm32h7-pwr-restate.repl"
  printf '\ntviburiPwr:\n    mode: "enforcing"\n    revision: "V"\n'; } > "$work/board-pwr.repl"

run_case() { # run_case <name> <platform: board|pwr> <firmware file or -> <cfg path or -> <monitor lines...>
  local name=$1 plat=$2 fw=$3 cfg=$4; shift 4
  mkdir -p "$work/$name"
  {
    if [ "$plat" = pwr ]; then cp "$work/board-pwr.repl" "$work/$name/platform.repl"
      sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    elif [ "$plat" = stockrcc ]; then cp "$here/spike/1309/stock-rcc.repl" "$work/$name/platform.repl"
      sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    else echo "include @/repo/scripts/prelude.resc"; fi
    [ "$fw" = - ] || { echo "sysbus LoadELF @/out/fw.elf"; echo "cpu VectorTableOffset 0x08000000"; }
    printf '%s\n' "$@"
    echo 'echo "TVIBURI-END"'
    echo quit
  } > "$work/$name/run.resc"
  local rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home CARGO_BUILD_JOBS=6
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    if [ "$1" != - ]; then
      rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 --cfg "path=\"$2\"" \
        -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf "/repo/firmware/$1" 2>/out/rustc.err || exit 91
    fi
    /repo/scripts/renode-held 180 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards) $3
  ' _ "$fw" "$cfg" "$([ "$plat" = pwr ] && echo pwr)" </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "=== $name ($plat, $fw $cfg): exit $rc"
  grep -E '^(CHECK|PROBLEM|renode-exit)' "$work/$name.stdout" || true
  python3 -I -c '
import json, sys
for l in open(sys.argv[1]):
    if l.startswith("REFUSAL "):
        r = json.loads(l[8:]); print("  REC", r["peripheral"], r["rule"], r["kind"], "|", r["bit"], "|", r["condition"][:160])
' "$work/$name.stdout"
  grep -E '^(Q|PIN) ' "$work/$name/renode.out" | sed 's/^/  /' || true
  grep -ho 'TVIBURI-PROBE .*' "$work/$name/renode-log.txt" | cut -c1-220 | sed 's/^/  /' || true
}

# Probes. Every pin that is not analog, on every port, by the GPIO guard's own query (WhichSignal, DS12117 Rev 10 Table 9).
pins="python \"m=self.Machine; print(chr(10).join(['PIN P%s%d %s' % (p, i, s) for p in 'ABCDEFGHIJK' for i in range(16) for s in [str(m['sysbus.gpioPort' + p].WhichSignal(i))] if not s.startswith('analog')]))\""
q() { echo "python \"print('Q $1 ' + str(self.Machine['sysbus.rcc'].QueryKernelClock('$1')))\""; }
run='emulation RunFor "0.001"'
W() { echo "sysbus WriteDoubleWord $1 $2"; }

for t in ${*:-f2spi f2usart f2i2c f3 f3mux f4 f4pwr f4vos3}; do
  case $t in
  # F2: SPI1 started correctly ("clocked", tests/1300/rcc.sh), its pins never routed.
  f2spi) run_case f2spi board rcc.rs clocked "$run" "$pins" "$(q spi1)" ;;
  # f2spixfer (ruled 2026-12-02T08:02Z): f2spi, then a transfer. clocked leaves SPI1_CR1 = SSI | SPE (0x1001) and CFG2 = MASTER | SSM
  # (full duplex); one byte into TXDR (an 8-bit write: a 32-bit one is TVI-SPI-WIDTH), then CR1 = SSI | CSTART | SPE (0x1201): "The master at full duplex ... starts to communicate
  # when the SPI is enabled, the CSTART bit is set and the TxFIFO is not empty" (RM0433 Rev 9 p2172). f2spi stays the case where
  # SPE alone, with no pin routed, says nothing.
  f2spixfer) run_case f2spixfer board rcc.rs clocked "$run" "sysbus WriteByte 0x40013020 0xA5" "$(W 0x40013000 0x00001201)" "$run" "$pins" "$(q spi1)" ;;
  # F2: a USART and an I2C started as their suites' passing paths ("config"; "anfoff", which needs no device), pins never routed.
  f2usart) run_case f2usart board usart.rs config "$run" "$pins" "$(q usart1)" "$(q usart2)" "$(q usart3)" ;;
  f2i2c) run_case f2i2c board i2c.rs anfoff "$run" "$pins" "$(q i2c1)" "$(q i2c2)" ;;
  # F3, the audit's input in its order: HSI (64 MHz), DIVM2 = 32 (reset), DIVN2 field 3 (VCO 2 MHz x 4 = 8 MHz), DIVP2EN (reset 1),
  # PLL2ON, SPI123SEL = 001, then SPI1 enabled (SSI before MASTER, so no mode fault) and started, and one frame sent.
  # f3mux: the same with PLL1 running in range first (HSI / 32 x 200 = 400 MHz VCO), so SPI123SEL's mux can leave pll1_q_ck (p371-372).
  f3|f3mux) pre=(); [ $t = f3mux ] && pre=("$(W 0x58024430 0x010100C7)" "$(W 0x58024400 0x01000001)")
     run_case $t board - - "${pre[@]}" "$(W 0x58024438 0x01010203)" "$(W 0x58024400 $([ $t = f3mux ] && echo 0x05000001 || echo 0x04000001))" \
        "$(W 0x58024450 0x00001000)" "$(W 0x580244F0 0x00001000)" "$(W 0x40013000 0x00001000)" "$(W 0x40013008 0x00070007)" \
        "$(W 0x4001300C 0x04400000)" "$(W 0x40013000 0x00001001)" "$(W 0x40013000 0x00001201)" 'sysbus WriteByte 0x40013020 0xA5' "$run" "$(q spi1)" ;;
  # F4, the audit's input: sys_ck 400 MHz (HSI / DIVM1 4 = 16 MHz, RGE 8-16, DIVN1 50, DIVP1 /2), AHB 200 (HPRE /2), every APB 200,
  # flash LATENCY 2 with WRHIGHFREQ 10 (Table 17 at VOS1). Then USART1 and SPI1 clocked on their APBs.
  # f4vos3: on the PWR board, the supply configuration written first (PWR_CR3 = 0x02, LDOEN; ACTVOSRDY after 1 ms), VOS left at reset's
  # Scale 3: then p210's limits judge the same clocks.
  f4|f4pwr|f4vos3) p=board; pre=(); [ $t = f4 ] || p=pwr; [ $t = f4vos3 ] && pre=("$(W 0x5802480C 0x00000002)" "$run")
     run_case $t $p - - "${pre[@]}" "$(W 0x52002000 0x00000022)" "$(W 0x58024418 0x00000008)" "$(W 0x5802441C 0x00000000)" "$(W 0x58024420 0x00000000)" \
        "$(W 0x58024428 0x02020040)" "$(W 0x5802442C 0x01FF000C)" "$(W 0x58024430 0x01010231)" "$(W 0x58024400 0x01000001)" \
        "$(W 0x58024410 0x00000003)" "$(W 0x580244F0 0x00001010)" "$run" "$(q spi1)" "$(q usart1)" ;;
  p18)   # P18: each guard's runtime lookup of its RCC by name, with the rcc stock: one read of each guarded peripheral
    run_case p18 stockrcc - - 'sysbus ReadDoubleWord 0x40013000' 'sysbus ReadDoubleWord 0x40011000' 'sysbus ReadDoubleWord 0x40005400' \
      'sysbus ReadDoubleWord 0x58026000' 'sysbus WriteDoubleWord 0x40011000 0x1' 'sysbus WriteDoubleWord 0x40005400 0x1' \
      'sysbus WriteDoubleWord 0x40013000 0x1' 'emulation RunFor "0.0001"'
    grep -hnE 'Exception|InvalidCast|TryGetByName' "$work/p18/renode.out" "$work/p18/renode-log.txt" | cut -c1-240 | sort -u | head -20 | sed 's/^/  /' || true ;;
  p18usart|p18i2c|p18adc)   # P18 per guard: one access to that guard alone, the rcc stock
    case $t in p18usart) a=0x40011000 ;; p18i2c) a=0x40005400 ;; p18adc) a=0x58026000 ;; esac
    run_case $t stockrcc - - "sysbus ReadDoubleWord $a" "sysbus WriteDoubleWord $a 0x1" 'emulation RunFor "0.0001"'
    grep -h 'renode-exit' "$work/$t.stdout" | sed 's/^/  /'
    grep -hE 'InvalidCast|at Antmicro.Renode.Peripherals.Tviburi' "$work/$t/renode.out" | cut -c1-200 | sort -u | head -6 | sed 's/^/  /' || true ;;
  *) echo "unknown case $t" >&2; exit 2 ;;
  esac
done
echo "work: $work"
