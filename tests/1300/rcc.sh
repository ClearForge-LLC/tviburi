#!/usr/bin/env bash
# tests/1300/rcc.sh [SRC] — TVI-WO-1300's acceptance suite for the RCC guard, run on the host, as tests/spike.sh is.
# SRC defaults to a `git archive HEAD` export, so what is tested is what is committed. Each case is one container in
# the pinned tools image (tests/spike.sh's IMAGE), with no network and the source mounted read-only.
#   TVIBURI_TESTS="scar clocked ..."  run only these cases.
#   TVIBURI_CI=1                      plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed.
#
# TVI-WO-1300a: SPI1's guard asks the RCC guard's query at its own start (TVI-SPI-KERNEL) and for its enable at every
# access (TVI-SPI-ENABLE); the RCC guard refuses a write that stops a running SPI1's kernel clock (TVI-RCC-CLOCK). USART2
# has no guard yet, so its case still asks the query through a test-only hook (a hook is not a guard, RUL-07).
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="scar switch stuck stuck-nopwr ranstop percsi nrsfrom nrsto othermux clocked switched alias field pll divq pllref divm0 sw width read usart2 uncovered fields reset resetfwd spi1rst alias17c registrations hse16 recorded recordedfield recordedtwo hsesw ardupilot gen-s03 gen-hc16 oscclear oscsys rsrbyte misaligned ledger unenabled tim2 lost-pll lost-sel lost-en lost-osc lost-ckper stopped ckper-live blocked cfg2same sel5 divr pll1src kernelq spi1off cstart dma lost-alias adc3 unheld relost-sel relost-pll divr2rmw usart-lost usart-stopped usart-lost-en usart-othersel usart-unheld hse-none hse-declared adc rtcen rtcen-reset hse-zero onehome mco pllsrcon divmon f3 f3mux rangeonce f2spi f2spixfer pinsorder pinsorderrec pinsnoport pinsspe0 ackonce ackgate baselines hsidivf rmvf"
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/rcc.XXXXXX")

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
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# One container: build the check and (for a firmware case) the planted firmware, run Renode on the case's monitor
# script, then the check on the log with both guarded sources. Outputs in $work/<name>.
run_case() { # run_case <name> <firmware path or -> <monitor lines...>
  local name=$1 fw=$2; shift 2
  mkdir -p "$work/$name"
  {
    if [ -n "${PLATFORM_SED:-}${NOGPIO:-}${NOPWR:-}" ]; then   # the board with a sed script applied (TVI-WO-1300b; as tests/1305/usart.sh)
      # NOGPIO=1 (TVI-WO-1309 S4b, ruled 2026-12-04T04:06Z item 7): the board without its GPIO guards: the restatement's `using` line,
      # each tviburiGpioX block and the LEDs' and button's restatement onto them, so the stock ports stay (the RCC restatement
      # registers them, as a consumer's subset without the GPIO restatement does); and without the timer guards, whose restatement
      # routes their channels onto the GPIO guards (a subset without one is without the other).
      sed -e 's#^using "\./#using "/repo/model/#' -e "${PLATFORM_SED:-}" \
        -e "${NOGPIO:+\\#^using \"/repo/model/stm32h7-\(gpio\|timer\)-restate.repl\"\$#d; /^tviburiGpio[A-K]:\$/,/^\$/d; /^tviburiTimer[18]:\$/,+1d; /@ tviburiGpio/d; /-> tviburiGpio/d}" \
        -e "${NOPWR:+\\#^using \"/repo/model/stm32h7-pwr-restate.repl\"\$#d; /^tviburiPwr:\$/,/^    revision:/d}" \
        "$src/model/tviburi-nucleo-h753zi.repl" > "$work/$name/platform.repl"
      sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    elif [ -n "${PLATFORM:-}" ]; then   # a planted platform in place of the prelude's board
      sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @$PLATFORM#" "$src/scripts/prelude.resc"
    else
      echo "include @/repo/scripts/prelude.resc"
    fi
    [ "$fw" = - ] || { echo "sysbus LoadELF @/out/fw.elf"; echo "cpu VectorTableOffset 0x08000000"; }
    plant_lines "$fw" "$@"   # tests/1309/supply.sh: a monitor plant writes the supply, Scale 1 and DBP first (S3b)
    echo 'echo "TVIBURI-END"'
    echo "quit"
  } > "$work/$name/run.resc"
  rc=0
  local guards; guards=$("$src/scripts/guards"); [ -z "${NOGPIO:-}" ] || guards=$(printf '%s\n' $guards | grep -v '^gpioPort\|^timer[18]$' | tr '\n' ' ')
  [ -z "${NOPWR:-}" ] || guards=$(printf '%s\n' $guards | grep -vx pwr | tr '\n' ' ')   # TVI-WO-1314: the board without its PWR guard
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    if [ "$1" != - ]; then
      rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 --cfg "path=\"$1\"" \
        --check-cfg "cfg(path, values(\"clocked\",\"scar\",\"switch\",\"stuck\",\"switched\",\"alias\",\"field\",\"pll\",\"divq\",\"pllref\",\"divm0\",\"sw\",\"width\",\"read\",\"usart2\",\"ardupilot\",\"gen-s03\",\"gen-hc16\",\"unenabled\",\"lost-pll\",\"lost-sel\",\"lost-en\",\"lost-osc\",\"lost-ckper\",\"stopped\",\"ckper-live\",\"blocked\",\"cfg2same\",\"sel5\",\"divr\",\"usart-lost\",\"usart-stopped\",\"usart-lost-en\",\"usart-othersel\",\"hse-on\",\"adc\",\"rtcen\",\"f2spi\",\"f2spixfer\"))" \
        -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf /repo/firmware/rcc.rs || exit 91
    fi
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $2
  ' _ "$fw" "$guards" </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "--- $name ($fw): exit $rc"; grep -E '^(CHECK|PROBLEM)' "$work/$name.stdout" || true
}

records() { # records <name> <python expr over `recs`, the check's REFUSAL lines parsed>
  python3 -I -c '
import json, sys
recs = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL ")]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$work/$1.stdout" "$2"
}

. "$src/tests/console.sh"   # console, and has (TVI-WO-1322)
# notswitched <case> <peripheral...>: each one's query says its mux has not switched. The loop's misses are captured before
# they are judged (TVI-WO-1322): piped into `grep -q` under a `!`, two misses let grep exit at the first, the loop's next echo
# took SIGPIPE, and the check passed with misses present.
notswitched() { local n=$1 p m; shift; m=$(for p; do has "$n" -q "^Q $p: NOT running; the mux has not switched" || echo "miss $p"; done); [ -z "$m" ]; }

run='emulation RunFor "0.001"'
after='sysbus ReadDoubleWord 0x20000104'
qspi='python "print(\"Q \" + str(self.Machine[\"sysbus.rcc\"].QueryKernelClock(\"spi1\")))"'

rule_bits() { # rule_bits <name>: each refusal's rule and bit, one per line
  python3 -I -c 'import json, sys; print("\n".join(r["rule"] + " " + r["bit"] for r in (json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL "))))' "$work/$1.stdout"
}

acks() { # acks <name> <python expr>: TVI-WO-1309 S5. `a`, the check's ACKNOWLEDGED records in order; f(p), the fields of peripheral p's;
  # `live`, each guard's end `live` by name; `would`, the would-refuse rules in the log, in order
  python3 -I -c '
import json, re, sys
a = [json.loads(l[13:]) for l in open(sys.argv[1]) if l.startswith("ACKNOWLEDGED ")]
log = [m.groups() for m in (re.search(r"\] (\w+): (\{\"tviburi\".*)$", l.rstrip()) for l in open(sys.argv[2])) if m]
live = {n: json.loads(r)["live"] for n, r in log if r.startswith("{\"tviburi\":\"end\"")}
would = [json.loads(r)["rule"] for n, r in log if r.startswith("{\"tviburi\":\"would-refuse\"")]
f = lambda p: [r["field"] for r in a if r["peripheral"] == "sysbus." + p]
sys.exit(0 if eval(sys.argv[3]) else 1)
' "$work/$1.stdout" "$work/$1/renode-log.txt" "$2"
}

first_kernel() { # first_kernel <name> <python expr over r, the first refusal>
  records "$1" "len(recs) >= 1 and (lambda r: $2)(recs[0])"
}

