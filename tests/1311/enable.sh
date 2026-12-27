#!/usr/bin/env bash
# tests/1311/enable.sh [SRC] — TVI-WO-1311's acceptance cases for the clock-off rule (RUL-18, amended 2026-12-24): one per guard class,
# run on the host as tests/1308/pwr.sh is: each case one container in the pinned tools image (tests/spike.sh's IMAGE), no network,
# the source read-only. SRC defaults to a `git archive HEAD` export. tests/spike.sh runs each case as enable-<case> in its acceptance
# group.
#   TVIBURI_TESTS="gpio dma ..."  run only these cases.
#   TVIBURI_CI=1                  plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed. Each case is monitor-only, on the board as it is, from reset with every bus clock off
# (the supply and Scale 1 first, tests/1309/supply.resc, so that the enable set at the end meets no RCC rule):
# writes that change nothing (the held value; a write-1-to-clear with no flag set, by effect, ruled 2026-12-24T14:48Z (a)) pass with
# no record, then one write that changes the register refuses TVI-<CLASS>-ENABLE, predicted-fault, naming the instance's enable
# bit and p373; the enable is then set and the register read back at its reset value (the refused write never landed). No access
# meets the bus lock (every gated guard stays unlocked). Pages: RM0433 Rev 9 §8.5.10 p373; Table 8 p129-133 (addresses).
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="gpio tim dma dmamux usart i2c i2cclear adc spi oscsys oscpll oscgap oscfree adcjdr reads"
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/enable.XXXXXX")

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

run_case() { # run_case <name> <monitor lines...>
  local name=$1; shift
  mkdir -p "$work/$name"
  { cat "$src/scripts/prelude.resc"; echo "include @/repo/tests/1309/supply.resc"; printf '%s\n' "$@"; echo 'echo "TVIBURI-END"'; echo "quit"; } > "$work/$name/run.resc"
  rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards)
  ' </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "--- $name: exit $rc"; grep -E '^(CHECK|PROBLEM)' "$work/$name.stdout" || true
}

zeros() { local n=$1 x v; shift; for x; do v=$(readout "$n" "$x"); [ -n "$v" ] && [ $((v)) = 0 ] || return 1; done; }   # zeros <name> <label>...: each read 0
readout() { "$src/scripts/monitor-output" "$work/$1/renode.out" | grep -A1 -x "R-$2" | tail -n1; }
unlocked() { ! grep -q 'locked peripheral' "$work/$1/renode-log.txt"; }
refuses() { # refuses <name> <peripheral> <enable bit> <rule:register:value>...: the run refused, with exactly these records in order;
  # each TVI-*-ENABLE record predicted-fault, naming the enable bit and p373, for a write
  [ "$rc" = 3 ] && python3 -I -c '
import json, sys
recs = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL ")]
want = [a.split(":") for a in sys.argv[4:]]
ok = len(recs) == len(want)
for r, (rule, reg, value) in zip(recs, want):
    ok = ok and r["rule"] == rule and r["peripheral"] == "sysbus." + sys.argv[2] and r["register"] == reg and int(r["access"]["value"], 16) == int(value, 16)
    if rule.endswith("-ENABLE"):
        ok = ok and r["kind"] == "predicted-fault" and r["bit"] == sys.argv[3] + " = 0" and "-bit write of " in r["condition"] and "RM0433 Rev 9 \u00a78.5.10 p373" in r["citation"]
sys.exit(0 if ok else 1)
' "$work/$1.stdout" "$2" "$3" "${@:4}"
}
osc() { # osc <name> <kind> <citation part>: the run's one record is of this kind and cites this
  python3 -I -c '
import json, sys
recs = [json.loads(l[8:]) for l in open(sys.argv[1]) if l.startswith("REFUSAL ")]
sys.exit(0 if len(recs) == 1 and recs[0]["kind"] == sys.argv[2] and sys.argv[3] in recs[0]["citation"] else 1)
' "$work/$1.stdout" "$2" "$3"
}
reads() { # reads <name> <peripheral:register:CLASS>...: the run passed, with exactly these acknowledged records, in order, each a clock-off
  # read (TVI-WO-1311 stage 2): class acknowledged, served 0, its TVI-*-ENABLE rule and enable bit, citing p373
  [ "$rc" = 0 ] && grep -qx 'CHECK PASS' "$work/$1.stdout" && python3 -I -c '
import json, sys
recs = [json.loads(l[13:]) for l in open(sys.argv[1]) if l.startswith("ACKNOWLEDGED ")]
want = [a.split(":") for a in sys.argv[2:]]
ok = len(recs) == len(want)
for r, (p, reg, rule) in zip(recs, want):
    ok = ok and r["peripheral"] == "sysbus." + p and r["register"] == reg and r["field"] == reg + " (read, bus clock off)" and r["class"] == "acknowledged"
    ok = ok and r["value"] == "0x0" and r["rule"] == "TVI-" + rule + "-ENABLE" and r["bit"].endswith(" = 0, read") and "RM0433 Rev 9 \u00a78.5.10 p373" in r["citation"]
sys.exit(0 if ok else 1)
' "$work/$1.stdout" "${@:2}"
}
w() { echo "sysbus WriteDoubleWord $1 $2"; }
r() { echo "echo \"R-$1\""; echo "sysbus ReadDoubleWord $2"; }
. "$src/tests/1309/pins.sh"   # pin_lines (TVI-WO-1309 S4a): i2cclear starts I2C1

