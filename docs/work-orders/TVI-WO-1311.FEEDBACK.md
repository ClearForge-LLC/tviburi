# TVI-WO-1311 FEEDBACK

Builder: `tvi1311`, 2026-12-24.
- **Stage (1):** predictions committed first (`spike/1311/PREDICTIONS.md`, d19f824), then measured (`spike/1311/RESULTS.md`).
- **The stop:** posted at 14:37Z. The architect ruled (a) at 14:48Z, by effect. (b), the read clause, went to Scotty.
- **Stage (2):** the write side, built to (a). The read side waits on (b).
- **The leans, ruled at 15:37Z:**
  - the oscillator clears: `predicted-fault` where the texts agree, `unmodeled` naming the clash in the gap, a bench row for the gap;
  - holes keep their FIELD rule;
  - width before clock;
  - recorded mode as RUL-19 says;
  - 1300b (2)'s reversal accepted;
  - the ADC JDR store fixed here;
  - `bdma` and 1309-F17/F18/F20 not in 1311.
- **Staging:** one PR per stage. Stage 1 is the write side with TVI-RCC-OSC; stage 2 is the read side after (b).

## The predictions, scored

| # | Predicted | Measured | Score |
|---|---|---|---|
| P1 | SPI1 refuses TVI-SPI-ENABLE, the held value too | Control (RESULTS §1): refused, read and write | ✔ |
| P2-P4 | GPIO, TIM1/8 and DMA1/2 are dropped at the bus with a `sysbus` Warning, no record. 1309-F14's "stores the write" is wrong | Plain control: the lock Warning for each, no record | ✔ |
| P5 | DMAMUX1 drops the access in its own guard, silently | Plain control: nothing logged at all | ✔ |
| P6 | The watched guards are dropped at the bus; `i2c3` has no enable rule | The Warning for USART2, I2C3 and ADC12; I2C3EN is absent from `Clocked` | ✔ |
| P7 | Flash, PWR and RCC have no ENR bit, so the rule does not reach them | By reading (p455-471); not refused | ✔ (read, not run) |
| P8 | The gap is the missing record, not a stored write | As P2-P6 | ✔ |
| P9 | Unlocked, the stock models would store a clock-off write | Not measured: the probe dropped the access as the lock did | not scored |
| P10 | The probe logs each planted access | Every planted access logged; GPIOB, with its enable set, logged nothing | ✔ |
| P11 | 5-30 suite cases touch a clock-off peripheral, mostly by reads | 24 cases; 19 write, 5 only read (RESULTS §5). 15 failed as written on the stage-1 build: 6 DMA cases whose streams wrote an unclocked USART's TDR, 7 that asserted the lock, and 2 blocked clears | ✔ count / ✘ "mostly by reads", ✘ "few would change" |
| P12 | Both boots touch DMA1/2 with the clock off (`dmaInit`), at about 60%, a stop | Both boots: S0-S7CR = 0 and LIFCR/HIFCR = ~0, pc in `dmaInit`; the stop was made | ✔ |
| P13 | No boot touches GPIO, TIM, USART, I2C, ADC or SPI with the clock off | I2C1 and I2C2 (`i2c_lld_start`: CR1 read and CR1 = 0) and USART2/3/6 (`set_options`: CR1-3 reads) do | ✘ |
| P14 | HSI's bit text and prose disagree; HSE and CSI follow the bit text unless their prose differs | All three disagree: the prose on p340-342 against the bit texts on p384-386 | ✔, widened |
| P15 | The stock RCC clears the bit on a blocked clear | It keeps the bit, on the prose's condition, with a Warning (L137-184, L1568-1578) | ✘ |
| P16 | Only `rcc-oscclear` and at most two RCC cases write a blocked clear; no boot does | Boots: none. Cases: `rcc-oscsys` and `rcc-blocked`. `rcc-oscclear`'s HSEON clear is not blocked, because the HSE feeds PLL2 only | ✔ boots and "at most two" / ✘ `oscclear` |
| P17 | Stage (a) at least 1,000 changed lines, mostly case preludes | No prelude changed: the guards ask the RCC guard, so a case's set-up is untouched. The write side: about 660 lines of model and tests | ✘ |