for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
  onehome)
    # TVI-WO-1300c §2 (ruled 2026-11-26T04:03Z Q9): the RCC guard holds the overlay's only PLL and sys_ck frequency rule; the USART, ADC,
    # I2C and flash guards ask its KernelHz or BusHz. No other model file reads an RCC_PLL* register (PLLCKSELR 0x28, PLLCFGR 0x2C,
    # PLLxDIVR and PLLxFRACR 0x30-0x44, p398-410) or names a PLL rule's parts. Code lines only: a comment may cite the RCC.
    bad=$(for f in "$src"/model/*.cs; do [ "${f##*/}" = GuardedSTM32H7_RCC.cs ] && continue
      grep -nHiE 'ReadDoubleWord\((0x)?(28|2C|30|34|38|3C|40|44)\)|Pll[0-9]?(divr|cfgr|ckselr|fracr)Offset|\bVco\b|pllUntrusted|\bPll1\(|\bDIVN|\bdivn\b|DivmShift|HseFrequency|CsiFrequency|PLLCKSELR|RCC_PLL' "$f" | grep -vE '^[^:]*:[0-9]+: *//' || true; done)
    [ -z "$bad" ] || printf '%s\n' "$bad"
    check "onehome: no model file but the RCC guard's reads an RCC_PLL* register or holds a PLL or sys_ck rule (a VCO, DIVN, pllUntrusted, the HSE or CSI frequency): one home for the kernel clock's frequency (TVI-WO-1300c §2; ruled Q9)" '[ -z "$bad" ]' ;;
  scar)
    run_case scar scar "$run"
    check "scar: SPI1 started with SPI123SEL on pll1_q_ck and PLL1 off refuses at SPI1 (TVI-SPI-KERNEL), predicted-fault, naming the selector, the source and the pages" \
      "[ \$rc = 3 ] && first_kernel scar 'r[\"rule\"] == \"TVI-SPI-KERNEL\" and r[\"peripheral\"] == \"sysbus.spi1\" and r[\"kind\"] == \"predicted-fault\" and r[\"bit\"] == \"RCC_D2CCIP1R.SPI123SEL = 000\" and \"pll1_q_ck\" in r[\"condition\"] and \"PLL1ON = 0\" in r[\"condition\"] and \"p414\" in r[\"citation\"] and \"p371-372\" in r[\"citation\"] and r[\"access\"][\"pc\"] != \"none\"'" ;;
  switch)
    run_case switch switch "$run"
    check "switch: SPI123SEL to pll2_p_ck with PLL2 off: the mux cannot switch, predicted-fault (p371)" \
      "[ \$rc = 3 ] && first_kernel switch 'r[\"rule\"] == \"TVI-SPI-KERNEL\" and r[\"kind\"] == \"predicted-fault\" and \"has not switched from pll1_q_ck\" in r[\"condition\"] and \"pll2_p_ck\" in r[\"condition\"]'" ;;
  stuck)
    # TVI-WO-1314 (R-c): on revision V the mux left the never-run pll1_q_ck for per_ck (bench/results/2026-12-25.tsv rows R2, B7).
    run_case stuck stuck "$run" 'echo "TVIBURI-MARK-AFTER"' "$after" "$qspi"
    check "stuck (TVI-WO-1314 R-c): SPI123SEL to per_ck (running) while the input pll1_q_ck never ran, revision V: the mux switches, SPI1 starts on per_ck and passes (silicon: SCK at 250 kHz, rows R2, B7)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/stuck.stdout' && console stuck | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002' && has stuck -q '^Q spi1: running; per_ck: CKPERSEL = 00'"
    # The same order on revision Y, in this case so that rcc-stuck still holds p371-372's rule (mutants C01, C02).
    t=stuck-revy
    PLATFORM_SED='/^tviburiPwr:$/,${s/^    revision: "V"$/    revision: "Y"/}' run_case $t stuck "$run"
    check "$t (TVI-WO-1314 R-c): the stuck order on revision Y: the mux has not switched from pll1_q_ck, TVI-SPI-KERNEL, predicted-fault, as before (p371-372)" \
      "[ \$rc = 3 ] && first_kernel $t 'r[\"rule\"] == \"TVI-SPI-KERNEL\" and r[\"kind\"] == \"predicted-fault\" and r[\"bit\"] == \"RCC_D2CCIP1R.SPI123SEL = 100\" and \"has not switched from pll1_q_ck\" in r[\"condition\"] and \"per_ck\" in r[\"condition\"]'" ;;
  stuck-nopwr)
    # TVI-WO-1314 (R-c): only revision V was measured; with no PWR guard the revision is unknown: p371-372's rule stands.
    NOPWR=1 run_case $t stuck "$run"   # the stock pwr stub stays: it answers ready, so the firmware reaches SPI1's start
    check "$t (TVI-WO-1314 R-c): the stuck order on a board with no PWR guard: the mux has not switched from pll1_q_ck, TVI-SPI-KERNEL, predicted-fault, as before (p371-372)" \
      "[ \$rc = 3 ] && first_kernel $t 'r[\"rule\"] == \"TVI-SPI-KERNEL\" and r[\"kind\"] == \"predicted-fault\" and r[\"bit\"] == \"RCC_D2CCIP1R.SPI123SEL = 100\" and \"has not switched from pll1_q_ck\" in r[\"condition\"] and \"per_ck\" in r[\"condition\"]'" ;;
  percsi)
    # TVI-WO-1314 (R-c): the measured switch was to per_ck on hsi_ker_ck (CKPERSEL = 00). per_ck on csi_ker_ck (CSION, CKPERSEL
    # = 01, both inputs running, so per_ck switches) is unmeasured: SPI123SEL = 100 with pll1_q_ck never run keeps p371's rule.
    run_case percsi - 'sysbus WriteDoubleWord 0x58024400 0x00000081' 'sysbus WriteDoubleWord 0x5802444C 0x10000000' \
      'sysbus WriteDoubleWord 0x58024450 0x00004000' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$qspi"
    check "percsi (TVI-WO-1314 R-c): per_ck on csi_ker_ck, then SPI123SEL = 100 with pll1_q_ck never run, revision V: the mux has not switched (p371-372; only per_ck on hsi_ker_ck was measured)" \
      "[ \$rc = 0 ] && has percsi -q '^Q spi1: NOT running; the mux has not switched from pll1_q_ck'" ;;
  nrsfrom)
    # TVI-WO-1314 (R-c; review 2026-12-26T20:45Z): the exception is for a mux leaving pll1_q_ck, not any never-run input. With
    # pll1_q_ck never run, SPI123SEL = 100 switches (the measured order), 001 then switches to a running pll2_p_ck, PLL2 stops,
    # and 100 again: the mux has not switched from pll2_p_ck (p371-372). Monitor only; each step's query read by marker.
    run_case nrsfrom - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' 'sysbus WriteDoubleWord 0x58024450 0x00004000' 'echo "R-PER"' "$qspi" \
      'sysbus WriteDoubleWord 0x58024400 0x04000001' 'sysbus WriteDoubleWord 0x58024450 0x00001000' 'echo "R-PLL2"' "$qspi" \
      'sysbus WriteDoubleWord 0x58024400 0x00000001' 'sysbus WriteDoubleWord 0x58024450 0x00004000' 'echo "R-BACK"' "$qspi"
    check "nrsfrom (TVI-WO-1314 R-c): pll1_q_ck never run, SPI123SEL to per_ck (switches), to a running pll2_p_ck (switches), PLL2 stopped, then to per_ck again, revision V: the mux has not switched from pll2_p_ck (p371-372; the exception leaves pll1_q_ck only)" \
      "[ \$rc = 0 ] && c=\$(console nrsfrom) && [[ \$(grep -A1 -x R-PER <<<\"\$c\" | tail -n1) == 'Q spi1: running; per_ck: '* ]] && [[ \$(grep -A1 -x R-PLL2 <<<\"\$c\" | tail -n1) == 'Q spi1: running; pll2_p_ck: '* ]] && [[ \$(grep -A1 -x R-BACK <<<\"\$c\" | tail -n1) == 'Q spi1: NOT running; the mux has not switched from pll2_p_ck '* ]]" ;;
  nrsto)
    # TVI-WO-1314 (R-c; review 2026-12-26T20:45Z): the exception is for the switch to per_ck only. With pll1_q_ck never run and
    # PLL2 running (DIVP2EN is set at reset), SPI123SEL = 001: the mux has not switched from pll1_q_ck to pll2_p_ck (p371-372).
    run_case nrsto - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' 'sysbus WriteDoubleWord 0x58024400 0x04000001' \
      'sysbus WriteDoubleWord 0x58024450 0x00001000' 'echo "R-PLL2"' "$qspi"
    check "nrsto (TVI-WO-1314 R-c): pll1_q_ck never run, PLL2 running, SPI123SEL to pll2_p_ck, revision V: the mux has not switched from pll1_q_ck (p371-372; the exception is to per_ck only)" \
      "[ \$rc = 0 ] && c=\$(console nrsto) && [[ \$(grep -A1 -x R-PLL2 <<<\"\$c\" | tail -n1) == 'Q spi1: NOT running; the mux has not switched from pll1_q_ck ('*') to pll2_p_ck ('* ]]" ;;
  ranstop)
    # TVI-WO-1314 (R-c): pll1_q_ck ran (PLL1 on, DIVQ1EN set at reset), then stopped, before the per_ck write: the exception is for
    # an input that never ran; a run before a machine Reset counts too (the flag is kept, as RMVF is). Unmeasured: the old rule.
    run_case ranstop - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x58024400 0x00000001' \
      'sysbus WriteDoubleWord 0x58024450 0x00004000' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$qspi" 'echo "R-RESET"' \
      'machine Reset' 'sysbus WriteDoubleWord 0x58024450 0x00004000' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$qspi"
    check "ranstop (TVI-WO-1314 R-c): pll1_q_ck ran and stopped, then SPI123SEL = 100: the mux has not switched (p371-372), and again after a machine Reset, which keeps that it ran" \
      "[ \$rc = 0 ] && [ \$(console ranstop | grep -c '^Q spi1: NOT running; the mux has not switched from pll1_q_ck') = 2 ]" ;;
  othermux)
    # TVI-WO-1314 (R-c): the six other muxes keep p371-372's rule. RNGSEL's and ADCSEL's reset inputs (hsi48_ck, pll2_p_ck) are off
    # from reset and have never run: a running target still waits. CKPERSEL (hsi_ker_ck, HSION = 1 from reset, p385), I2C123SEL
    # (rcc_pclk1), USART16SEL (rcc_pclk2) and USART234578SEL (rcc_pclk1) start on an input that runs, so no never-run switch exists
    # for them: their check is that a switch to a source that is off still waits.
    qs=(); for p in rng adc12 i2c1 usart1 usart2; do qs+=("python \"print(\\\"Q \\\" + str(self.Machine[\\\"sysbus.rcc\\\"].QueryKernelClock(\\\"$p\\\")))\""); done
    run_case othermux - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x58024454 0x00000100' \
      'sysbus WriteDoubleWord 0x58024458 0x00020000' 'sysbus WriteDoubleWord 0x580244DC 0x00000040' 'sysbus WriteDoubleWord 0x580244D8 0x00000020' \
      'sysbus WriteDoubleWord 0x5802444C 0x10000000' \
      'sysbus WriteDoubleWord 0x58024454 0x00001109' 'sysbus WriteDoubleWord 0x580244E8 0x00220000' 'sysbus WriteDoubleWord 0x580244F0 0x00000010' "${qs[@]}"
    check "othermux (TVI-WO-1314 R-c): RNGSEL from the never-run hsi48_ck to pll1_q_ck (running) and ADCSEL from the never-run pll2_p_ck to per_ck (running) have not switched; I2C123SEL, USART16SEL and USART234578SEL to sources that are off wait, and per_ck (CKPERSEL to csi_ker_ck, CSI off) waits: p371-372 for each" \
      "[ \$rc = 0 ] && notswitched othermux rng adc12 i2c1 usart1 usart2 && console othermux | grep '^Q adc12:' | grep -q \"per_ck's mux has not switched from hsi_ker_ck to csi_ker_ck\""
    ;;
  clocked)
    run_case clocked clocked "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "clocked: PLL1 started, SPI1 starts on pll1_q_ck: a pass, the firmware past its last write" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/clocked.stdout' && console clocked | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  f2spi)
    run_case f2spi f2spi "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "f2spi (TVI-WO-1309 S4b, F2; ruled 2026-12-02T08:02Z): SPI1 started (SPE) with SCK, MISO and MOSI on no pin passes, no record: SPE alone says nothing, for the master communicates only at CSTART (p2172)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/f2spi.stdout' && console f2spi | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  f2spixfer)
    run_case f2spixfer f2spixfer "$run"
    check "f2spixfer (TVI-WO-1309 S4b, F2: the audit's planted transfer): f2spi, then a byte into TXDR and CSTART with SPE refuses at the CR1 write, TVI-SPI-PINS, unmodeled, naming SPI1_SCK, SPI1_MISO and SPI1_MOSI, Table 9 p89 and p2172, at the firmware's PC" \
      "[ \$rc = 3 ] && records f2spixfer 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-PINS\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"CR1.CSTART = 1\" and \"SPI1_SCK, SPI1_MISO, SPI1_MOSI on no pin\" in recs[0][\"condition\"] and \"Table 9 p89\" in recs[0][\"citation\"] and \"p2172\" in recs[0][\"citation\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  pinsspe0)
    # TVI-WO-1309 S5 (the nit from #92's review): recorded, SPE and CSTART set in one write from SPE = 0, clocked, pins unrouted.
    # CSTART with SPE = 0 before the write is TVI-SPI-ORDER's and starts no transfer, so its pins are not judged: ORDER alone.
    PLATFORM=/repo/tests/1300/recorded.repl run_case pinsspe0 - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' \
      'sysbus WriteDoubleWord 0x40013000 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x00001201'
    check "pinsspe0 (TVI-WO-1309 S5): recorded, SPE and CSTART in one write from SPE = 0 (pins unrouted) records TVI-SPI-ORDER alone: CSTART with SPE = 0 starts no transfer, so TVI-SPI-PINS does not judge it" \
      "python3 -I -c '