for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
  gpio)   # GPIOA (0x58020000): OTYPER (p541) its reset value 0; BSRR resetting PA0 with ODR.0 = 0 (p544); LCKR = 0 (p545, no key);
          # then OTYPER.OT0 = 1
    run_case gpio "$(w 0x58020004 0)" "$(w 0x58020018 0x00010000)" "$(w 0x5802001C 0)" "$(w 0x58020004 1)" \
      "$(w 0x580244E0 0x1)" "$(r OTYPER 0x58020004)"
    check "gpio: GPIOA, GPIOAEN = 0: OTYPER rewritten 0, a BSRR reset of a low pin and LCKR = 0 pass; OTYPER = 1 refuses TVI-GPIO-ENABLE; enabled, OTYPER reads 0" \
      "refuses gpio gpioPortA RCC_AHB4ENR.GPIOAEN TVI-GPIO-ENABLE:GPIOA_OTYPER:0x1 && [ \"\$(readout gpio OTYPER)\" = 0x00000000 ] && unlocked gpio" ;;
  tim)    # TIM1 (0x40010000): ARR its reset value 0xFFFF (p1609); SR = ~UIF with no flag set (rc_w0, p1597); EGR = 0; then ARR =
          # 0x1234, and EGR.UG (p1599), which always acts
    run_case tim "$(w 0x4001002C 0xFFFF)" "$(w 0x40010010 0xFFFFFFFE)" "$(w 0x40010014 0)" "$(w 0x4001002C 0x1234)" "$(w 0x40010014 1)" \
      "$(w 0x580244F0 0x1)" "$(r ARR 0x4001002C)"
    check "tim: TIM1, TIM1EN = 0: ARR rewritten 0xFFFF, SR = 0xFFFFFFFE with no flag set and EGR = 0 pass; ARR = 0x1234 and EGR = UG refuse TVI-TIM-ENABLE; enabled, ARR reads 0xFFFF" \
      "refuses tim timer1 RCC_APB2ENR.TIM1EN TVI-TIM-ENABLE:TIMx_ARR:0x1234 TVI-TIM-ENABLE:TIMx_EGR:0x1 && [ \"\$(readout tim ARR)\" = 0x0000FFFF ] && unlocked tim" ;;
  dma)    # DMA1 (0x40020000): S0CR = 0, its reset value; LIFCR and HIFCR all ones with no flag set (ChibiOS dmaInit); then S0PAR
    run_case dma "$(w 0x40020010 0)" "$(w 0x40020008 0xFFFFFFFF)" "$(w 0x4002000C 0xFFFFFFFF)" "$(w 0x40020018 0x40013020)" \
      "$(w 0x580244D8 0x1)" "$(r S0PAR 0x40020018)"
    check "dma: DMA1, DMA1EN = 0: S0CR rewritten 0 and LIFCR, HIFCR = 0xFFFFFFFF with no flag set pass (dmaInit); S0PAR written refuses TVI-DMA-ENABLE; enabled, S0PAR reads 0" \
      "refuses dma dma1 RCC_AHB1ENR.DMA1EN TVI-DMA-ENABLE:DMA_SxPAR:0x40013020 && [ \"\$(readout dma S0PAR)\" = 0x00000000 ] && unlocked dma" ;;
  dmamux) # DMAMUX1 (0x40020800): C0CR = 0; CFR and RGCFR all flags with none set; then C0CR.DMAREQ_ID = 37
    run_case dmamux "$(w 0x40020800 0)" "$(w 0x40020884 0xFFFF)" "$(w 0x40020944 0xFF)" "$(w 0x40020800 0x25)" \
      "$(w 0x580244D8 0x1)" "$(r C0CR 0x40020800)"
    check "dmamux: DMAMUX1, DMA1EN = DMA2EN = 0: C0CR rewritten 0 and CFR, RGCFR with no flag set pass; C0CR = 0x25 refuses TVI-DMAMUX-ENABLE; enabled, C0CR reads 0" \
      "refuses dmamux dmamux1 'RCC_AHB1ENR.DMA1EN and DMA2EN' TVI-DMAMUX-ENABLE:DMAMUX1_C0CR:0x25 && [ \"\$(readout dmamux C0CR)\" = 0x00000000 ] && unlocked dmamux" ;;
  usart)  # USART2 (0x40004400): BRR = 0; ICR clearing PE, FE, NE, ORE, IDLE with none set; RQR = 0; then BRR = 0x683, and TDR = 0,
          # which always queues a frame (p2098)
    run_case usart "$(w 0x4000440C 0)" "$(w 0x40004420 0x1F)" "$(w 0x40004418 0)" "$(w 0x4000440C 0x683)" "$(w 0x40004428 0)" \
      "$(w 0x580244E8 0x20000)" "$(r BRR 0x4000440C)"
    check "usart: USART2, USART2EN = 0: BRR rewritten 0, ICR = 0x1F with no flag set and RQR = 0 pass; BRR = 0x683 and TDR = 0 refuse TVI-USART-ENABLE; enabled, BRR reads 0" \
      "refuses usart usart2 RCC_APB1LENR.USART2EN TVI-USART-ENABLE:USART_BRR:0x683 TVI-USART-ENABLE:USART_TDR:0 && [ \"\$(readout usart BRR)\" = 0x00000000 ] && unlocked usart" ;;
  i2c)    # I2C1 (0x40005400): TIMINGR = 0; ICR all clears with no flag set; CR2 = 0 (no START, STOP or NACK); ISR = 0 (TXE, TXIS
          # untouched); then TIMINGR, CR2.START (p2005) and TXDR = 0 (p2014), which always act
    run_case i2c "$(w 0x40005410 0)" "$(w 0x4000541C 0x3F38)" "$(w 0x40005404 0)" "$(w 0x40005418 0)" "$(w 0x40005410 0x10707DBC)" \
      "$(w 0x40005404 0x2000)" "$(w 0x40005428 0)" "$(w 0x580244E8 0x200000)" "$(r TIMINGR 0x40005410)"
    check "i2c: I2C1, I2C1EN = 0: TIMINGR rewritten 0, ICR = 0x3F38 with no flag set, CR2 = 0 and ISR = 0 pass; TIMINGR, CR2 = START and TXDR = 0 refuse TVI-I2C-ENABLE; enabled, TIMINGR reads 0" \
      "refuses i2c i2c1 RCC_APB1LENR.I2C1EN TVI-I2C-ENABLE:I2C_TIMINGR:0x10707DBC TVI-I2C-ENABLE:I2C_CR2:0x2000 TVI-I2C-ENABLE:I2C_TXDR:0 && [ \"\$(readout i2c TIMINGR)\" = 0x00000000 ] && unlocked i2c" ;;
  i2cclear) # I2C1 started (I2C1EN, its pins, TIMINGR, PE), PE cleared, I2C1EN cleared; a held TIMINGR write and a CR1 read, both
          # dropped, are no access to the port (as under the bus lock on main); I2C1EN set again and PE set refuses TVI-I2C-RESET
    mapfile -t pins < <(pin_lines i2c1)
    run_case i2cclear "$(w 0x580244E8 0x200000)" "${pins[@]}" "$(w 0x40005410 0x10C7123C)" "$(w 0x40005400 1)" "$(w 0x40005400 0)" \
      "$(w 0x580244E8 0)" "$(w 0x40005410 0x10C7123C)" "sysbus ReadDoubleWord 0x40005400" "$(w 0x580244E8 0x200000)" "$(w 0x40005400 1)"
    check "i2cclear: PE cleared, then with I2C1EN = 0 a held TIMINGR write and a CR1 read, then PE set: TVI-I2C-RESET, as on main (the dropped accesses are none)" \
      "refuses i2cclear i2c1 - TVI-I2C-RESET:I2C_CR1:0x1 && unlocked i2cclear" ;;
  adc)    # ADC1 (0x40022000): SQR1 = 0; ISR all flags with none set; CR its reset value (DEEPPWD = 1, no command); then SQR1.SQ1 = 1,
          # and CR.ADEN (p1011), a command
    run_case adc "$(w 0x40022030 0)" "$(w 0x40022000 0x7FF)" "$(w 0x40022008 0x20000000)" "$(w 0x40022030 0x40)" "$(w 0x40022008 0x20000001)" \
      "$(w 0x580244D8 0x20)" "$(r SQR1 0x40022030)"
    check "adc: ADC1, ADC12EN = 0: SQR1 rewritten 0, ISR = 0x7FF with no flag set and CR rewritten 0x20000000 pass; SQR1 = 0x40 and CR.ADEN refuse TVI-ADC-ENABLE; enabled, SQR1 reads 0" \
      "refuses adc adcM1S2 RCC_AHB1ENR.ADC12EN TVI-ADC-ENABLE:ADC_SQR1:0x40 TVI-ADC-ENABLE:ADC_CR:0x20000001 && [ \"\$(readout adc SQR1)\" = 0x00000000 ] && unlocked adc" ;;
  spi)    # SPI1 (0x40013000): CFG1 its reset value 0x00070007; IFCR all clears with no flag set; CR1 = 0; then CFG1.DSIZE = 3, TXDR = 0
          # (a frame, p2227), and offset 0x1C, no register (TVI-SPI-FIELD's, clocked or not)
    run_case spi "$(w 0x40013008 0x00070007)" "$(w 0x40013018 0xFF8)" "$(w 0x40013000 0)" "$(w 0x40013008 0x00070003)" "$(w 0x40013020 0)" \
      "$(w 0x4001301C 0)" "$(w 0x580244F0 0x1000)" "$(r CFG1 0x40013008)"
    check "spi: SPI1, SPI1EN = 0: CFG1 rewritten 0x00070007, IFCR = 0xFF8 with no flag set and CR1 = 0 pass; CFG1 = 0x00070003 and TXDR = 0 refuse TVI-SPI-ENABLE, offset 0x1C TVI-SPI-FIELD; enabled, CFG1 reads 0x00070007" \
      "refuses spi spi1 RCC_APB2ENR.SPI1EN TVI-SPI-ENABLE:SPI_CFG1:0x00070003 TVI-SPI-ENABLE:SPI_TXDR:0 'TVI-SPI-FIELD:SPI offset 0x1C:0' && [ \"\$(readout spi CFG1)\" = 0x00070007 ] && unlocked spi" ;;
  oscsys) # TVI-RCC-OSC: the HSI the system clock from reset (SW = 000); RCC_CR rewritten its reset value 0x25 (HSION kept) passes; then
          # HSION cleared (0x24): p341 and p386 agree, the clear is not allowed
    run_case oscsys "$(w 0x58024400 0x25)" "$(w 0x58024400 0x24)" "$(r CR 0x58024400)"
    check "oscsys: with the HSI the system clock, RCC_CR = 0x25 passes and HSION cleared refuses TVI-RCC-OSC, predicted-fault (p341, p386); HSION still reads 1" \
      "refuses oscsys rcc - TVI-RCC-OSC:RCC_CR:0x24 && osc oscsys predicted-fault 'p341; ' && [ \$(( \$(readout oscsys CR) & 1 )) = 1 ]" ;;
  oscpll) # PLL1 on the HSI (PLLSRC = 00 and DIVM1 = 32 at reset: 2 MHz) with DIVN1 = 100 (PLL1DIVR 0x01010263: VCO 200 MHz, p_ck
          # 100 MHz, within every bus's limit at Scale 1, DS12117 Rev 10 Table 111 p210) and the system clock (SW = 011); then HSION cleared, PLL1ON kept: both
          # texts agree
    run_case oscpll "$(w 0x58024430 0x01010263)" "$(w 0x58024400 0x01000001)" "$(w 0x58024410 0x3)" "$(w 0x58024400 0x01000000)"
    check "oscpll: with the HSI PLL1's reference and PLL1 the system clock, HSION cleared refuses TVI-RCC-OSC, predicted-fault" \
      "refuses oscpll rcc - TVI-RCC-OSC:RCC_CR:0x01000000 && osc oscpll predicted-fault 'p341; '" ;;
  oscgap) # The gap: CSION set, SW = CSI (001), PLL1 on the HSI (PLLSRC = 00) but not the system clock; then HSION cleared
    run_case oscgap "$(w 0x58024400 0xA5)" "$(w 0x58024410 0x1)" "$(w 0x58024400 0x010000A5)" "$(w 0x58024400 0x01000080)"
    check "oscgap: with the HSI PLL1's reference, PLL1 on but not the system clock, HSION cleared refuses TVI-RCC-OSC, unmodeled, naming the clash of p341 and p386" \
      "refuses oscgap rcc - TVI-RCC-OSC:RCC_CR:0x01000080 && osc oscgap unmodeled 'p341 against ' && grep -q 'RM0433 contradicts itself here' '$work/oscgap.stdout'" ;;
  oscfree) # The HSI feeding nothing: CSION set, SW = CSI, PLL1 off; HSION cleared passes, and HSION reads 0
    run_case oscfree "$(w 0x58024400 0xA5)" "$(w 0x58024410 0x1)" "$(w 0x58024400 0x80)" "$(r CR 0x58024400)"
    check "oscfree: with the HSI neither the system clock nor PLL1's reference, HSION cleared passes with no record, and HSION reads 0" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/oscfree.stdout' && [ \$(( \$(readout oscfree CR) & 1 )) = 0 ]" ;;
  adcjdr) # ADC1 clocked (ADC12EN): JDR1 (read-only, §25.6.18 p1031; reads 0, the injected group not modeled, ruled 2026-11-25T21:17Z
          # Q12) written 0x1234 passes, as silicon ignores it, and still reads 0 (the guard stored it before TVI-WO-1311, ruled 15:37Z)
    run_case adcjdr "$(w 0x580244D8 0x20)" "$(w 0x40022080 0x1234)" "$(r JDR1 0x40022080)"
    check "adcjdr: ADC1's JDR1 written 0x1234 passes and reads 0: read-only, never stored" \
      "[ \$rc = 0 ] && grep -qx 'CHECK PASS' '$work/adcjdr.stdout' && [ \"\$(readout adcjdr JDR1)\" = 0x00000000 ]" ;;
  reads)  # TVI-WO-1311 stage 2 (RUL-18's read clause, amended 2026-12-24): from reset, every bus clock off, one read per class of a
          # register whose stock value is not 0 where one is (GPIOA_MODER 0xABFFFFFF p541, TIM1_ARR 0xFFFF p1609, DMA1_S0FCR 0x21 p667,
          # USART2_ISR, I2C1_ISR TXE p2011, ADC1_CR DEEPPWD p1011, SPI1_CFG1 0x00070007 p2218), USART2_ISR twice, and DMA1 offset 0xD0
          # (no register); SPI1_CFG2 by a 16-bit and SPI1_CR2 by an 8-bit read (SPI records a narrow clock-off read before its width
          # rule): each serves 0 and records once per register, acknowledged, not refused
    run_case reads "$(r MODER 0x58020000)" "$(r ARR 0x4001002C)" "$(r FCR 0x40020024)" "$(r HOLE 0x400200D0)" "$(r C0CR 0x40020800)" \
      "$(r ISR 0x4000441C)" "$(r ISR2 0x4000441C)" "$(r I2CISR 0x40005418)" "$(r CR 0x40022008)" "$(r CFG1 0x40013008)" \
      'echo "R-CFG2"' 'sysbus ReadWord 0x4001300C' 'echo "R-CR2"' 'sysbus ReadByte 0x40013004'
    check "reads: with every bus clock off, a read of each class serves 0 and passes, recorded once per register as acknowledged (p373), a hole by its offset" \
      "reads reads gpioPortA:GPIOA_MODER:GPIO timer1:TIMx_ARR:TIM dma1:DMA_SxFCR:DMA 'dma1:offset 0xD0:DMA' dmamux1:DMAMUX1_C0CR:DMAMUX usart2:USART_ISR:USART i2c1:I2C_ISR:I2C adcM1S2:ADC_CR:ADC spi1:SPI_CFG1:SPI spi1:SPI_CFG2:SPI spi1:SPI_CR2:SPI && zeros reads MODER ARR FCR HOLE C0CR ISR ISR2 I2CISR CR CFG1 CFG2 CR2" ;;
  *) echo "unknown case: $t" >&2; exit 2 ;;
  esac
done
[ $fails -eq 0 ] && echo "ALL PASS" || echo "$fails FAILED"
[ $fails -eq 0 ]