## Findings

- **F1. 1309-F14 described a counterfactual.**
  - On main, every clock-off access to a gated peripheral but SPI was dropped silently: by the bus lock, or by DMAMUX's own `Clocked()`.
  - It was never stored. The gap was the missing record (P2-P8).
- **F2. ChibiOS writes DMA, I2C and USART registers before their clocks are on:**
  - `dmaInit`, `stm32_dma.c:454-466`;
  - `i2c_lld_start` `:939`, before `:942`;
  - `UARTDriver::set_options`, `UARTDriver.cpp:1574-1576`.

  Every such write changes nothing by effect (ruling (a)), so both enforcing boots pass on the write side. The reads are (b)'s.
- **F3. The manual's oscillator-clear conditions disagree** (RESULTS §4). The stock RCC follows the prose, silently.
  - **Built as ruled:** `TVI-RCC-OSC`.
    - `predicted-fault` with the oscillator the system clock, or PLL1's reference with PLL1 the system clock (both texts);
    - `unmodeled` in the gap, its condition naming the clash ("RM0433 contradicts itself here");
    - bench rows R15 (agreed) and R10 (the gap; TVI-WO-1300a (5)'s row, re-pointed as F12 records).
  - **Before, the gap was refused only indirectly:** the stock model clears the bit, then `TVI-RCC-PLL-REF` finds PLL1 with no reference. `TVI-RCC-OSC` now runs first and names the cause.
- **F4. The ADC guard's `Pass` stored a write to read-only JDR1-4** and served it back, where silicon reads 0. It was found by the read-only audit.
  - **Fixed here, as ruled:** JDR1-4 join DR, CSR, CDR and CDR2 as ignored writes.
  - Case `enable-adcjdr`; mutant CK46.
- **F5. `bdma` is unguarded and is written 9 times with its clock off in the hse boot.** It is out of scope (RUL-13's queue).
- **F6. A clock-off write's order of rules:**
  - The holding rules (TVI-LOAD, CONFIG) and the width rules run before the clock rule, so a narrow clock-off write refuses WIDTH.
  - A write to an offset with no register keeps its own FIELD rule, `unmodeled`, clocked or not.
  - On main the bus lock dropped all of these first.
- **F7. Recorded mode:** a would-refuse clock-off write now lands in the twin, as every recorded rule does (RUL-19). On main the bus lock dropped it in both modes.
- **F8. The guards' "unknown alias" branch (`unmodeled`) is built but not planted:** every alias on the board has a rule. A case needs a platform fixture with an unrecognised alias.
- **F9. TVI-WO-1300b (2)'s "never unlocked" is reversed** (accepted 15:37Z).
  - **On main:** "a guard this RCC guard watches and never unlocks (TVI-WO-1300b (2)): the USART guards and the I2C guards" (`GuardedSTM32H7_RCC.cs` L106 at d19f824; L182 "watched, never unlocked (1300b (2))").
  - **Now:** every gated guard, the watched ones included, stays unlocked and judges a clock-off access by its own rule.
  - **Still as 1300b (2) ruled:** a watched guard is watched for a kernel clock lost under it (TVI-RCC-CLOCK).

- **F10. 15 suite cases failed as written on the stage-1 build;** each now asserts the ruled behaviour. RESULTS §5 has the measurement.
  - **Earlier rulings these rewrites touch** (each case's text names it):
    - TVI-WO-1303 Q7 (`dma-clock`);
    - TVI-WO-1306 Q7 (`i2c-clock`);
    - TVI-WO-1308 Q4 (`dmamux-clock`);
    - TVI-WO-1305 WO (2) (`usart-clock`);
    - TVI-WO-1300b (3) Q1 (`rcc-adc3`: ADC3EN stays a modeled bus enable that reads back; only "locked at reset" goes);
    - TVI-WO-1300a (`rcc-reset`'s last step).
  - **The fixtures (6):** `dma-reassert`, `dma-done`, `dma-disable`, `dma-usart23`, `dma-usart6` and `dmamux-livedone`.
    - Their streams write a USART's TDR, and the platform never set USARTxEN; the lock had hidden it.
    - Fix: monitor lines before the run, so no PC moves: `supply.resc`, then USART1EN and USART6EN (p470), USART2EN and USART3EN (p463). Their DMA checks are unchanged and pass.
    - `gpio-adv-monitor` sets GPIOAEN first.
  - **The lock's own cases (6),** now asserting the guard's refusal by name and that the instance is not locked. Each value still reads back as dropped:
    - `dma-clock`, `usart-clock`, `dmamux-clock`: TVI-X-ENABLE, predicted-fault;
    - `i2c-clock`: the read and the held 0 dropped, no record;
    - `rcc-reset`: TVI-TIM-ENABLE;
    - `rcc-adc3`: adc3 never locked.
  - **The blocked clears (2):** `rcc-oscsys` and `rcc-blocked` now run with the RCC guard recorded.
    - Each records exactly one would-refuse, TVI-RCC-OSC predicted-fault. The stock model keeps HSION, and nothing else records, as before (`rcc-blocked`'s firmware runs past its last write).
    - **Why recorded:** enforcing, TVI-RCC-OSC now drops the clear before the guard's trial of it (`KeptCr`). C23-keptCr and C30-trialKeptCr then survived (spike/1311 `mut19`), and the trial is only reached when the write lands.
    - The enforcing refusal is `enable-oscsys`'s and `enable-oscpll`'s (CK41-CK46).
  - **The ledger cases (7, not seen by the probe):** `rcc`, `gpio`, `timer`, `dma`, `usart`, `i2c` and `adc` list their guard's bench rows exactly. Each now lists the stage-1 rows.
  - **R15's bit** (and R10's, since F12) names `HSION (bit 0) = 0`, as the refusal does (the file's header), not a description.
- **F11. Mutant rows:**
  - **Re-anchored:** C26-syncAtRegister, TM20-read and S7-09-timTable, which lost their text to this diff (TM20 to the reduction's `Hole`). Each keeps its mutation.
  - **Retired: I231-lockedWhileOff** ("unlock the watched guards too"). It tested TVI-WO-1300b (2)'s "never unlocked", which F9 reverses; CK38 (`gated` to `guarded`) now mutates the inverse.
  - **Re-run before the gate** (`tests/mutants.sh`, 16:34:44-16:36:38Z, load 8.46 at start, 7.20 at end): the 16 old rows whose killing cases F10 rewrote, and the three re-anchored ones.
    - 17 were killed by their own cases.
    - C23-keptCr and C30-trialKeptCr were ALIVE; after the two cases went recorded, both were killed by them.

- **F12. `rcc-pll1src` and the gap's bench row.** CI's shard 5 on #110 found `rcc-pll1src` (TVI-WO-1300a (5)), which I had not run.
  - **The case:** it is the gap itself, HSION cleared while HSI feeds PLL1, PLL1 on, not sys_ck. It expected TVI-RCC-PLL-REF on PLL1ON; TVI-RCC-OSC now fires first, unmodeled, naming the clash. The case now expects that and passes.
  - **Why the probe could not flag it (the lesson):** the probe's OSCCLEAR hook wrapped the guard's one inner `RCC_CR` write, so it saw only clears that passed every rule.
    - On main, TVI-RCC-PLL-REF refused `pll1src`'s clear in enforcing mode, so the write never reached the hook.
    - A probe meant to find the cases a new rule will change must sit at the entry of the write path, before any rule can refuse, not where the write lands.
  - **R10 and R16:** R10 already asked the Nucleo the gap's question, so R16 repeated it. The amendment of TVI-WO-1300a (5)'s row, the architect's ruling at 2026-12-24T18:10Z:
    > **R10/R16:** keep R10's id, because the bench checklist I gave Scotty names it.
    > - Re-point R10's rule column to TVI-RCC-OSC / `HSION (bit 0) = 0`, and keep its procedure.
    > - Drop R16, which is new in this PR, so nothing published loses a row.
    > - Quote this note in FEEDBACK as the amendment of 1300a (5)'s row.

    Done: R10 is TVI-RCC-OSC / `HSION (bit 0) = 0` with its procedure unchanged, R16 is gone, and `rcc-ledger` lists R1-R15.

- **F13. R10 on silicon: refutes.** The silicon lets firmware stop PLL1's reference, and PLL1 does not flag it.
  - **The proving run** (the architect's note of 2026-12-24T20:10Z): the bench kit at 6d55870, about 20:08Z, the Nucleo (rev V), `~/bench-kit-results/rerun1.log`:
    ```
    CR_BEFORE=0x03074025 PLLCKSELR_BEFORE=0x02020200 CFGR_BEFORE=0x00000012
    CR_AFTER=0x03074000 CR_1MS=0x03074000 CR_7MS=0x03074000 CFGR_AFTER=0x00000012  -> refutes
    ```
  - **The setup R10's procedure asks for is proved** before the clear (decoded independently):
    - PLLCKSELR.PLLSRC = 00, so the HSI is PLL1's reference (DIVM1 = 32);
    - PLL1ON = PLL1RDY = 1;
    - HSION = HSIRDY = 1;
    - CFGR.SW = SWS = 010, so the system clock is the HSE (HSEBYP = 1: the Nucleo's ST-LINK MCO).
  - **After the clear:** HSION and HSIRDY are 0 at about 60 µs, 1 ms and 7 ms, while PLL1ON and PLL1RDY still read 1 at 7 ms.
  - **Verdict:** R10 `refutes`. The bit text's "not allowed" (p384-386) does not hold on rev V. §8.5.2 (p340-342) does: the clear takes effect, a silent loss of PLL1's clock.
  - **For a later work order:** this is evidence for making TVI-RCC-OSC's `unmodeled` band a `predicted-fault`, so that the twin refuses that clear by name, since silicon won't.
    - That is a RUL-18 change for the architect to write. It is **not built in #110** (ruled 20:10Z).
  - **My own error on the first run** (19:22Z, the same CR read-back, no PLLCKSELR):
    - I argued that PLL1RDY staying 1 after the clear proved PLL1 never depended on the HSI. This run refutes that inference: silicon keeps PLL1RDY = 1 with its reference stopped.
    - The first run probably had this setup too; it only lacked the proof.
    - What held was that the first run could not prove its setup. Requiring step 4's PLLCKSELR read (architect, 19:36Z) is what made this run decisive.
## Adversarial pass

A fresh read-only reviewer (Sonnet) took the write side's diff, without my conclusions. It found no false refusal or silent pass in any guard's held-value judgement, and no lock leak. I checked each item against the code.

- **A1. Fixed (966cb82): every access paid for the clock rule.**
  - The confirmed cost: each guard built its `State()` text, the register name and a closure on every access, clock on or not. DMA's state even reads DMAMUX1. GPIO BSRR, ADC DR and USART TDR are hot.
  - The fix: `Records.BusClockOn` answers first and allocates nothing. The rest is built only with the clock off.
  - DMA now names the register as its other rules do (`DMA_SxPAR`, the stream in the state).
- **A2. Fixed: I2C now restores `clearedLast` on an enforcing refusal too,** not only on a drop. Silicon ignores that write as well.
- **A3. Fixed: DMAMUX1's reads judged the clock before the width, its writes after.** Both now judge the width first (F6).
- **A4. Tabled, not changed: recorded mode lets a would-refuse clock-off write reach `Pass`,** so it can start a transfer or a conversion (F7). That is RUL-19's "as if no rule had fired", as for every recorded rule.
- **A5. Kept: conservative over-refusals:**
  - ADC: ADDIS, ADSTP or JADSTP written with nothing to stop;
  - USART: RQR.TXFRQ with an empty transmit side;
  - SPI: CSTART with SPE = 0.

  Each refuses where silicon would change nothing. None is in a measured firmware. A false refusal is loud, never a silent pass.
- **A6. Not changed: a sub-word GPIO write to LCKR merges with `Served(LCKR)`, a stock read that moves the lock key.**
  - The path is main's, and the clock on does the same.
  - The bus lock only hid it with the clock off.
  - Backlog.
- **A7. Not changed: a half-word TIM SR write with a missed UIF or CCxIF** can judge the untouched half as a clear (a false refusal). It needs a missed flag with the clock off.
- **A8. Checked, no defect:** the stock RCC locks only at its nine `*ENR` registers (0xD4-0xF4), exactly the guard's `EnableOffsets`. A `*LPENR` write cannot re-lock a gated guard.

**After the fixes, on 2c95175:**
- the nine cases pass;
- the sweep is unchanged (31 `predicted-fault`, no lock Warning);
- both boots give `ENFORCING PASS` (`boots.rA2fTs`, 15:26-15:29Z, load 15.08 → 13.62);
- the 40 mutants are killed again (`spike/1311/mutate.txt`), none by a compile error.

**The cases whose platform has no RCC guard, a stock RCC, or an unregistered guard pass unchanged:** each guard's own holding check runs before the clock rule. They are `rcc-unheld`, `usart-unheld`, `pinsorder(rec)`, `hse16(-trap)`, `recorded`, `recordedfield`, `cstart`, `rmvf`, `pinsspe0`, `i2c-unheld`, `adc-unheld`, `dmamux-norcc`, `f11stock`, `stock{spi,usart,i2c,adc}` and `pwr-norcc`.

## Reduction pass

Reduction pass (diff): −2 net · 9 duplicates removed · 0 dead paths removed · 0 protected kept · 2 findings below. A fresh read-only reviewer found the candidates; I checked each against the code.

- **The duplicates (4edf083):**
  - The enforcing drop test was written in seven guards; it is now one line in `Records.BusClock` (an enforcing refusal answers `Dropped`).
  - SPI's `ClockOff` is now `Records.BusClockOn`.
  - `KeptCr` now iterates `Oscillators`.
  - Timer's read hole test now uses `Hole`.
- **After the cuts, on 4edf083:** the 14 cases pass, and all 46 mutants are killed (`spike/1311/mutate.txt`), none by a compile error.
- **Two findings, not cut:**
  - **The RCC ledger rows for ADC12EN and ADC3EN** still speak of "the bus lock" and its locked reads (i2c1, i2c2, usart2, usart3) and writes (dma1, dma2). That text is generated (`tests/1300/allowlist.py`) and describes main's measured boots. Stage 2, the read side, rewrites it.
  - **`gated` and `busClock` in the RCC guard could be one map,** but `TryGetBusClock` would then scan on every access. Kept.

## Gates

Ruled at 17:21Z: until 22:16Z, CI's shards are the full gate. On Furnace, outside the lock, on c273825 (17:23-17:32Z, load 4.92, 45 GiB available):
- route: 0.
- enforcing: ENFORCING PASS.
- budget-tests: 0.
- budget: REFUSE on spread, on main's peaks (54.6 MB) and the branch's (49.0 MB) alike; the medians differ by +1.2 MiB. TVI-WO-1310's.
- The shard sweep ran in CI only.
- **CI on #110 (9f95a30):**
  - route, enforcing, budget-tests, release and 10 of the 11 shards passed.
  - budget refused on spread: main 37.0 MB, branch 65.9 MB (one boot in the +48 MB GC band); medians +4.9 MiB. TVI-WO-1310's.
  - Shard 5 failed on `rcc-pll1src` (F12), fixed in the next commit.
- **CI on #110 at 94457e8** (main f21ee53 with #109 merged in, plus R10/R16):
  - **Green:** route, budget (the floor rule), enforcing, release, and all 11 shards.
  - **Red:** budget-tests' `planted-256-MiB`, and with it the `ci` aggregate.
    - That test compares main with main plus the plant, so it never runs 1311's code.
    - Four planted boots peaked at about 955 MB and one at 839 MB. The floor rule took 839 MB as its floor and left the other four out, so the median showed +95.7 MB, under the 128 MiB the test wants.
    - Reported to the architect for TVI-WO-1310.

## For the next release's notes

- **Every guarded class now refuses a clock-off write that changes a register:**
  - the rules are TVI-GPIO-ENABLE, TVI-TIM-ENABLE, TVI-DMA-ENABLE, TVI-DMAMUX-ENABLE, TVI-USART-ENABLE, TVI-I2C-ENABLE and TVI-ADC-ENABLE, as TVI-SPI-ENABLE already did;
  - each is a `predicted-fault` (RM0433 Rev 9 §8.5.10 p373), naming the instance's enable bit;
  - each has a bench row (G4 T3 D5 M1 U4 I3 A2), unrun.
- **A clock-off write that changes nothing passes, silently,** as silicon ignores it.
  - For a write-1-to-clear or write-only register, "changes nothing" is judged by effect: every flag it would clear is already 0 (architect, 2026-12-24T14:48Z (a)).
  - ChibiOS's `dmaInit`, `i2c_lld_start` and `set_options` writes pass.
- **SPI changes in two ways:**
  - a clock-off write of the held value now passes;
  - a clock-off write to an offset with no register is TVI-SPI-FIELD, no longer TVI-SPI-ENABLE.
- **The bus lock no longer applies to guarded peripherals.** The RCC guard keeps every gated guard unlocked, so `sysbus`'s "Tried to write a locked peripheral" Warning now appears only for unguarded ones (for example `bdma`).
- **Behaviour change in recorded mode (GPIO, TIM, DMA, DMAMUX, USART, I2C, ADC):** a clock-off write that would refuse now reaches the twin, as every recorded rule's does (RUL-19, "as if no rule had fired"). It can start a transfer, a conversion or a stream. On main the bus lock dropped it in both modes.
- **A clear of HSION, CSION or HSEON that silicon blocks now refuses `TVI-RCC-OSC`:**
  - `predicted-fault` where RM0433's two texts agree;
  - `unmodeled`, naming the clash, in the gap where they disagree (PLL1 on that oscillator, but not the system clock).
  - Bench rows R15 (new) and R10 (re-pointed from TVI-RCC-PLL-REF, ruled 2026-12-24T18:10Z), unrun.
- **The ADC guard no longer stores a write to read-only JDR1-4;** JDR reads 0, as the ledger says.
- **A clock-off read is recorded, not refused** (stage 2; RUL-18's read clause, amended by Scotty 2026-12-24; form ruled 2026-12-24T21:30Z (i)):
  - it serves 0 and emits one `acknowledged` record per (instance, register), field `<REG> (read, bus clock off)`, citing p373 and the enable bit, counted in the end record's `acknowledged=<n>`;
  - SPI no longer refuses it (TVI-SPI-ENABLE keeps writes, and still refuses any access unmodeled when no RCC guard or enable rule covers SPI1);
  - CI's boots now record hsi 1 and hse 11 such reads (ChibiOS's `i2c_lld_start` and `set_options`), in `tests/1301/acknowledged.tsv`;
  - a read bench row per class (G5 T4 D6 M2 U5 I4 A3 B8), unrun, asks what silicon returns.
- **Behaviour change in recorded mode (SPI):** a clock-off SPI read now serves 0 where it went on to the stock model.
- **`usart-hzpllon` expects exit 3 alone** (1312 Q4).

## Stage 2: the read side

RUL-18's read clause as Scotty amended it on 2026-12-24 (#111), in the form ruled 2026-12-24T21:30Z: (i), the existing acknowledged
record. Branch `wo/tvi-1311-reads`; the predictions are spike/1311/PREDICTIONS-reads.md, committed before any measurement, and the
measurements are RESULTS §7.

### The predictions, scored

- **R1 (the boots' counts): held exactly.** hsi +1 (i2c1 `I2C_CR1`); hse +11 (i2c1 and i2c2 `I2C_CR1`; usart2, usart3 and usart6 `CR1`-`CR3`). No other instance moved. I had first posted "3-5 reads per boot", then corrected it to these counts before measuring.
- **R2 (no refusal moves in the boots): held.** Neither boot has a refusal; the only problems against the old counts were those six.
- **R3 (SPI): held.** `rcc-unenabled` has three TVI-SPI-ENABLE refusals where it had four, and the read is a record; `conditions` lost one tuple. It passes as written; `conditions` needed its list and its bench check changed. That is 1 case, within 1-4.
- **R4 (other verdicts kept): held where run** (`i2c-clock`, `usart-clock`, `dmamux-clock`, `enable-i2cclear`, the SPI cases). The rest is CI's shards.
- **R5 (planted cases, one mutant per class): held.** `enable-reads` and all its mutants (S2-F4).
- **R6 (time and memory):** not measured locally; CI's budget job is the measure.

### Findings

- **S2-F1. The record's (rule, bit) is its bench row's key.** The bit is `<EN> = 0, read`, so `conditions` ties SPI1's read record to B8 as it ties each predicted-fault to its row. One row per class, as stage 1 did, rather than the amendment's singular "a bench row". Ruled by the architect at 2026-12-24T22:09Z: "Eight rows (G5 T4 D6 M2 U5 I4 A3 B8), keyed by the record's (rule, bit), as you built them". TVI-WO-1313's kit picks them up in whichever PR merges second.
- **S2-F2. A narrow clock-off read differs by class.** The seven classes judge width before the clock (ruled 15:37Z), so a 16- or 8-bit clock-off read refuses by their width rule, unmodeled, with no read record. SPI judges TVI-SPI-ENABLE before TVI-SPI-WIDTH, as it has since TVI-WO-1300a, so its narrow clock-off read is recorded. Planted both ways for SPI (`enable-reads`); left as ruled for the others. A ruling could align them.
- **S2-F3. Register names are per class, not per stream or channel.** DMA names a stream's register `DMA_SxCR` and the timer `TIMx_ARR`, so a clock-off read of S0CR and S1CR records once. "Once per (instance, register)" is met by name; per stream would need the guard to pass the stream.
- **S2-F4. Mutants:** CK47-CK59, one per class's read path, plus SPI's 16- and 8-bit reads, the record, the once-only rule and the hole name, are all killed by `enable-reads`. S5-03 (its anchor now occurs twice) and CK40 (its text is gone) were re-anchored and are killed by `rcc-ackonce` and `enable-usart`.
- **S2-F5. A fresh reviewer's adversarial pass** found: SPI's 16- and 8-bit reads were unplanted and unmutated; SPI's hole was named by its raw offset (two records for one word); `reads()` did not pin each class's rule; and one stale SPI comment. All four are fixed in c502a09. It also found S2-F2, which is recorded, not changed.
- **S2-F6. SPI's no-rule branch still refuses a read** (`rcc-unheld`, `dmamux-stockspi`): that is no RCC guard watching, not a clock-off read, so it is out of the amendment. The seven classes let such a read go on (Records.BusClock's `On`), so the two differ there; this predates stage 2.

### Reduction pass (diff)

Reduction pass (diff): −3 net · 0 duplicates removed · 1 dead path removed (SPI RefusedEnable's read text for its predicted-fault branch, now write-only) · 0 protected kept · 2 findings below.
- Inlined the once-used `ReadNoBaseline` constant.
- Finding: SPI's `ClockOff()` and `ClockOffRead` each ask `BusClockOn`; folding them needs `ClockOff()` to hand back the enable's name and page. Left for the gate pass.
- Finding: the read clause is stated in each guard's header and its BusClock comment as well as in Records; trimming the per-method comments is a prose cut for the owner.

### Gates

- Outside the lock, on Furnace: CI's enforcing boots on bc39c40 (RESULTS §7) gave the counts above, now held by acknowledged.tsv. The affected cases (21 checks, then enable-reads, enable-spi and conditions again on c502a09) pass, and all 15 mutants are killed (21:43-21:48Z, load 8.9-10.7, 45 GiB available).
- CI's shards are the full gate for this PR, run after #110 merges.