import json, re, sys
recs = [json.loads(m.group(1)) for m in (re.search(r\"\\] spi1: (\\{\\\"tviburi\\\":\\\"(?:refusal|would-refuse)\\\".*)\$\", l.rstrip()) for l in open(sys.argv[1])) if m]
sys.exit(0 if [r[\"rule\"] for r in recs] == [\"TVI-SPI-ORDER\"] else 1)
' '$work/pinsspe0/renode-log.txt'" ;;
  ackonce)
    # TVI-WO-1309 S5 (ruled 2026-12-06T04:17Z): the acknowledged record, enforcing. SPI1 clocked; CFG1 written with its reset value
    # (DSIZE 7, CRCSIZE 7: the twin's copy) records nothing; TXDMAEN set records SPI_CFG1.TXDMAEN once, against the twin's reset 0,
    # and its second write nothing; SPI1RST resets the guard (and re-takes the baseline), and TXDMAEN set again records nothing: a
    # reset does not re-arm it. Then SPE (SPI_CR1.SPE), a TXDR byte (stock-wrong; TXDR is write-only, its value at reset taken as
    # 0, unread) and IFCR.SUSPC (write-only too). The end record counts four. TVI-WO-1314 (ruled 10:00Z): the plant's VOSRDY
    # wait (tests/1309/scale1.resc) starts the machine, as a board's firmware does, so each end record names its live links.
    run_case ackonce - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' \
      'sysbus WriteDoubleWord 0x40013008 0x00070007' 'sysbus WriteDoubleWord 0x40013008 0x00078007' 'sysbus WriteDoubleWord 0x40013008 0x00078007' \
      'sysbus WriteDoubleWord 0x58024498 0x00001000' 'sysbus WriteDoubleWord 0x58024498 0x00000000' 'sysbus WriteDoubleWord 0x40013008 0x00078007' \
      'sysbus WriteDoubleWord 0x40013000 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x00001001' \
      'sysbus WriteByte 0x40013020 0xA5' 'sysbus WriteDoubleWord 0x40013018 0x00000800'
    check "ackonce (TVI-WO-1309 S5): a field written with the twin's reset value records nothing; a field set records once (SPI_CFG1.TXDMAEN, reset twin 0), never again, not after SPI1RST; SPE, a TXDR byte and IFCR.SUSPC (write-only: 0, unread) record once each; spi1's end counts acknowledged=4" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/ackonce.stdout' && acks ackonce 'f(\"spi1\") == [\"SPI_CFG1.TXDMAEN\", \"SPI_CR1.SPE\", \"SPI_TXDR.TXDR\", \"SPI_IFCR.SUSPC\"] and [(r[\"value\"], r[\"reset\"], r[\"reset_value\"]) for r in a if r[\"field\"] == \"SPI_CFG1.TXDMAEN\"] == [(\"1\", \"twin\", \"0\")] and [(r[\"value\"], r[\"reset\"][:12]) for r in a if r[\"field\"] == \"SPI_TXDR.TXDR\"] == [(\"0xA5\", \"0, not read:\")] and live[\"spi1\"] == \"rcc=held acknowledged=4\" and \"RCC_APB2RSTR.SPI1RST\" in f(\"rcc\") and len(f(\"rcc\")) == 2 and live[\"rcc\"] == \"pwr=guard acknowledged=2\"'" ;;
  rmvf)
    # TVI-WO-1309 S6b (ruled 2026-12-20T18:46Z item 2): RSR read while software left RMVF at 1 refuses TVI-RCC-RMVF, unmodeled (the
    # stock model reads it 0, silicon 1, p451). Recorded, so each refusal is recorded and the run goes on. Controls: RMVF written 0
    # again, then read; a byte read of bits 7:0 and a byte write to them (RMVF kept). Refused: the alias read, a half-word of
    # 31:16, and a read after a machine reset (a system reset keeps RMVF: Table 65 p450, power-on reset only; TVI-WO-1309 S7, 1309-F18).
    PLATFORM=/repo/tests/1300/recorded.repl run_case rmvf - 'sysbus WriteDoubleWord 0x580244D0 0x00010000' 'sysbus WriteDoubleWord 0x580244D0 0x0' 'sysbus ReadDoubleWord 0x580244D0' \
      'sysbus WriteDoubleWord 0x580244D0 0x00010000' 'sysbus ReadByte 0x580244D0' 'sysbus ReadDoubleWord 0x58024530' \
      'sysbus WriteByte 0x580244D0 0x00' 'sysbus ReadWord 0x580244D2' 'machine Reset' 'sysbus ReadDoubleWord 0x580244D0'
    check "rmvf: recorded, RSR read with RMVF left at 1 records TVI-RCC-RMVF at the alias read, at the half-word read of bits 31:16 and at a read after a machine reset (a system reset, 1309-F18), and at nothing else (RMVF cleared by software; a byte read of bits 7:0; a byte write that keeps RMVF)" \
      "[ \$rc = 1 ] && acks rmvf 'would == [\"TVI-RCC-RMVF\", \"TVI-RCC-RMVF\", \"TVI-RCC-RMVF\"]'" ;;
  ackgate)
    # TVI-WO-1309 S5: a write a rule refused records no acknowledged field, in recorded mode too, where it goes on to the stock
    # model: in each of the seven guards with stock-wrong or acknowledged rows, one would-refused write that also sets such a field.
    PLATFORM_SED='s/mode: "enforcing"/mode: "recorded"/; $a tviburiUsart1:\n    mode: "recorded"\ntviburiI2c1:\n    mode: "recorded"' \
    run_case ackgate - 'sysbus WriteDoubleWord 0x580244D8 0x00000001' 'sysbus WriteDoubleWord 0x580244E0 0x00000001' \
      'sysbus WriteDoubleWord 0x580244F0 0x00001011' 'sysbus WriteDoubleWord 0x580244E8 0x00200000' \
      'sysbus WriteDoubleWord 0x58024410 0x01408000' 'sysbus WriteDoubleWord 0x40013008 0x00478007' 'sysbus WriteDoubleWord 0x40011000 0x00004040' \
      'sysbus WriteDoubleWord 0x40005400 0x00100002' 'sysbus WriteDoubleWord 0x40020024 0x000000A2' 'sysbus WriteDoubleWord 0x5802000A 0x0000FFFF' \
      'sysbus WriteByte 0x4001002C 0x05'
    # TVI-WO-1309 S6b: the TIM1 leg was a PSC byte; PSC now refuses at its path (TVI-TIM-PSC) and records no value, so the leg sets
    # ARR, a row the value trigger still records (0xFF05, reset 0xFFFF), and S5-11 still has a field to record.
    check "ackgate (TVI-WO-1309 S5): recorded, each guard's would-refused write (RCC MCO1, SPI CRCEN, USART CMIE, I2C SMBHEN, DMA FEIE, a misaligned GPIO word, a TIM1 byte) records no acknowledged field it sets (TIMPRE, TXDMAEN, TCIE, TXIE, FTH, OSPEEDR, ARR); the passing enables do" \
      "acks ackgate 'all(w in would for w in (\"TVI-RCC-FIELD\", \"TVI-SPI-FIELD\", \"TVI-USART-FIELD\", \"TVI-I2C-FIELD\", \"TVI-DMA-FIELD\", \"TVI-GPIO-WIDTH\", \"TVI-TIM-WIDTH\")) and \"RCC_AHB1ENR.DMA1EN\" in f(\"rcc\") and not set(r[\"field\"] for r in a) & {\"RCC_CFGR.TIMPRE\", \"SPI_CFG1.TXDMAEN\", \"USART_CR1.TCIE\", \"I2C_CR1.TXIE\", \"DMA_S0FCR.FTH[1:0]\", \"GPIOx_OSPEEDR.OSPEEDR[15:0]\", \"TIMx_ARR.ARR[15:0]\"}'" ;;
  baselines)
    # TVI-WO-1309 S5 (ruled 2026-12-06T04:17Z): no baseline read with side effects. Each of the seven guards' registers that hold
    # stock-wrong or acknowledged rows, with how its value at reset is taken (read: `twin`; unread: `0`), as the guard reports it,
    # is exactly tests/1309/baselines.tsv, which cites for each read the stock source that shows it changes nothing. And the four
    # guards with no such rows (ADC, DMAMUX, flash, PWR) still have none, so none of them needs the trigger.
    bl=(); for g in spi1 rcc usart1 i2c1 dma1 gpioPortA timer1; do bl+=("echo \"BASELINES $g\"" "sysbus.$g AcknowledgedBaselines"); done
    run_case baselines - "${bl[@]}" 'include @/repo/tests/1309/reach.py'
    check "baselines (TVI-WO-1309 S5): each guard's baseline list is tests/1309/baselines.tsv's, every read cited to a stock read with no side effect but refreshing its cache, whose reach is the four surveyed places, by reflection (GPIO LCKR unread: its stock read moves the lock key sequence; I2C ISR off the list); ADC, DMAMUX, flash and PWR have no stock-wrong or acknowledged row" \
      "[ \$rc = 0 ] && console baselines > '$work/baselines.console' && python3 -I '$src/tests/1309/baselines.py' '$src' '$work/baselines.console'" ;;
  hsidivf)
    # TVI-WO-1309 S5 (ruled 2026-12-06T09:52Z, item 1): the baseline's read of RCC_CR refreshes the stock cache, whose HSIDIVF
    # (writable, provided as 1, cached 0 by the stock reset 0x01) sits under CR's change callback, PropagateClock (STM32H7_RCC.cs
    # L136, L158, L204). A write to RCC_CR with bit 5 = 0, before any CR read (the readout reads none: tests/1309/clocks.py), leaves
    # the clock state PropagateClock sets as main's: every registered peripheral's frequency and the SysTick's, measured on main
    # f2628dd with this case and held in tests/1309/hsidivf.expected. (The guard reads CR before every CR write reaches the stock
    # model, in main too: RefusedPllReference's KeptCr, model/GuardedSTM32H7_RCC.cs.)
    run_case hsidivf - 'echo "CLOCKS-BEFORE"' 'include @/repo/tests/1309/clocks.py' 'sysbus WriteDoubleWord 0x58024400 0x00000001' \
      'echo "CLOCKS-AFTER"' 'include @/repo/tests/1309/clocks.py'
    check "hsidivf (TVI-WO-1309 S5): a write to RCC_CR with bit 5 (HSIDIVF) = 0, before any CR read, leaves every clock PropagateClock sets as on main (tests/1309/hsidivf.expected)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/hsidivf.stdout' && console hsidivf | sed -n '/^CLOCKS-BEFORE\$/,\$p' | grep -x 'CLOCKS-BEFORE\|CLOCKS-AFTER\|CLOCK .*' | diff - '$src/tests/1309/hsidivf.expected'" ;;
  pinsnoport)
    # TVI-WO-1309 S4b (ruled 2026-12-04T04:06Z item 7): f2spixfer on the board without its GPIO guards: nothing to ask which signal a
    # pin carries, so the transfer refuses, TVI-SPI-PINS, unmodeled, "no guarded GPIO port to ask": a pass that judged nothing is
    # the silent default the northstar forbids.
    NOGPIO=1 run_case pinsnoport f2spixfer "$run"
    check "pinsnoport (TVI-WO-1309 S4b, ruled item 7): a transfer on a board with no guarded GPIO port refuses, TVI-SPI-PINS, unmodeled, 'no guarded GPIO port to ask', at the firmware's PC" \
      "[ \$rc = 3 ] && records pinsnoport 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-PINS\" and recs[0][\"kind\"] == \"unmodeled\" and \"no guarded GPIO port to ask\" in recs[0][\"condition\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  pinsorder|pinsorderrec)
    # TVI-WO-1309 S4b (P10): the pins are judged after the clock. SPI1 started (SPE) on a running pll1_q_ck, pins unrouted (SPE alone
    # says nothing), a byte into TXDR, PLL1 cleared under it (the RCC recorded, so the clear passes: TVI-RCC-CLOCK, would-refuse),
    # then CSTART: a transfer with no kernel clock and no pins. SPI1 enforcing (pinsorder): its clock's refusal alone; SPI1 recorded
    # too (pinsorderrec, the recorded platform): the clock's, then the pins'.
    if [ $t = pinsorder ]; then plat=; sed_='/^tviburiRcc:$/,/mode:/s/enforcing/recorded/'; else plat=/repo/tests/1300/recorded.repl; sed_=; fi
    PLATFORM=$plat PLATFORM_SED=$sed_ run_case $t - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' \
      'sysbus WriteDoubleWord 0x40013000 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x00001001' \
      'sysbus WriteByte 0x40013020 0xA5' 'sysbus WriteDoubleWord 0x58024400 0x00000001' 'sysbus WriteDoubleWord 0x40013000 0x00001201'
    want='"TVI-SPI-KERNEL"'; [ $t = pinsorderrec ] && want='"TVI-SPI-KERNEL", "TVI-SPI-PINS"'
    check "$t (TVI-WO-1309 S4b): a transfer start (CSTART with SPE) with no kernel clock and its pins unrouted: $([ $t = pinsorder ] && echo 'enforcing, TVI-SPI-KERNEL alone: the pins are judged after the clock, so one record per start' || echo 'recorded, TVI-SPI-KERNEL, then TVI-SPI-PINS (every rule per access, in order)')" \
      "python3 -I -c '
import json, re, sys
recs = [json.loads(m.group(1)) for m in (re.search(r\"\\] spi1: (\\{\\\"tviburi\\\":\\\"(?:refusal|would-refuse)\\\".*)\$\", l.rstrip()) for l in open(sys.argv[1])) if m]
sys.exit(0 if [r[\"rule\"] for r in recs] == [$want] and all(r[\"access\"][\"value\"] == \"0x1201\" for r in recs) else 1)
' '$work/$t/renode-log.txt'" ;;
  switched)
    run_case switched switched "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "switched: PLL1 running, then SPI123SEL to per_ck: the mux switches, a pass" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/switched.stdout' && console switched | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  alias)
    run_case alias alias "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "alias: SPI1EN through RCC_C1_APB2ENR (0x150) is the same register (p382): a pass" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/alias.stdout' && console alias | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  field)
    run_case field field "$run"
    check "field: SPI123SEL = 011 (I2S_CKIN, not modeled) refuses, TVI-RCC-FIELD, unmodeled" \
      "[ \$rc = 3 ] && first_kernel field 'r[\"rule\"] == \"TVI-RCC-FIELD\" and r[\"kind\"] == \"unmodeled\" and \"SPI123SEL\" in r[\"bit\"]'" ;;
  pll)
    run_case pll pll "$run"
    check "pll: DIVQ1EN cleared while PLL1 is on refuses, TVI-RCC-PLL, predicted-fault (p401)" \
      "[ \$rc = 3 ] && first_kernel pll 'r[\"rule\"] == \"TVI-RCC-PLL\" and r[\"bit\"] == \"DIVP1EN/DIVQ1EN/DIVR1EN\" and r[\"kind\"] == \"predicted-fault\" and \"p400-401\" in r[\"citation\"]'" ;;
  fields)
    mapfile -t lines < <(grep -v '^#' "$src/tests/1300/fields.resc")
    run_case fields - "${lines[@]}"
    n=$(grep -c '^# FIELD ' "$src/tests/1300/fields.resc")
    check "every field outside the allow-list refuses by name, TVI-RCC-FIELD, unmodeled ($n cases; gate clause 6)" \
      "records fields 'len(recs) == $n and all(r[\"rule\"] == \"TVI-RCC-FIELD\" and r[\"kind\"] == \"unmodeled\" and r[\"bit\"].startswith(f) for r, f in zip(recs, [l[8:].strip() for l in open(\"$src/tests/1300/fields.resc\") if l.startswith(\"# FIELD \")]))'" ;;
  reset)
    # TVI-WO-1309 S6a (ruled 2026-12-06T16:46Z): PSC = 63 (was 5): TIMx_PSC is narrowed to what TVI-WO-1206 read (0, 63, 199)
    run_case reset - \
      'sysbus WriteDoubleWord 0x580244F0 0x1001' 'sysbus WriteDoubleWord 0x40010028 0x3F' 'echo "R-TIM1-BEFORE"' 'sysbus ReadDoubleWord 0x40010028' \
      'sysbus WriteDoubleWord 0x58024498 0x1' 'sysbus WriteDoubleWord 0x58024498 0x0' 'echo "R-TIM1-AFTER"' 'sysbus ReadDoubleWord 0x40010028' \
      'sysbus SetHookBeforePeripheralWrite sysbus.rcc "print(\"R-HOOK\")"' 'sysbus LogPeripheralAccess sysbus.rcc true' \
      'sysbus WriteDoubleWord 0x58024454 0x00000100' 'echo "R-AFTER-HOOK"' 'sysbus ReadDoubleWord 0x58024454' \
      'sysbus WriteDoubleWord 0x580244F0 0x0' 'sysbus WriteDoubleWord 0x40010028 0x7' 'echo "R-TIM1-OFF"' 'sysbus ReadDoubleWord 0x40010028'
    check "reset: TIM1RST through the guard resets TIM1 (PSC 63 -> 0, a value TVI-WO-1206 read; RM0433 Rev 9 §8.7.35 p442); a hook and logging on the guard do not displace it; a PSC write with TIM1EN cleared refuses TVI-TIM-ENABLE, predicted-fault, and is dropped (reads 0; TVI-WO-1311, was the bus lock)" \
      "[ \$rc = 3 ] && records reset 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-TIM-ENABLE\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"bit\"] == \"RCC_APB2ENR.TIM1EN = 0\"' && console reset | grep -A1 -x 'R-TIM1-BEFORE' | tail -n1 | grep -qx '0x0000003F' && console reset | grep -A1 -x 'R-TIM1-AFTER' | tail -n1 | grep -qx '0x00000000' && console reset | grep -A1 -x 'R-AFTER-HOOK' | tail -n1 | grep -qx '0x00000100' && grep -q 'R-HOOK' '$work/reset/renode.out' && console reset | grep -A1 -x 'R-TIM1-OFF' | tail -n1 | grep -qx '0x00000000' && ! grep -q 'locked peripheral: machine-0.timer1' '$work/reset/renode.out'" ;;
  divq)
    run_case divq divq "$run"
    check "divq: PLL1 started with DIVQ1EN = 0: pll1_q_ck is disabled, SPI1 starts with no kernel clock, predicted-fault (p401)" \
      "[ \$rc = 3 ] && first_kernel divq 'r[\"rule\"] == \"TVI-SPI-KERNEL\" and r[\"kind\"] == \"predicted-fault\" and \"DIVQ1EN = 0\" in r[\"condition\"]'" ;;
  pllref)
    run_case pllref pllref "$run"
    check "pllref: PLL1ON with PLLSRC = 11 (no clock) refuses, TVI-RCC-PLL-REF, unmodeled, at the firmware's store" \
      "[ \$rc = 3 ] && first_kernel pllref 'r[\"rule\"] == \"TVI-RCC-PLL-REF\" and r[\"kind\"] == \"unmodeled\" and r[\"access\"][\"pc\"] != \"none\"'" ;;
  divm0)
    run_case divm0 divm0 "$run"
    check "divm0: PLL1ON with DIVM1 = 0 (prescaler disabled, p398-399) refuses, TVI-RCC-PLL-REF, unmodeled" \
      "[ \$rc = 3 ] && first_kernel divm0 'r[\"rule\"] == \"TVI-RCC-PLL-REF\" and \"DIVM1 = 0\" in r[\"condition\"]'" ;;
  sw)
    run_case sw sw "$run"
    check "sw: SW = PLL1 with PLL1 off refuses, TVI-RCC-SW, unmodeled (p350)" \
      "[ \$rc = 3 ] && first_kernel sw 'r[\"rule\"] == \"TVI-RCC-SW\" and r[\"kind\"] == \"unmodeled\" and \"p350\" in r[\"citation\"]'" ;;
  width)
    run_case width width "$run"
    check "width: a 16-bit RCC store refuses, TVI-RCC-WIDTH, unmodeled, at the firmware's store" \
      "[ \$rc = 3 ] && first_kernel width 'r[\"rule\"] == \"TVI-RCC-WIDTH\" and r[\"kind\"] == \"unmodeled\" and r[\"access\"][\"width\"] == 16 and r[\"access\"][\"pc\"] != \"none\"'" ;;
  read)
    run_case read read "$run"
    check "read: a read at an RCC offset with no register (0x014; Table 84 p496) refuses, TVI-RCC-READ, unmodeled" \
      "[ \$rc = 3 ] && first_kernel read 'r[\"rule\"] == \"TVI-RCC-READ\" and r[\"kind\"] == \"unmodeled\" and r[\"access\"][\"pc\"] != \"none\"'" ;;
  usart2)
    run_case usart2 usart2 'sysbus SetHookBeforePeripheralWrite sysbus.usart2 "offset == 0 and (value & 1) and machine[\"sysbus.rcc\"].RequireKernelClock(\"usart2\", \"CR1.UE\")"' "$run"
    check "usart2: USART234578SEL to pll2_q_ck with PLL2 off: USART2 starts with no kernel clock, predicted-fault (p417; F7)" \
      "[ \$rc = 3 ] && first_kernel usart2 'r[\"rule\"] == \"TVI-RCC-KERNEL\" and r[\"kind\"] == \"predicted-fault\" and \"USART234578SEL\" in r[\"bit\"] and \"p417\" in r[\"citation\"]'" ;;
  uncovered)
    run_case uncovered - 'python "self.Machine[\"sysbus.rcc\"].RequireKernelClock(\"spi4\", \"CR1.SPE\")"'
    check "uncovered: the query asked for a peripheral it does not cover (spi4) refuses, TVI-RCC-KERNEL, unmodeled" \
      "[ \$rc = 3 ] && first_kernel uncovered 'r[\"rule\"] == \"TVI-RCC-KERNEL\" and r[\"kind\"] == \"unmodeled\"'" ;;
  resetfwd)
    q='python "print(\"Q \" + str(self.Machine[\"sysbus.rcc\"].QueryKernelClock(\"spi1\")))"'
    run_case resetfwd - \
      'sysbus WriteDoubleWord 0x58024430 0x0103038F' 'sysbus WriteDoubleWord 0x58024400 0x01000001' \
      'sysbus WriteDoubleWord 0x58024450 0x00004000' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$q" 'echo "R-COPY"' 'sysbus ReadDoubleWord 0x58024450' \
      'machine Reset' 'echo "R-AFTER-RESET"' 'sysbus ReadDoubleWord 0x58024450' 'sysbus ReadDoubleWord 0x58024400' \
      'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$q"
    check "resetfwd: passed writes, then machine Reset: the copies and the stock RCC return to reset (D2CCIP1R 0, PLL1 off), and the mux keeps its input per_ck, so with SPI123SEL back at 000 and PLL1 off SPI1 has no clock (p371-372)" \
      "[ \$rc = 0 ] && console resetfwd | grep -A1 -x 'R-COPY' | tail -n1 | grep -qx '0x00004000' && has resetfwd -q '^Q spi1: running; per_ck: CKPERSEL = 00' && console resetfwd | grep -A2 -x 'R-AFTER-RESET' | sed -n 2p | grep -qx '0x00000000' && has resetfwd -q '^Q spi1: NOT running; the mux has not switched from per_ck'" ;;
  spi1rst)
    run_case spi1rst - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' 'sysbus WriteDoubleWord 0x40013004 0x00000004' 'echo "R-CR2-BEFORE"' 'sysbus ReadDoubleWord 0x40013004' \
      'sysbus WriteDoubleWord 0x58024498 0x00001000' 'sysbus WriteDoubleWord 0x58024498 0x0' 'echo "R-CR2-AFTER"' 'sysbus ReadDoubleWord 0x40013004'
    check "spi1rst: SPI1RST through the guard resets SPI1 (CR2.TSIZE 4 -> 0; RM0433 Rev 9 §8.7.35 p443)" \
      "[ \$rc = 0 ] && console spi1rst | grep -A1 -x 'R-CR2-BEFORE' | tail -n1 | grep -qx '0x00000004' && console spi1rst | grep -A1 -x 'R-CR2-AFTER' | tail -n1 | grep -qx '0x00000000'" ;;
  recorded)
    PLATFORM=/repo/tests/1300/recorded.repl run_case recorded scar "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "recorded: the guard in recorded mode logs the scar as a would-refuse, the firmware runs on to its marker, and the check never passes it (RUL-19)" \
      "[ \$rc = 1 ] && grep -q '\"tviburi\":\"would-refuse\".*TVI-SPI-KERNEL' '$work/recorded/renode-log.txt' && console recorded | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  recordedfield)
    PLATFORM=/repo/tests/1300/recorded.repl run_case recordedfield field "$run" 'echo "R-SEL"' 'sysbus ReadDoubleWord 0x58024450' 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "recordedfield: in recorded mode, SPI123SEL = 011 is a would-refuse and the write still reaches the copy (reads 0x3000), as if no rule fired (RUL-19)" \
      "[ \$rc = 1 ] && grep -q '\"tviburi\":\"would-refuse\".*TVI-RCC-FIELD' '$work/recordedfield/renode-log.txt' && console recordedfield | grep -A1 -x 'R-SEL' | tail -n1 | grep -qx '0x00003000'" ;;
  ardupilot|gen-s03|gen-hc16)
    cold=('sysbus WriteDoubleWord 0x580244D4 0x0' 'sysbus WriteDoubleWord 0x580244D8 0x0' 'sysbus WriteDoubleWord 0x580244DC 0x0'
      'sysbus WriteDoubleWord 0x580244E0 0x0' 'sysbus WriteDoubleWord 0x580244E4 0x0' 'sysbus WriteDoubleWord 0x580244E8 0x0'
      'sysbus WriteDoubleWord 0x580244EC 0x0' 'sysbus WriteDoubleWord 0x580244F0 0x0' 'sysbus WriteDoubleWord 0x580244F4 0x10000')
    qs=(); for p in spi1 spi2 i2c1 usart1 rng; do qs+=("python \"print(\\\"Q \\\" + str(self.Machine[\\\"sysbus.rcc\\\"].QueryKernelClock(\\\"$p\\\")))\""); done
    run_case "$t" "$t" "${cold[@]}" "$run" 'echo "TVIBURI-MARK-AFTER"' "$after" "${qs[@]}"
    if [ $t = gen-s03 ]; then
      # TVI-WO-1314 (R-c): the per_ck scar (ruled 17:16Z) is gone on revision V: SPI123SEL = 100 with pll1_q_ck never run switches
      # to per_ck, as silicon did (bench/results/2026-12-25.tsv rows R2, B7). The generated per_ck boards' order passes here.
      check "gen-s03-enforcing: sentinel-03's RCC sequence (Aethelgard 75da8053), then SPI1's start as generated: passes enforcing on revision V, the mux on per_ck (TVI-WO-1314 R-c; was the per_ck scar, TVI-SPI-KERNEL)" \
        "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/$t.stdout' && console $t | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'"
    elif [ $t = gen-hc16 ]; then
      # A planted board mismatch (TVI-WO-1309 S2, ruled 2026-12-02T19:27Z; was TVI-WO-1300c Q9's flash case): hse-crystal-16's
      # sequence is written for its 16 MHz crystal (PLLCKSELR 0x52, PLL1DIVR 0x0103064F: HSE / 5 x 80), and this board declares
      # hseFrequency 8 MHz, so PLL1's reference is 1.6 MHz and its VCO 128 MHz, below p404's 192 MHz. TVI-RCC-PLL-RANGE refuses at
      # PLL1ON, before the switch, and the firmware stops there: SPI1 is never enabled (the board itself, at 16 MHz, runs PLL1 at
      # 256 MHz: TVI-WO-1300c.measure.md §2.2).
      check "gen-hc16-refused: hse-crystal-16's RCC sequence on this board's 8 MHz HSE (a planted board mismatch: ref 1.6 MHz, a 128 MHz VCO, below p404's range) is refused at PLL1ON, TVI-RCC-PLL-RANGE, unmodeled; nothing else refuses, and the firmware stops before its marker" \
        "[ \$rc = 3 ] && records $t 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-PLL-RANGE\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"PLL1ON (bit 24) = 1\" and recs[0][\"access\"][\"value\"] == \"0x1090001\" and \"ref 1600000 Hz, VCO 128000000 Hz\" in recs[0][\"condition\"] and \"p403-404\" in recs[0][\"citation\"]' && ! console $t | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'"
    else
      check "$t-enforcing: the measured RCC sequence, after the consumer's cold writes (pc none), passes enforcing (WO §2)" \
        "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/$t.stdout' && console $t | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'"
    fi
    case $t in
      ardupilot) check "ardupilot-query: the query finds spi1, spi2, i2c1, usart1 and rng running (§5)" "[ \$(console $t | grep -c '^Q [a-z0-9]*: running') = 5 ]" ;;
      gen-s03) check "gen-s03-mux: SPI1's and SPI2's mux left the never-run pll1_q_ck for per_ck (TVI-WO-1314 R-c): both run on per_ck" "[ \$(console $t | grep -c '^Q spi[12]: running; per_ck: CKPERSEL = 00') = 2 ]" ;;
      gen-hc16) check "gen-hc16-stopped: SPI1 never started: the firmware stopped at PLL1ON, before SPI1EN (§5)" "has $t -q '^Q spi1: NOT running; RCC_APB2ENR.SPI1EN = 0'" ;;
    esac ;;
  oscclear)
    # TVI-WO-1309 S2 (ruled 2026-12-02T11:57Z Q2): DIVM2 = 4 (was 32), so PLL2 is in range when it starts (the HSE / 4 = 2 MHz, x129 =
    # 258 MHz) and TVI-RCC-PLL-RANGE has nothing to say: the case reaches its subject, the source cleared under a running PLL.
    run_case oscclear - 'sysbus WriteDoubleWord 0x58024428 0x02004202' 'sysbus WriteDoubleWord 0x58024400 0x00010001' \
      'sysbus WriteDoubleWord 0x58024400 0x04010001' 'sysbus WriteDoubleWord 0x58024400 0x04000001'
    check "oscclear: PLL2 running on the HSE, then HSEON cleared with PLL2ON kept: PLL2 has no reference, TVI-RCC-PLL-REF, unmodeled (p384; p399)" \
      "[ \$rc = 3 ] && records oscclear 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-PLL-REF\" and recs[0][\"kind\"] == \"unmodeled\" and \"PLL2ON\" in recs[0][\"bit\"]'" ;;
  oscsys)
    # TVI-WO-1311: recorded, so the blocked clear reaches the twin (RUL-19). TVI-RCC-OSC records it and the stock model keeps
    # HSION, and the guard's trial (KeptCr) must keep it too: nothing else may record (PLL1 keeps its reference).
    PLATFORM_SED='/^tviburiRcc:$/,/mode:/s/enforcing/recorded/' run_case oscsys - 'sysbus WriteDoubleWord 0x58024430 0x0103038F' 'sysbus WriteDoubleWord 0x58024400 0x01000001' \
      'sysbus WriteDoubleWord 0x58024400 0x01000000' 'echo "R-CR"' 'sysbus ReadDoubleWord 0x58024400'
    check "oscsys: recorded, HSION cleared while the HSI is the system clock (SW = 000) and PLL1's source records TVI-RCC-OSC, predicted-fault, and nothing else (p341, p386; TVI-WO-1311, was a silent keep): the stock model keeps HSION, so PLL1 keeps its reference" \
      "[ \$rc = 1 ] && [ \$(grep -c 'rcc: {\"tviburi\":\"would-refuse\".*\"rule\":\"TVI-RCC-OSC\",\"kind\":\"predicted-fault\".*\"bit\":\"HSION (bit 0) = 0\"' '$work/oscsys/renode-log.txt') = 1 ] && [ \$(grep -c '\"tviburi\":\"\\(refusal\\|would-refuse\\)\"' '$work/oscsys/renode-log.txt') = 1 ] && console oscsys | grep -A1 -x 'R-CR' | tail -n1 | grep -q '^0x03000025\$'" ;;
  rsrbyte)
    run_case rsrbyte - 'sysbus WriteByte 0x580244D2 0x01' 'sysbus WriteWord 0x58024474 0x0000'
    check "rsrbyte: a byte write to RCC_RSR (RMVF) and a half-word write to RCC_CSR are valid (p450, p429: word, half-word and byte access) and pass" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/rsrbyte.stdout'" ;;
  misaligned)
    run_case misaligned - 'sysbus WriteDoubleWord 0x580244F2 0x0'
    check "misaligned: a 32-bit RCC write at 0xF2 refuses, TVI-RCC-WIDTH, unmodeled" \
      "[ \$rc = 3 ] && first_kernel misaligned 'r[\"rule\"] == \"TVI-RCC-WIDTH\" and \"misaligned\" in r[\"bit\"]'" ;;
  ledger)
    mkdir -p "$work/ledger"
    rc=0; container -v "$src:/repo:ro,Z" -v "$work/ledger:/out:Z" "$IMAGE" sh -c '/repo/scripts/build-release /repo /out/release >/dev/null' </dev/null >"$work/ledger.stdout" 2>&1 || rc=$?
    check "ledger: the release carries the RCC guard's 677 field rows; each acknowledged row cites TVI-WO-1300.rm0433.md §8 or TVI-WO-1206.rm0433.md §3, never 0100b's; the RCC bench rows R1-R15 are in it, with the (rule, bit) the cases emit (RUL-18; R13, R14 pllsrcon and divmon, TVI-WO-1309 S7; R15 oscsys, TVI-WO-1311; R10 pll1src, re-pointed to TVI-RCC-OSC, ruled 2026-12-24T18:10Z; R2 re-pointed to SPI123SEL = 001, TVI-WO-1314 item 1), R11 the VCOL acknowledgement's (TVI-WO-1300c Q1)" \
      "[ \$rc = 0 ] && python3 -I -c '
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1]).read().splitlines()[1:]]
rcc = [r for r in rows if r.get(\"peripheral\") == \"Tviburi.GuardedSTM32H7_RCC\"]
f = [r for r in rcc if r[\"row\"] == \"field\"]
a = [r for r in f if r[\"state\"] == \"acknowledged\"]
b = sorted(r[\"field\"] for r in rcc if r[\"row\"] == \"bench\")
pairs = sorted((r[\"rule\"], r[\"bit\"]) for r in rcc if r[\"row\"] == \"bench\")
want = sorted([(\"TVI-RCC-KERNEL\", \"RCC_D2CCIP1R.SPI123SEL = 000\"), (\"TVI-RCC-KERNEL\", \"RCC_D2CCIP1R.SPI123SEL = 001\"), (\"TVI-RCC-PLL\", \"DIVP1EN/DIVQ1EN/DIVR1EN\"),
  (\"TVI-RCC-CLOCK\", \"RCC_CR.PLL1ON (bit 24) = 0\"), (\"TVI-RCC-CLOCK\", \"RCC_D2CCIP1R.SPI123SEL (14:12) = 001\"), (\"TVI-RCC-CLOCK\", \"RCC_APB2ENR.SPI1EN (bit 12) = 0\"),
  (\"TVI-RCC-CLOCK\", \"RCC_CR.HSEON (bit 16) = 0\"), (\"TVI-RCC-CLOCK\", \"RCC_D1CCIPR.CKPERSEL (29:28) = 01\"), (\"TVI-RCC-PLL\", \"DIVN1/DIVP1/DIVQ1/DIVR1\"),
  (\"KernelHz (VCOL above 2 MHz, acknowledged by name)\", \"RCC_PLLCFGR.PLL2VCOSEL (bit 5) = 1\"), (\"TVI-RCC-VOS\", \"APB1 (rcc_pclk1) above VOS3\"), (\"TVI-RCC-PLL\", \"PLLSRC\"), (\"TVI-RCC-PLL\", \"DIVM2\"),
  (\"TVI-RCC-OSC\", \"HSION (bit 0) = 0\"), (\"TVI-RCC-OSC\", \"HSION (bit 0) = 0\")])
sys.exit(0 if len(f) == 677 and a and all(r[\"reason\"].startswith((\"TVI-WO-1300.rm0433.md §8 A\", \"TVI-WO-1206.rm0433.md §3 A\")) for r in a) and b == sorted(\"R%d\" % i for i in range(1, 16)) and pairs == want else 1)
' '$work/ledger/release/LEDGER.jsonl'" ;;
  alias17c)
    run_case alias17c - 'echo "R-17C"' 'sysbus ReadDoubleWord 0x5802457C'
    check "alias17c: RCC_C1_APB4LPENR (0x17C) reads RCC_APB4LPENR's reset 0x0421DEAA, where the stock model overflows its stack (p382; p493)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/alias17c.stdout' && console alias17c | grep -A1 -x 'R-17C' | tail -n1 | grep -qx '0x0421DEAA'" ;;
  registrations)
    run_case registrations - 'echo "R-APB4ENR"' 'sysbus ReadDoubleWord 0x580244F4' 'python "print(\"Q \" + str(self.Machine[\"sysbus.rcc\"].QueryKernelClock(\"spi1\")))"' 'python "import System; B = System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance; g = self.Machine[\"sysbus.rcc\"]; i = g.GetType().GetField(\"inner\", B).GetValue(g); print(\"REGISTERED \" + str(i.GetType().GetField(\"RegisteredPeripherals\", B).GetValue(i).Count))"' 'peripherals'
    check "registrations-resolve: the 58 restated registrations, and the board's spi1, resolve on the guard; peripherals lists rcc as the guard" \
      "has registrations -q 'REGISTERED 59' && has registrations -q 'rcc (GuardedSTM32H7_RCC)'"
    check "registrations-reset: at reset APB4ENR reads 0x00010000 (RTCAPBEN, p471), and SPI1 has no kernel clock because SPI1EN = 0 (Table 62 p376)" \
      "console registrations | grep -A1 -x 'R-APB4ENR' | tail -n1 | grep -qx '0x00010000' && has registrations -q '^Q spi1: NOT running; RCC_APB2ENR.SPI1EN = 0'" ;;
  hse16)
    hse='python "import System; B = System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance; g = self.Machine[\"sysbus.rcc\"]; i = g.GetType().GetField(\"inner\", B).GetValue(g); print(\"HSE guard=\" + str(g.HseFrequency) + \" stock=\" + str(i.GetType().GetField(\"hseFrequency\", B).GetValue(i)))"'
    PLATFORM=/repo/tests/1300/hse16.repl run_case hse16 - "$hse"
    PLATFORM=/repo/tests/1300/hse16-trap.repl run_case hse16-trap - "$hse"
    check "hse16: hseFrequency set on the guard's entry reaches the owned stock RCC (16 MHz; ruled 14:35Z)" \
      "has hse16 -q 'HSE guard=16000000 stock=16000000'"
    check "hse16-trap: an untyped rcc: update lands on the cancelled entry and the guard keeps 8 MHz (the consumer requirement, measured)" \
      "has hse16-trap -q 'HSE guard=8000000 stock=8000000'" ;;
  unenabled)
    run_case unenabled unenabled "$run"
    check "unenabled: SPI1 written with SPI1EN never set refuses at SPI1, TVI-SPI-ENABLE, predicted-fault, naming the enable bit and p373, at the firmware's store; 'clocked' (the same with the enable) passes" \
      "[ \$rc = 3 ] && records unenabled 'len(recs) >= 1 and recs[0][\"rule\"] == \"TVI-SPI-ENABLE\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"peripheral\"] == \"sysbus.spi1\" and recs[0][\"bit\"] == \"RCC_APB2ENR.SPI1EN = 0\" and \"p373\" in recs[0][\"citation\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  tim2)
    run_case tim2 - 'sysbus WriteDoubleWord 0x4000002C 0x1234' 'echo "R-OFF"' 'sysbus ReadDoubleWord 0x4000002C' \
      'sysbus WriteDoubleWord 0x580244E8 0x00000001' 'echo "R-ON-RESET"' 'sysbus ReadDoubleWord 0x4000002C' 'sysbus WriteDoubleWord 0x4000002C 0x1234' 'echo "R-ON"' 'sysbus ReadDoubleWord 0x4000002C' \
      'machine Reset' 'sysbus WriteDoubleWord 0x4000002C 0x5678' 'echo "R-RESET"' 'sysbus ReadDoubleWord 0x4000002C' 'echo "R-ENR"' 'sysbus ReadDoubleWord 0x580244E8'
    check "tim2: an unguarded peripheral is locked from reset, as silicon ignores the write (p373): with TIM2EN never set, TIM2.ARR's write is dropped and it reads 0; with TIM2EN, ARR reads its reset 0xFFFFFFFF (the write never landed) and a write lands; after machine Reset it is locked again, and APB1LENR reads 0" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/tim2.stdout' && console tim2 | grep -A1 -x 'R-OFF' | tail -n1 | grep -qx '0x00000000' && console tim2 | grep -A1 -x 'R-ON-RESET' | tail -n1 | grep -qx '0xFFFFFFFF' && console tim2 | grep -A1 -x 'R-ON' | tail -n1 | grep -qx '0x00001234' && console tim2 | grep -A1 -x 'R-RESET' | tail -n1 | grep -qx '0x00000000' && console tim2 | grep -A1 -x 'R-ENR' | tail -n1 | grep -qx '0x00000000' && [ \$(grep -c 'Tried to write a locked peripheral: machine-0.timer2' '$work/tim2/renode.out') = 2 ]" ;;
  lost-pll|lost-sel|lost-en|lost-osc|lost-ckper)
    run_case "$t" "$t" "$run"
    case $t in
      lost-pll) bit='RCC_CR.PLL1ON (bit 24) = 0'; page=p383 ;;
      lost-sel) bit='RCC_D2CCIP1R.SPI123SEL (14:12) = 001'; page=p414 ;;
      lost-en) bit='RCC_APB2ENR.SPI1EN (bit 12) = 0'; page=p376 ;;
      lost-osc) bit='RCC_CR.HSEON (bit 16) = 0'; page=p384 ;;
      lost-ckper) bit='RCC_D1CCIPR.CKPERSEL (29:28) = 01'; page=p412 ;;
    esac
    check "$t: with SPI1 running, $bit stops its kernel clock: refused at the RCC write, TVI-RCC-CLOCK, predicted-fault, citing p371 and $page" \
      "[ \$rc = 3 ] && records $t 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-CLOCK\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"peripheral\"] == \"sysbus.rcc\" and recs[0][\"bit\"] == \"$bit\" and \"p371\" in recs[0][\"citation\"] and \"$page\" in recs[0][\"citation\"] and \"spi1 is enabled\" in recs[0][\"condition\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  blocked)
    # TVI-WO-1311: recorded (RUL-19), so the clear reaches the twin: the stock model keeps HSION, and the guard's trial (KeptCr)
    # must keep SPI1's kernel clock too, or TVI-RCC-CLOCK would record beside TVI-RCC-OSC.
    PLATFORM_SED='/^tviburiRcc:$/,/mode:/s/enforcing/recorded/' run_case blocked blocked "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "blocked: recorded, SPI1 running on per_ck (hsi_ker_ck), HSION cleared while HSI is the system clock records TVI-RCC-OSC, predicted-fault, at the firmware's store and nothing else (p341, p386; TVI-WO-1311, was a silent keep): the clock stays and the firmware runs past its last write" \
      "[ \$rc = 1 ] && [ \$(grep -c 'rcc: {\"tviburi\":\"would-refuse\".*\"rule\":\"TVI-RCC-OSC\",\"kind\":\"predicted-fault\"' '$work/blocked/renode-log.txt') = 1 ] && [ \$(grep -c '\"tviburi\":\"\\(refusal\\|would-refuse\\)\"' '$work/blocked/renode-log.txt') = 1 ] && ! grep -q 'would-refuse.*\"pc\":\"none\"' '$work/blocked/renode-log.txt' && console blocked | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  stopped|ckper-live|cfg2same)
    run_case "$t" "$t" "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    case $t in
      stopped) what="SPI1 stopped (SPE = 0), then SPI123SEL changed: nothing runs, a valid order" ;;
      ckper-live) what="SPI1 running on per_ck, CKPERSEL from hsi_ker_ck to hse_ck with both running: the mux switches (p371)" ;;
      cfg2same) what="SPI1 running, CFG2 written with the value it holds (TVI-WO-1300a (4), p2221)" ;;
    esac
    check "$t: $what; passes enforcing, past its last write" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/$t.stdout' && console $t | grep -A1 -x 'TVIBURI-MARK-AFTER' | tail -n1 | grep -qx '0xAF7E0002'" ;;
  sel5)
    run_case sel5 sel5 "$run"
    check "sel5: SPI123SEL = 101 (reserved, the kernel clock disabled, p414) refuses, TVI-RCC-FIELD, unmodeled (ruled 17:16Z)" \
      "[ \$rc = 3 ] && records sel5 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-FIELD\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"].startswith(\"RCC_D2CCIP1R.SPI123SEL (14:12) = 101\") and \"p414\" in recs[0][\"citation\"]'" ;;
  divr)
    run_case divr divr "$run"
    check "divr: RCC_PLL1DIVR changed while PLL1 is on refuses, TVI-RCC-PLL, predicted-fault (p403-404: silicon ignores it)" \
      "[ \$rc = 3 ] && records divr 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-PLL\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"bit\"] == \"DIVN1/DIVP1/DIVQ1/DIVR1\" and \"p403-404\" in recs[0][\"citation\"]'" ;;
  pllsrcon|divmon)
    # TVI-WO-1309 S2 (F13): RefusedPll's two RCC_PLLCKSELR branches, which no case reached. From reset, PLL1 (pllsrcon) or PLL2
    # (divmon) on, in range (the HSI / 32 = 2 MHz, x129 = 258 MHz), then PLLSRC (00 to 01) or DIVM2 (32 to 16) changed.
    if [ $t = pllsrcon ]; then on=0x01000001; sel=0x02020201; f=PLLSRC; pg=p399; else on=0x04000001; sel=0x02010200; f=DIVM2; pg=p398-399; fi
    run_case $t - "sysbus WriteDoubleWord 0x58024400 $on" "sysbus WriteDoubleWord 0x58024428 $sel" 'echo "R-SEL"' 'sysbus ReadDoubleWord 0x58024428'
    check "$t: RCC_PLLCKSELR.$f changed while $([ $t = pllsrcon ] && echo 'PLL1 is on' || echo 'PLL2 is on') refuses, TVI-RCC-PLL, predicted-fault ($pg: silicon ignores it), and PLLCKSELR still reads its reset value (TVI-WO-1309 F13)" \
      "[ \$rc = 3 ] && records $t 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-PLL\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"bit\"] == \"$f\" and \"$pg\" in recs[0][\"citation\"]' && console $t | grep -A1 -x 'R-SEL' | tail -n1 | grep -qx '0x02020200'" ;;
  f3|f3mux)
    # TVI-WO-1309 S2 (F3; ruled 2026-12-02T11:57Z Q2): the audit's planted input (f3): HSI, DIVM2 = 32 (a 2 MHz reference), DIVN2 = 3
    # (an 8 MHz VCO, below p407's 192 MHz), PLL2ON with DIVP2EN, SPI123SEL = 001, then SPI1's start. f3mux: PLL1 on in range first
    # (x200 = 400 MHz), so SPI123SEL's mux could leave pll1_q_ck (p371-372): the start that passed with no record before this rule.
    pre=(); [ $t = f3mux ] && pre=('sysbus WriteDoubleWord 0x58024430 0x010100C7' 'sysbus WriteDoubleWord 0x58024400 0x01000001')
    run_case $t - "${pre[@]}" 'sysbus WriteDoubleWord 0x58024438 0x01010203' "sysbus WriteDoubleWord 0x58024400 $([ $t = f3mux ] && echo 0x05000001 || echo 0x04000001)" \
      'sysbus WriteDoubleWord 0x58024450 0x1000' 'sysbus WriteDoubleWord 0x580244F0 0x1000' "${pins_spi1[@]}" 'sysbus WriteDoubleWord 0x40013000 0x1000' 'sysbus WriteDoubleWord 0x40013008 0x00070007' \
      'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x1001' 'sysbus WriteDoubleWord 0x40013000 0x1201' 'sysbus WriteByte 0x40013020 0xA5'
    check "$t: PLL2ON with PLL2's VCO at 8 MHz (outside p407's 192-960 MHz) refuses at the write, TVI-RCC-PLL-RANGE, unmodeled, before SPI1 starts (the audit's F3$([ $t = f3mux ] && echo ', PLL1 running'))" \
      "[ \$rc = 3 ] && records $t 'recs[0][\"rule\"] == \"TVI-RCC-PLL-RANGE\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"PLL2ON (bit 26) = 1\" and \"VCO 8000000 Hz\" in recs[0][\"condition\"] and \"p406-407\" in recs[0][\"citation\"]'" ;;
  rangeonce)
    # TVI-WO-1309 S2: the RCC recorded (hzpllon's sed): PLL2 on outside its range records once, at the PLL2ON edge; a later RCC_CR write
    # (HSEON) that leaves PLL2 on records nothing more.
    PLATFORM_SED='/^tviburiRcc:$/,/mode:/s/enforcing/recorded/' run_case rangeonce - 'sysbus WriteDoubleWord 0x58024438 0x01010203' \
      'sysbus WriteDoubleWord 0x58024400 0x04000001' 'sysbus WriteDoubleWord 0x58024400 0x04010001'
    check "rangeonce: recorded, PLL2ON with an 8 MHz VCO records TVI-RCC-PLL-RANGE once, at the edge; HSEON written after it with PLL2 still on records nothing (TVI-WO-1309 S2)" \
      "[ \$rc = 1 ] && [ \$(grep -c 'rcc: {\"tviburi\":\"would-refuse\".*\"rule\":\"TVI-RCC-PLL-RANGE\"' '$work/rangeonce/renode-log.txt') = 1 ] && [ \$(grep -c '\"tviburi\":\"\\(refusal\\|would-refuse\\)\"' '$work/rangeonce/renode-log.txt') = 1 ]" ;;
  pll1src)
    run_case pll1src - 'sysbus WriteDoubleWord 0x58024400 0x00010001' 'sysbus WriteDoubleWord 0x58024410 0x2' 'sysbus WriteDoubleWord 0x58024400 0x01010001' \
      'sysbus WriteDoubleWord 0x58024400 0x01010000'
    check "pll1src (TVI-WO-1300a (5)): HSION cleared while HSI feeds PLL1 (on, not the system clock): RM0433 contradicts itself (p384-386 against p340-342), so unmodeled, by name: TVI-RCC-OSC, naming the clash (TVI-WO-1311, ruled 2026-12-24T15:37Z; was TVI-RCC-PLL-REF on PLL1ON, as 1300 ruled); bench row R10 asks the Nucleo (re-pointed to TVI-RCC-OSC, ruled 2026-12-24T18:10Z)" \
      "[ \$rc = 3 ] && records pll1src 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-OSC\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"HSION (bit 0) = 0\" and \"contradicts itself\" in recs[0][\"condition\"]'" ;;
  spi1off)
    run_case spi1off - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' 'sysbus WriteDoubleWord 0x580244F0 0x0' 'sysbus WriteDoubleWord 0x4001300C 0x04400000'
    check "spi1off: SPI1EN set, then cleared (SPI1 stopped), then a CFG2 write: SPI1 stays unlocked on the bus, so its guard refuses, TVI-SPI-ENABLE, predicted-fault" \
      "[ \$rc = 3 ] && records spi1off 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-ENABLE\" and recs[0][\"kind\"] == \"predicted-fault\"' && ! grep -q 'locked peripheral: machine-0.spi1' '$work/spi1off/renode.out'" ;;
  cstart)
    PLATFORM=/repo/tests/1300/recorded.repl run_case cstart - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "${pins_spi1[@]}" \
      'sysbus WriteDoubleWord 0x40013000 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x00001001' \
      'sysbus WriteDoubleWord 0x58024400 0x00000001' 'sysbus WriteDoubleWord 0x40013000 0x00001201' 'sysbus WriteDoubleWord 0x580244E8 0x00000001'
    check "cstart (recorded): SPI1 started on pll1_q_ck, PLL1ON cleared (TVI-RCC-CLOCK), then CSTART with SPE (a start, TVI-SPI-KERNEL), then an unrelated RCC write, which loses nothing that ran: exactly those two would-refuse records" \
      "python3 -I -c '
import json, re, sys
recs = [json.loads(m.group(1)) for m in (re.search(r\"\\] (?:rcc|spi1): (\\{\\\"tviburi\\\":\\\"would-refuse\\\".*)\$\", l.rstrip()) for l in open(sys.argv[1])) if m]
sys.exit(0 if [(r[\"rule\"], r[\"bit\"]) for r in recs] == [(\"TVI-RCC-CLOCK\", \"RCC_CR.PLL1ON (bit 24) = 0\"), (\"TVI-SPI-KERNEL\", \"RCC_D2CCIP1R.SPI123SEL = 000\")] else 1)
' '$work/cstart/renode-log.txt'" ;;
  dma)
    # DMA1 stream 0, memory to SPI1's CFG2, with DMA1EN set and SPI1EN never set (RM0433 Rev 9 §15.5.5 p662 (DMA_SxCR); SxCR 0x10,
    # SxNDTR 0x14, SxPAR 0x18, SxM0AR 0x1C; mem-to-mem DIR = 10 with 32-bit sizes, as TVI-WO-1300a.measure.md §1.1 measured)
    run_case dma - 'sysbus WriteDoubleWord 0x580244D8 0x00000001' 'sysbus WriteDoubleWord 0x24000100 0x04400000' 'sysbus WriteDoubleWord 0x40020014 0x1' \
      'sysbus WriteDoubleWord 0x40020018 0x24000100' 'sysbus WriteDoubleWord 0x4002001C 0x4001300C' 'sysbus WriteDoubleWord 0x40020010 0x00005481' \
      'echo "R-NDTR"' 'sysbus ReadDoubleWord 0x40020014'
    check "dma (adversarial): a DMA write to SPI1 with SPI1EN never set reaches SPI1's guard, which refuses, TVI-SPI-ENABLE, predicted-fault" \
      "[ \$rc = 3 ] && console dma | grep -A1 -x 'R-NDTR' | tail -n1 | grep -qx '0x00000000' && records dma 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-ENABLE\" and recs[0][\"register\"] == \"SPI_CFG2\"'" ;;
  lost-alias)
    run_case lost-alias - 'sysbus WriteDoubleWord 0x58024400 0x01000001' 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "${pins_spi1[@]}" \
      'sysbus WriteDoubleWord 0x40013000 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000' 'sysbus WriteDoubleWord 0x40013000 0x00001001' \
      'sysbus WriteDoubleWord 0x58024550 0x00000000'
    check "lost-alias (adversarial): SPI1EN cleared through RCC_C1_APB2ENR (0x150, the same register, p382) under a running SPI1 refuses, TVI-RCC-CLOCK, naming the alias" \
      "[ \$rc = 3 ] && records lost-alias 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-CLOCK\" and recs[0][\"register\"] == \"RCC_C1_APB2ENR\" and recs[0][\"bit\"] == \"RCC_APB2ENR.SPI1EN (bit 12) = 0\"'" ;;
  adc3)
    on='python "print(\"ADC3-ON \" + str(self.Machine.SystemBus.IsPeripheralEnabled(self.Machine[\"sysbus.adc3\"])))"'
    run_case adc3 - "$on" 'sysbus WriteDoubleWord 0x580244E0 0x01000000' "$on" 'echo "R-ENR"' 'sysbus ReadDoubleWord 0x580244E0'
    check "adc3: ADC3EN is a modeled bus enable (TVI-WO-1300b (3), ruled 2026-11-25T03:03Z Q1, superseding 1300a's 17:52Z): adc3 is never locked on the bus (TVI-WO-1311: its guard judges a clock-off access), ADC3EN = 1 passes with no record; AHB4ENR reads it back" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/adc3.stdout' && [ \"\$(grep -o 'ADC3-ON [A-Za-z]*' '$work/adc3/renode.out' | tr '\n' ' ')\" = 'ADC3-ON True ADC3-ON True ' ] && console adc3 | grep -A1 -x R-ENR | tail -n1 | grep -qx 0x01000000" ;;
  unheld)
    PLATFORM=/repo/tests/1300/unregistered.repl run_case unheld - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' 'sysbus WriteDoubleWord 0x4001300C 0x04400000'
    check "unheld (adversarial): a guarded SPI1 not registered on the RCC guard refuses its access, TVI-SPI-ENABLE, unmodeled: unwatched, it cannot pass" \
      "[ \$rc = 3 ] && records unheld 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-SPI-ENABLE\" and recs[0][\"kind\"] == \"unmodeled\" and \"holds it registered\" in recs[0][\"condition\"]'" ;;
  relost-sel|relost-pll)
    case $t in
      relost-sel) fw=lost-sel; more='sysbus WriteDoubleWord 0x58024400 0x00000001'; first='RCC_D2CCIP1R.SPI123SEL (14:12) = 001'; second='RCC_CR.PLL1ON (bit 24) = 0'
        extra=(); crok=true; also= ;;
      # TVI-WO-1309 S3b (C34, ruled 2026-12-03T17:56Z): after the refused PLL1ON = 0, RCC_CR still reads PLL1ON = 1, and the guard's
      # own kernel-clock query for spi1 (as kernelq asks it) records nothing: its view is the pre-write view. On the board's PWR
      # guard the second write's VOS check runs Clocks(), whose finally clears a leaked trial RCC_CR before the second loss trial.
      relost-pll) fw=lost-pll; more='sysbus WriteDoubleWord 0x580244F0 0x00000000'; first='RCC_CR.PLL1ON (bit 24) = 0'; second='RCC_APB2ENR.SPI1EN (bit 12) = 0'
        extra=('echo "R-CR"' 'sysbus ReadDoubleWord 0x58024400' 'python "self.Machine[\"sysbus.rcc\"].RequireKernelClock(\"spi1\", \"CR1.SPE\")"')
        crok='[ $(( $(console $t | grep -A1 -x R-CR | tail -n1) >> 24 & 1 )) = 1 ]'
        also='; RCC_CR still reads PLL1ON = 1, and the guard'"'"'s own kernel-clock query for spi1 records nothing (TVI-WO-1309 S3b, C34)' ;;
    esac
    run_case "$t" "$fw" "$run" 'echo "R-SEL"' 'sysbus ReadDoubleWord 0x58024450' "${extra[@]}" "$more"
    check "$t (adversarial): after a refused loss the guard's state is the pre-write state (D2CCIP1R reads 0)$also, so a second, different loss refuses too" \
      '[ $rc = 3 ] && console $t | grep -A1 -x R-SEL | tail -n1 | grep -qx 0x00000000 && eval "$crok" && [ "$(rule_bits $t)" = "$(printf "TVI-RCC-CLOCK %s\nTVI-RCC-CLOCK %s" "$first" "$second")" ]' ;;
  divr2rmw)
    run_case divr2rmw - 'sysbus WriteDoubleWord 0x58024438 0x0101018F' 'sysbus WriteDoubleWord 0x58024400 0x04000001' 'echo "R-DIVR2"' 'sysbus ReadDoubleWord 0x58024438' \
      'sysbus WriteDoubleWord 0x58024438 0x0101008F' 'sysbus WriteDoubleWord 0x58024438 0x0101008E'
    check "divr2rmw (adversarial): PLL2DIVR reads back with DIVN2's top bit dropped (the stock model; a finding); writing back what it read while PLL2 is on is no change and passes; a real change refuses, TVI-RCC-PLL" \
      "[ \$rc = 3 ] && console divr2rmw | grep -A1 -x 'R-DIVR2' | tail -n1 | grep -qx '0x0101008F' && records divr2rmw 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-PLL\" and recs[0][\"access\"][\"value\"] == \"0x101008E\"'" ;;
  kernelq)
    rq='python "self.Machine[\"sysbus.rcc\"].RequireKernelClock(\"spi1\", \"CR1.SPE\")"'
    run_case kernelq - 'sysbus WriteDoubleWord 0x580244F0 0x00001000' "$rq" 'sysbus WriteDoubleWord 0x58024450 0x00001000' "$rq"
    check "kernelq: the RCC guard's own query, asked from the monitor, refuses under rcc, TVI-RCC-KERNEL, predicted-fault: SPI123SEL = 000 with PLL1 off, then 001 with the mux stuck on pll1_q_ck, PLL2 off (bench rows R1, R2 as TVI-WO-1314 re-points it)" \
      "[ \$rc = 3 ] && records kernelq '[(r[\"rule\"], r[\"kind\"], r[\"peripheral\"], r[\"bit\"]) for r in recs] == [(\"TVI-RCC-KERNEL\", \"predicted-fault\", \"sysbus.rcc\", \"RCC_D2CCIP1R.SPI123SEL = 000\"), (\"TVI-RCC-KERNEL\", \"predicted-fault\", \"sysbus.rcc\", \"RCC_D2CCIP1R.SPI123SEL = 001\")]'" ;;
  usart-lost|usart-lost-en)
    case $t in
      usart-lost) port=usart1; bit='RCC_D2CCIP2R.USART16SEL (5:3) = 100'; page='p417'; cause='has not switched from rcc_pclk2' ;;
      usart-lost-en) port=usart3; bit='RCC_APB1LENR.USART3EN (bit 18) = 0'; page='p376'; cause='USART3EN = 0' ;;
    esac
    run_case "$t" "$t" "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "$t: a write that stops a running $port's kernel clock (UE = 1) refuses at the RCC write, TVI-RCC-CLOCK, predicted-fault, naming the field, the port, UE = 1, $page, p2019 and the firmware's PC (TVI-WO-1300b (2))" \
      "[ \$rc = 3 ] && records $t 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-CLOCK\" and recs[0][\"kind\"] == \"predicted-fault\" and recs[0][\"peripheral\"] == \"sysbus.rcc\" and recs[0][\"bit\"] == \"$bit\" and recs[0][\"condition\"].startswith(\"$port is enabled (UE = 1)\") and \"$cause\" in recs[0][\"condition\"] and \"$page\" in recs[0][\"citation\"] and \"p2019\" in recs[0][\"citation\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  usart-stopped|usart-othersel)
    run_case "$t" "$t" "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "$t: the same selector change with UE = 0 (usart-stopped), or a change of the other mux under a running USART1 (usart-othersel), passes with no record" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/$t.stdout' && console $t | grep -A1 -x TVIBURI-MARK-AFTER | tail -n1 | grep -qx 0xAF7E0002" ;;
  usart-unheld)
    PLATFORM=/repo/tests/1300/usart-unheld.repl run_case usart-unheld - 'sysbus WriteDoubleWord 0x580244F0 0x00000010' 'sysbus WriteDoubleWord 0x4001100C 0x22C'
    check "usart-unheld (TVI-WO-1300b (2), ruled Q2; 1305 G6): a USART guard not registered on the RCC guard refuses its access, TVI-USART-CONFIG, unmodeled: unwatched, it cannot pass" \
      "[ \$rc = 3 ] && records usart-unheld 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-USART-CONFIG\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"peripheral\"] == \"sysbus.usart1\" and \"not registered on an RCC guard\" in recs[0][\"condition\"]'" ;;
  recordedtwo)
    # TVI-WO-1204 (3), ruled 12:21Z: in recorded mode every rule is evaluated for one access (model/Refusal.cs). One CR write,
    # 0x00010003, on a board with no crystal: HSEON's start (TVI-RCC-HSE) and HSIKERON = 1, which the ledger allows only at 0
    # (TVI-RCC-FIELD): two would-refuse records at the one write. Enforcing, only the first.
    PLATFORM_SED='/^    hseFrequency: 8000000$/d; /^tviburiRcc:/,/mode:/ s/mode: "enforcing"/mode: "recorded"/' run_case recordedtwo - \
      'cpu IsHalted true' 'sysbus WriteDoubleWord 0x58024400 0x00010003'
    check "recordedtwo: recorded, one RCC_CR write breaking two rules (HSEON with no crystal; HSIKERON = 1) records both, TVI-RCC-HSE then TVI-RCC-FIELD, at that write; never a pass" \
      "[ \$rc = 1 ] && python3 -I -c '
import json, sys
r = [json.loads(l.split(\" rcc: \", 1)[1]) for l in open(sys.argv[1]) if \" rcc: {\\\"tviburi\\\":\\\"would-refuse\" in l]
sys.exit(0 if [(x[\"rule\"], x[\"access\"][\"value\"]) for x in r] == [(\"TVI-RCC-HSE\", \"0x10003\"), (\"TVI-RCC-FIELD\", \"0x10003\")] else 1)
' '$work/recordedtwo/renode-log.txt'" ;;
  hsesw)
    # TVI-WO-1204 (3) P2: no crystal, HSEON then SW = HSE, in both modes (model/Refusal.cs's one exception). Before the placeholder
    # the recorded run threw at the forwarded SW = HSE write ("Frequency must be greater than 0").
    hse=('cpu IsHalted true' 'sysbus WriteDoubleWord 0x58024400 0x00010001' 'sysbus WriteDoubleWord 0x58024410 0x2' 'emulation RunFor "0.00001"'
      'echo "TVIBURI-MARK-AFTER"' 'sysbus ReadDoubleWord 0x58024410')
    # TVI-WO-1314 (ruled 10:00Z): the plant's VOSRDY wait starts the machine, so the flash guard, which takes the RCC's clock
    # events from the start (GuardedSTM32H7_Flash's FindRccAtStart), judges SW = HSE too: recorded here as well, a would-refuse.
    PLATFORM_SED='/^    hseFrequency: 8000000$/d; /^tviburiRcc:/,/mode:/ s/mode: "enforcing"/mode: "recorded"/; /^tviburiFlash:$/{n;s/enforcing/recorded/}' run_case hsesw - "${hse[@]}"
    r=$rc; mv "$work/hsesw" "$work/hsesw-rec"; mv "$work/hsesw.stdout" "$work/hsesw-rec.stdout"
    PLATFORM_SED='/^    hseFrequency: 8000000$/d' run_case hsesw - "${hse[@]}"
    check "hsesw: no crystal, HSEON then SW = HSE: recorded (RCC and flash), the RCC records TVI-RCC-HSE then TVI-RCC-VOS and nothing else, the flash guard TVI-FLASH-WAIT as a would-refuse and refuses nothing, the stock RCC runs on (CFGR reads SWS = HSE, 0x12), the marker and rcc's end follow, never a pass, nothing throws; enforcing, TVI-RCC-HSE refuses first and nothing throws (TVI-WO-1204 (3) P2; TVI-WO-1314)" \
      "[ \$r = 1 ] && python3 -I -c 'import json, re, sys
w = [(m.group(1), json.loads(m.group(2))) for m in (re.search(r\" (rcc|flashController): (\\{\\\"tviburi\\\":.*\\})\$\", l) for l in open(sys.argv[1])) if m]
rcc = [j[\"rule\"] for p, j in w if p == \"rcc\" and j[\"tviburi\"] == \"would-refuse\"]
fl = [(j[\"tviburi\"], j[\"rule\"]) for p, j in w if p == \"flashController\" and j[\"tviburi\"] in (\"would-refuse\", \"refusal\")]
sys.exit(0 if rcc == [\"TVI-RCC-HSE\", \"TVI-RCC-VOS\"] and fl and all(t == \"would-refuse\" for t, r in fl) and (\"would-refuse\", \"TVI-FLASH-WAIT\") in fl else 1)' '$work/hsesw-rec/renode-log.txt' \
       && [ \"\$(console hsesw-rec | grep -A1 -x TVIBURI-MARK-AFTER | tail -n1)\" = 0x00000012 ] && grep -q ' rcc: {\"tviburi\":\"end\"' '$work/hsesw-rec/renode-log.txt' \
       && ! grep -q 'Frequency must be greater than 0' '$work/hsesw-rec/renode.out' \
       && [ \$rc = 3 ] && records hsesw 'recs[0][\"rule\"] == \"TVI-RCC-HSE\" and recs[0][\"kind\"] == \"unmodeled\"' && ! grep -q 'Frequency must be greater than 0' '$work/hsesw/renode.out'" ;;
  hse-none)
    PLATFORM_SED='/^    hseFrequency: 8000000$/d' run_case hse-none hse-on "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "hse-none: on a platform that declares no hseFrequency, the HSE's start refuses, TVI-RCC-HSE, unmodeled, naming HSEON, p384 and the firmware's PC; no 8 MHz default (TVI-WO-1300b (4))" \
      "[ \$rc = 3 ] && ! grep -q '^    hseFrequency' '$work/hse-none/platform.repl' && records hse-none 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-HSE\" and recs[0][\"kind\"] == \"unmodeled\" and recs[0][\"bit\"] == \"RCC_CR.HSEON (bit 16) = 1\" and \"p384\" in recs[0][\"citation\"] and recs[0][\"access\"][\"pc\"] != \"none\"'" ;;
  hse-zero)
    PLATFORM_SED='s/^    hseFrequency: 8000000$/    hseFrequency: 0/' run_case hse-zero hse-on "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "hse-zero (adversarial): hseFrequency declared 0 is no frequency: the HSE's start refuses, TVI-RCC-HSE, unmodeled (0 Hz would pass the flash guard's latency)" \
      "[ \$rc = 3 ] && grep -qx '    hseFrequency: 0' '$work/hse-zero/platform.repl' && records hse-zero 'len(recs) == 1 and recs[0][\"rule\"] == \"TVI-RCC-HSE\" and recs[0][\"kind\"] == \"unmodeled\"'" ;;
  hse-declared)
    hse='python "import System; B = System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance; g = self.Machine[\"sysbus.rcc\"]; i = g.GetType().GetField(\"inner\", B).GetValue(g); print(\"HSE guard=\" + str(g.HseFrequency) + \" stock=\" + str(i.GetType().GetField(\"hseFrequency\", B).GetValue(i)))"'
    PLATFORM_SED='s/^    hseFrequency: 8000000$/    hseFrequency: 16000000/' run_case hse-declared hse-on "$hse" "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "hse-declared: with 16 MHz declared the same start passes, and 16 MHz reaches the guard and the owned stock RCC (usart-idlehse computes 64 MHz from it)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/hse-declared.stdout' && has hse-declared -q 'HSE guard=16000000 stock=16000000' && console hse-declared | grep -A1 -x TVIBURI-MARK-AFTER | tail -n1 | grep -qx 0xAF7E0002" ;;
  adc)
    run_case adc adc "$run" 'echo "TVIBURI-MARK-AFTER"' "$after"
    check "adc: the armed Sentinel-03 run's refused RCC writes, in its values (ADC12EN, ADC3EN; ADC12LPEN, ADC3LPEN, USART2LPEN, TIM1LPEN cleared) pass with no record (TVI-WO-1300b (3), ruled Q1)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/adc.stdout' && console adc | grep -A1 -x TVIBURI-MARK-AFTER | tail -n1 | grep -qx 0xAF7E0002" ;;
  mco)
    # TVI-WO-1300d (ruled 2026-12-01T05:16Z Q1): ArduPilot's RCC_CFGR word on an HSE build (MCO1 = 010 hse_ck, MCO1PRE = 4, MCO2 = 000,
    # MCO2PRE = 4; R5, PC 0x081088B8), written before HSEON as ChibiOS writes it and p391 recommends: passes, and the four MCO
    # fields read back from the guard's copy (the stock model drops them); a machine Reset clears them (p391-392: reset 0).
    run_case mco - 'sysbus WriteDoubleWord 0x58024410 0x08908800' 'echo "R-CFGR"' 'sysbus ReadDoubleWord 0x58024410' 'machine Reset' \
      'echo "R-RESET"' 'sysbus ReadDoubleWord 0x58024410'
    check "mco: RCC_CFGR = 0x08908800 (MCO1 = hse_ck with the HSE not started, MCO1PRE /4, MCO2 sys_ck /4) passes with no record and its four MCO fields read back (0x08908000: RTCPRE, 13:8, stays acknowledged A2 and dropped by the stock model); 0 after machine Reset" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/mco.stdout' && console mco | grep -A1 -x R-CFGR | tail -n1 | grep -qx 0x08908000 && console mco | grep -A1 -x R-RESET | tail -n1 | grep -qx 0x00000000" ;;
  rtcen)
    run_case rtcen rtcen "$run" 'echo "TVIBURI-MARK-AFTER"' "$after" 'echo "R-BDCR0"' 'sysbus ReadDoubleWord 0x20000108' 'echo "R-BKP"' 'sysbus ReadDoubleWord 0x2000010C' 'echo "R-BDCR1"' 'sysbus ReadDoubleWord 0x20000110'
    check "rtcen: RCC_BDCR.RTCEN reads 0 at construction (p427); ArduPilot's set_rtc_backup order (BDCR written 0, an RTC backup register, RTCEN written 1) passes with no record; the BDCR write of 0 leaves rtc unlocked (its backup register reads back: RTCAPBEN = 1, p471); RTCEN reads 1 after (TVI-WO-1300b (5), ruled Q4)" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/rtcen.stdout' && console rtcen | grep -A1 -x TVIBURI-MARK-AFTER | tail -n1 | grep -qx 0xAF7E0002 && console rtcen | grep -A1 -x R-BDCR0 | tail -n1 | grep -qx 0x00000000 && console rtcen | grep -A1 -x R-BKP | tail -n1 | grep -qx 0xA5A50001 && console rtcen | grep -A1 -x R-BDCR1 | tail -n1 | grep -qx 0x00008000" ;;
  rtcen-reset)
    run_case rtcen-reset - 'echo "R-0"' 'sysbus ReadDoubleWord 0x58024470' 'sysbus WriteDoubleWord 0x58024470 0x00008000' 'machine Reset' 'echo "R-RESET"' 'sysbus ReadDoubleWord 0x58024470' \
      'sysbus WriteDoubleWord 0x58024470 0x00000000' 'sysbus WriteDoubleWord 0x58004054 0x5A5A0002' 'echo "R-0B"' 'sysbus ReadDoubleWord 0x58024470' 'echo "R-BKP"' 'sysbus ReadDoubleWord 0x58004054'
    check "rtcen-reset: RTCEN reads 0 at construction, is kept across machine Reset (p427: only a backup domain reset clears it), and written back to 0 it reads 0 while rtc stays unlocked (its backup register reads back), with no record" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/rtcen-reset.stdout' && console rtcen-reset | grep -A1 -x R-0 | tail -n1 | grep -qx 0x00000000 && console rtcen-reset | grep -A1 -x R-RESET | tail -n1 | grep -qx 0x00008000 && console rtcen-reset | grep -A1 -x R-0B | tail -n1 | grep -qx 0x00000000 && console rtcen-reset | grep -A1 -x R-BKP | tail -n1 | grep -qx 0x5A5A0002" ;;
  *) echo "unknown case $t" >&2; exit 2 ;;
  esac
done

echo "$fails failed"
[ $fails = 0 ]
