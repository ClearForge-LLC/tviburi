# TVI-WO-1309 stage (1): results

The TVI-WO-1309 builder, 2026-12-02, on `main` `8be4b0f5`, with `PREDICTIONS.md` committed first (`c77d1ef`). Every Renode run is one container in the pinned tools image, through `~/bin/capped-run`, with no network and Renode's stdin held (`scripts/renode-held`). A prototype is a scratch copy of the tree, never `model/`.

**Harnesses (committed here):**
- `repro.sh`: the audit's planted inputs.
- `probe/patch.py`: the probes, patched into a scratch copy.
- `suite.sh`: the whole suite on that copy, without and with `pwr` on the board.
- `probes.py`: the summary of the probes' lines.
- `rows.py`: the ledger's rows against 1206's readings.

**What a probe is:**
- One `TVIBURI-PROBE` log line, logged once per instance and key, where a new rule would fire or where the third record kind would be emitted.
- It isn't a record, because `tviburi-check` reads only `{"tviburi":…}` lines. So no verdict should move under the probes alone, and the control run checks that.

## 1. The audit's planted inputs (`repro.sh`)

| Case | Input | Result | Prediction |
|---|---|---|---|
| `f2spi` | `rcc.rs` `clocked`: SPI1 started on `pll1_q_ck`, pins never routed | `CHECK PASS`, 0 records. Kernel query: running. The GPIO guard's `WhichSignal` puts no SPI1 signal on any pin: only PA13–15, PB3 and PB4 are off analog, on their debug AF0 | P1 ✔ |
| `f2spixfer` (ruled 08:02Z) | `f2spi`, then one byte into TXDR (`WriteByte`; a 32-bit write is refused by `TVI-SPI-WIDTH`) and CR1 = 0x1201 (SSI, CSTART, SPE) | `CHECK PASS`, 0 records. The probe fires at CSTART: `PINS spi1@CSTART:SPI1_SCK,SPI1_MISO,SPI1_MOSI`. This is the input S4b's rule fails by name; `f2spi` stays the case where SPE says nothing | — |
| `f2usart` | `usart.rs` `config` | `CHECK PASS`, 0 records. usart1 running on `rcc_pclk2`, and no USART signal on any pin | P2 ✔ |
| `f2i2c` | `i2c.rs` `anfoff` (`config` needs a device this board lacks) | `CHECK PASS`, 0 records, no I²C signal on any pin | P2 ✔ |
| `f3` | **The audit's input as written:** `DIVN2` = 3, `PLL2ON`, `SPI123SEL` = 001, SPI1's start | **Refused, but not for F3:** `TVI-SPI-KERNEL` (predicted-fault). SPI1's mux can't leave `pll1_q_ck` while PLL1 is off (p371-372), so the start has no clock | P3 ✘ (see below) |
| `f3mux` | The same with PLL1 running first, so the mux can switch | **`CHECK PASS`, 0 records:** spi1 runs on `pll2_p_ck`, whose VCO is 8 MHz, against p404's 192–960 MHz. **F3 holds** | P3 ✔ for F3 |
| `f4` | **The audit's input:** sys_ck 400 MHz, AHB 200, every APB 200, LATENCY 2. On the board as committed, with no PWR guard | `CHECK PASS`, 0 records. **F4 holds** | P4 ✔ |
| `f4pwr` | The same, with `pwr` restated | `TVI-RCC-VOS`, unmodeled, at the switch to 400 MHz: no supply configuration was written (`ACTVOSRDY` = 0) | P5 partly: refused, but by the supply clause |
| `f4vos3` | The same, with `PWR_CR3` = LDOEN written first and VOS left at Scale 3 | `TVI-RCC-VOS`, predicted-fault: "CPU at 400000000 Hz, above 200 MHz at VOS3 (revision V)" (p210) | P5 ✔ |

**F3, as the audit wrote it, is already refused by another rule.** The case still stands: any firmware that has PLL1 running when it moves SPI123SEL starts SPI1 on an out-of-range PLL2 and passes. That's `f3mux`, which is the case to plant.

## 2. The ledger's rows (`rows.py`, on v0.2.0's tree's ledger)

**518 field rows** are `stock-wrong` (143), `acknowledged` (292) or `inherited-unaudited` (83).

| Rows | stock-wrong | acknowledged | inherited-unaudited |
|---|---|---|---|
| Allow more than 1206 read, so they would move | 17 | 65 | 0 |
| Allow only what was read | 47 | 155 | 0 |
| No "read for" evidence (pre-1206 A-rows, the flash guard's 54) | 76 | 72 | 83 |
| "Read for every value" (`SPI_TXDR`, `I2C_TXDR`, `OSPEEDR`) | 3 | 0 | 0 |

- **82 rows move:** 79 allow `Any`, and 3 allow a finite set wider than what was read (DMA `PSIZE`, `MSIZE`, and one more).
- **P13 was wrong:** I predicted about 200. The audit's "16" counted something else.
- **Of the 143 `stock-wrong` rows,** 129 allow `Any`, and 69 rest on an "unaffected: …" precondition in their text. `MINC` is one: its precondition is that the device ignores MOSI.
- **Not every move is the same kind** (see §4). Some moving rows are fields the guard computes for any value. `RCC_PLL1DIVR.DIVN1` is "acknowledged, read for 0xf,0x31,0x4f,0x9f", yet the RCC guard's frequency rule takes any DIVN by formula. Narrowing it refuses every other PLL multiplier, which is a refusal of a modelled path.

## 3. Bench rows (F9)

- **37 rows in `model/bench-checks.tsv`,** all "not run". `tviburi-release` refuses any other result (`bench_rows`).
- **`predicted-fault` rules with no row: six,** found from the `Refuse` calls, including those that set the kind through a variable:
  - `TVI-USART-KERNEL`, `TVI-I2C-KERNEL`, `TVI-ADC-KERNEL`;
  - `TVI-DMA-EN`, `TVI-DMA-ROUTE`, `TVI-DMA-SHARED`.
  - `TVI-RCC-PLL` has a row, but its two `PLLCKSELR` branches (PLLSRC under a running PLL; `DIVMn` under `PLLnON`) have neither a row nor a case.
  - That's the audit's eight. P15 ✔
- **A literal search finds only 14 predicted-fault rules.** The kind is often a variable (`running ? PredictedFault : Unmodeled`). So a release check can't find the set from the text alone (see §4).
- **No Nucleo is attached to Furnace** (`lsusb`; no `/dev/ttyACM*`). P16 ✔

## 4. The whole suite under the probes (`suite.sh probe`, the control)

**Verdicts:** 596 `ok`, 1 FAIL, and the FAIL is the probes' own. In `adc-query`, a probe's log line landed inside the case's printed `Q adc3: …` line (`renode.out` line 114: `Q ad[…] TVIBURI-PROBE NARROW …`). That case greps its own console lines, so it failed. Its check still reads `CHECK PASS`, and no record changed. **No verdict moved under the probes.**

**507 Renode logs read** (`probes.py`; the summary is in `~/.cache/tvi-1309/suite-probe/probes.txt`):

| Probe | Logs hit | Distinct keys | What a rule there would do to the suite |
|---|---|---|---|
| `PINS` (F2) | 129 | 11 | Refuse every case that starts SPI1 (42 logs), USART1 (41), I2C1 (38) or another USART (8). No planted firmware routes a pin |
| `PLLON` (F3, at PLLxON) | 8 | 3 | Refuse 8 cases: `i2c nackclock`, `rcc gen-hc16`, `rcc oscclear`, `usart hzrge`, `hzvcoh`, `hzdivr`, `idlenorule` and `idlenone`. Each turns on a PLL outside p404's ranges, and most do it on purpose, to reach the frequency rule's refusal at use |
| `PLLRUN` (F3, in `Running`) | 9 | 3 | The same cases, plus `usart hzcfgon` and `hzpllon`. Today they refuse later, at the kernel-clock query, and with the rule at PLLxON they would refuse earlier and by another name. **Each is a case whose verdict or rule changes: a stop, listed for a ruling.** Q2 (§10.3) narrows them to 7: three of these have a reason that isn't a range |
| `NARROW` | 167 | 70 | Narrowing as written changes 167 logs. The hits fall into three groups (below) |
| `EVERY` | 19 | 13 | `I2C_TXDR` (15), `SPI_TXDR` (1), `OSPEEDR` (every port) |
| `ACK`, `STOCKWRONG`, `INHERITED` | 439 / 413 / 13 | 330 / 238 / 81 | The record kind's reach: almost every case takes an acknowledged or stock-wrong path |

**The NARROW hits fall into three groups:**
1. **Reset values written by a read-modify-write of another field:** for example `RCC_AHB4ENR.GPIOAEN=0` "read for 0x1" (32 logs), `SRAM1EN=0`, `SYSCFGEN=0`, `TIMx_EGR.UG=0` and `USART_ICR.TCBGTCF=0`. The field didn't change, and 1206 read only the value that was set. A narrowing that judges every written field refuses these. Judging only a field whose value changes clears them.
2. **Fields the RCC guard already computes by formula:** `RCC_PLLnDIVR.DIVNn/DIVPn/DIVQn/DIVRn`, `D1PPRE/D2PPRE1/D2PPRE2/D3PPRE`, `HPRE`, `D1CPRE` and `CFGR.SW`. These rows are "acknowledged, read for …", yet the frequency and kernel-clock rules take any value through p404's formula. Narrowing them refuses modelled paths: `DIVN1=0x18F` (22 logs) is the RCC suite's 400 MHz case.
3. **Genuine narrowing candidates:** interrupt enables (`SPI_IER.*IE`, `USART_CR1.TCIE/TXFNFIE`, `TIMx_DIER.*IE`, `I2C_CR1.STOPIE`), DMA `PSIZE`, `MSIZE` and `PINC`, `USART_CR1.PS`, `USART_CR2.STOP`, `SPI_CR2.TSIZE` and `TIMx_PSC`.

## 5. Real ArduPilot under the probes (`tests/1301/ci-enforcing.sh` on the probed tarball)

**Sentinel-02 HSI and Sentinel-03 HSE, from the tarball, every guard enforcing:** `ENFORCING PASS` and `exit 0`, and the plant case still refuses three guards by name. The probes moved no verdict.

| Probe | HSI (Sentinel-02) | HSE (Sentinel-03) |
|---|---|---|
| `PINS` | **`spi1` SCK, `spi2` SCK**: MISO and MOSI on their pins | the same |
| `PLLON`, `PLLRUN` | none | none |
| `NARROW` | 3: `SRAM1EN=0`, `GPIOAEN=0`, `SYSCFGEN=0` (group 1) | 11: the same three, and `DIVN1=0x63`, `DIVN2=0x4A`, `DIVP2`, `DIVQ2`, `DIVR2`, `DIVN3`, `DIVQ3` and `DIVR3` (group 2: Sentinel-03's PLLs, which 1206 never read) |
| `EVERY` | `OSPEEDR` (11 ports), `I2C_TXDR` | the same |
| Record kind, counted on any write that passes the row | **505** (acknowledged 310, stock-wrong 128, inherited 67) | **700** (408, 225, 67) |
| Record kind, counted on a non-zero value | 326 (210, 94, 22) | 461 (280, 159, 22) |

**P11 was wrong:** I predicted about 250 per boot, and it's 505 and 700 counted per field and instance on any write. The RCC guard alone accounts for 263.

### 5.1 The stop: a pin rule at SPE refuses real ArduPilot

ArduPilot's `SPIBus::start_peripheral` (`libraries/AP_HAL_ChibiOS/SPIDevice.cpp:377-392` at `fb773567`, in its pinned image):
1. calls `spiStart` first;
2. only then restores SCK's saved AF mode (`HAL_SPI_SCK_SAVE_RESTORE`, on for every STM32 but F1).

`stop_peripheral` (`:353-372`) sets SCK as a GPIO output, push-pull, at its idle level, each time the bus stops. So at SPE, SCK is a GPIO output. The SPE write is `spi_lld_start`'s `CR1 |= SPE`:
- **PC `0x08100ebc`** in Sentinel-02's `arducopter.elf`, with `spi_lld_start` at `0x08100dbc`, called from `ChibiOS::SPIBus::start_peripheral()` at `0x080f87e4`;
- **PC `0x081054c8`** in Sentinel-03's ELF, with `spi_lld_start` at `0x081053c8` (disassembled: the same `IFCR = 0xFFFFFFFF`, then `CR1 |= SPE`);
- the guard sees `CR1` = 0x101 (SPE, MASRX), at 161 ms virtual, on SPI1 and on SPI2.

The page is DS12117 Rev 10 Table 9: PA5 AF5 `SPI1_SCK/I2S1_CK` p89, and PB13 AF5 `SPI2_SCK/I2S2_CK` p91 (`model/ds12117-rev10-table9.tsv`). Sentinel-02's hwdef routes PA5 and PB13 so (`tests/1301/fixtures/aet-1c32c8ea-ardupilot/boards/sentinel-02.hwdef.dat:28,31`).

**A rule judged at SPE refuses both fixture boots.** SPE with SCK off its pin drives nothing: RM0433 Rev 9 p2172: "The master at full duplex (or in any transmit-only mode) starts to communicate when the SPI is enabled, the CSTART bit is set and the TxFIFO is not empty, or with the next write to TxFIFO. In any master receive only mode, the master starts to communicate and the clock starts running after the SPI is enabled and the CSTART bit is set." p2176 says the same, and p2216 (CSTART) says "communication starts or continues only if any data is available in the transmission FIFO". So the rule belongs at the transfer: CSTART with SPE.

### 5.2 The same boots, the pin judged at each moment

A second boot (the probed tarball rebuilt with each pin probe keyed by its moment; `~/.cache/tvi-1309/ap2/enforcing.OO0UeS`, `ENFORCING PASS`, release `sha256:bf7dc698…`) logs, per guard and moment, either `PINS <guard>@<moment>:<missing>` or `PINSOK <guard>@<moment>`. A key is logged once per boot:

| boot | `PINS` (a signal on no pin) | `PINSOK` (every signal on a pin) |
|---|---|---|
| hsi | spi1@SPE:SPI1_SCK, spi2@SPE:SPI2_SCK | spi1@SPE, spi1@CSTART, spi2@SPE, spi2@CSTART, i2c1@PE, usart1@UE |
| hse | spi1@SPE:SPI1_SCK, spi2@SPE:SPI2_SCK | spi1@SPE, spi1@CSTART, spi2@SPE, spi2@CSTART, i2c1@PE, i2c2@PE, usart1/2/3/6@UE |
| plant | the same as hsi | the same as hsi |

So SCK is off its pin at some SPE rises and on it at others. That is the save/restore of `SPIDevice.cpp:353-392`: the first start comes before any stop, and the later ones follow a `stop_peripheral` (hsi console lines 1634 `PINSOK spi1@SPE`, 1648 `PINSOK spi1@CSTART`, 1692 `PINS spi1@SPE:SPI1_SCK`, in that order). At CSTART, SCK is on its pin in all three boots, and no `PINS …@CSTART` key appears. That matches p2172: the clock runs only after CSTART. A pin rule judged at the transfer (CSTART with SPE) passes real ArduPilot. Judged at SPE, it refuses it (5.1). USART at UE and I²C at PE are clean in every boot.


## 6. F13, P18 and the bench

**F13: neither `RCC_PLLCKSELR` branch of `RefusedPll` is reached by any case.**
- The branches are `PLLSRC` changed while a PLL is on, and `DIVMn` changed while PLLn is on (`GuardedSTM32H7_RCC.cs:762-777`).
- Across the control suite's 507 logs, no `TVI-RCC-PLL` record names `RCC_PLLCKSELR`. The four `RCC_PLLCKSELR` refusals there are reserved-field ones. The suite's "changed while PLLn is on" hits are the `DIVR` and `PLLCFGR` branches.
- So an `if(false)` mutant of either branch changes no case: both survive by construction. I didn't spend a suite run proving it. P17 ✔
- Neither `tests/1306/i2c.sh` nor `tests/1307/adc.sh` has a `machine Reset` case (F13's other half).

**P18: every runtime by-name lookup throws, and Renode aborts** (`repro.sh p18`, `p18usart`, `p18i2c` and `p18adc` on `stock-rcc.repl`):
- The platform: the rcc stock, with spi1, usart1, i2c1 and adc3 guarded. It's `tests/1308/f11-stock-rcc.repl` plus spi1 and i2c1.
- The first access to any of them gives `Unhandled exception. System.InvalidCastException: Unable to cast object of type '…STM32H7_RCC' to type '…GuardedSTM32H7_RCC'` from `Machine.TryGetByName[T]`, then `renode-exit=134` with no end record.

| Guard | Frame |
|---|---|
| SPI | `GuardedSTM32H7_SPI.Rcc(out name)`, from `RefusedEnable` (`:498`) |
| USART | `GuardedSTM32F7_USART.Unloaded` (`:289`) |
| I²C | `GuardedSTM32F7_I2C.Unloaded` (`:456`) |
| ADC | `GuardedSTM32H7_ADC.Config()` (`:854`) |

- The other sites (USART `:450, 538, 563`, I²C `:425, 535`, ADC `:564, 747`) are the same call on later paths. P18 ✔
- `Records.Named<T>` (`Refusal.cs:89-95`, F11's) is the fix at each site.

**Bench (F9).** B1–B4 are SPI1's (MODF, CFG2 under SPE, IOLOCK, CFG1 under SPE). Each needs:
- only a bare NUCLEO-H753ZI;
- the planted firmware already in `firmware/`;
- an SWD read-back of SPI1's registers.

There's no wiring and no external device. **None can run on Furnace now:** no Nucleo is attached (`lsusb`; no `/dev/ttyACM*`). All four can run the day one is.

## 7. The rows, sorted (F5–F7)

**The 82 moving rows** (§2), by what narrowing them would do:

| Group | Rows | What they are | Narrowing |
|---|---|---|---|
| A | 23 | Fields the RCC guard computes by p404's formula, plus a guarded peripheral's enable: `DIVNn/DIVPn/DIVQn/DIVRn` (12), `HPRE`, `D1CPRE`, `D1PPRE`, `D2PPRE1/2`, `D3PPRE`, `CFGR.SW`, `CR.HSIDIV`, `HSION`, `CSION` and `TIM8EN` | **Wrong.** These are modelled paths. Narrowing refuses Sentinel-03's own PLLs (§5) and the RCC suite's 400 MHz case. They need a row distinction ("computed", not "acknowledged") |
| B | 7 | Read sets without the reset value 0: `SRAM1EN`, `GPIOAEN`, `SYSCFGEN` and `RMVF` (each read for 1), `USART_ICR.TCBGTCF`, `SPI_IFCR.EOTC` and `TIMx_EGR.UG` | **A judging rule, not a row property.** Judging only a field whose value changes clears every hit seen (§4, §5) |
| C | 4 | Reserved bits of a clear register (`I2C_ICR.Res2_1`, `USART_ICR.Res16_14/19_18/31_21`), written as a whole-register clear | Narrowing is possible, but the read sets come from whole-register writes |
| D | 28 | Enables, resets and oscillators of blocks no guard covers: TIM3/4/6/7/12–17, HRTIM, ETH, USB ULPI, CRYPT, HASH, DCMI, DAC, CRC, HSEM, BKPRAM, COMP12, VREF, `FMCRST`, `SYSCFGRST` and `LSION` | **The audit's point** (an unaudited block turned on). It refuses any firmware that uses one. The fixtures don't |
| E | 20 | Values of guarded fields: DMA `MSIZE`, `PSIZE` and `PINC`; `I2C_CR1.STOPIE`, `CR2.NBYTES`; `USART_CR1.PS/TCIE/TXFNFIE`, `CR2.STOP`; `SPI_CR2.TSIZE`, `IER.EOTIE/RXPIE/TXPIE`; `TIMx_DIER.*IE` (6) and `TIMx_PSC` | The genuine candidates. In the suite they change the logs of the DMA, timer, USART and SPI cases that use them |

**The 69 stock-wrong rows that rest on "unaffected: …"**, by what their predicate would watch:

| Kind | Rows | Examples |
|---|---|---|
| The guard's own registers | 28 | "no firmware reads TIMx_SR" (CC1–4IE, UIE, UG, URS); "the flag is read once after the enable and found set" (HSEON, HSI48ON, PLL1–3ON); "CSTART is already 0 at every IFCR write" (EOTC); ARPE, PSC, SW, D3PPRE, RMVF, LSION, SRAM1–3EN, CSUSP, PEIE, PS, STOP, RXFNEIE, RXIE |
| Another block's accesses | 33 | 28 reset windows ("no run accesses a block while its reset bit is 1", `spike/1206/data/main-8e15435/reset-windows.tsv`); "no firmware accesses usb1/usb2/crypto" (3); BKPRAMEN; DMAT (the DMA guard's streams) |
| An off-chip excuse (the path may still be in the guard's registers), or not a predicate | 8 | `MINC` (the device on the bus); `I2C ERRIE` (no line faults); `OSPEEDR` (logic levels only); `AUTOEND` (the firmware's polling); TXDATA, BRR, TDR and TXDR ("the bytes are those silicon sends") |

- The first kind is a guard predicate inside one guard.
- The second needs either a watch on blocks no guard covers, or a guard on them. The 28 reset windows are one predicate shape in the RCC guard, over every access to the block's range.
- The third kind's "unaffected" claim can't be checked in the simulator. **But the wrong path itself often can.** `MINC`, which the WO starts with, is the example:
  - The stock model goes wrong only on a memory-to-peripheral stream with `MINC = 0` and `NDT > 1`, where it sends the item once, then zeros (p663). That's a condition on the DMA guard's own registers (`DIR`, `MINC`, `NDTR`) at `EN`.
  - Only the excuse, "U4 ignores MOSI while it reads", is off-chip.
  - So the predicate to write is the path's condition, not the excuse. The guard records, or refuses, exactly when that path is taken, and every other `MINC` value passes as modelled.

**Lean:** each "unaffected" row becomes the predicate of its wrong path, in the guard that sees it. The excuse stays in the row's text as the reason the path's record is non-failing.


## 8. F4: PWR on the board (`suite.sh probe-pwr`, `probe-pwr-vos1`)

**Why nearly every case refuses with `pwr` on the board** (the `probe-pwr` run; the first ten cases each refuse at the same write):
- The refusal is `TVI-RCC-VOS`, predicted-fault, at the first `RCC_APB2ENR` (or other APB) enable: "APB2 (rcc_pclk2) at 64000000 Hz, above 50 MHz at VOS3 (revision V)". Its PC is `0x08000020` (in `modf`), a few instructions into `reset`, at virtual time 0.
- The page is DS12117 Rev 10 Table 111, p210: fPCLK at VOS3 is at most 50 MHz, and footnote 6 reads "Maximum APB clock frequency when at least one peripheral is enabled". The guard reads it so (`GuardedSTM32H7_PWR.cs:146-181`; ruled 2026-11-26T09:31Z Q9).
- Reset clocks are HSI 64 MHz with every prescaler at 1, and VOS is at Scale 3 (p280). So any planted firmware that enables an APB peripheral before raising VOS breaches p210.
- The chip's own reset state is already above that cell (RTCAPBEN is set from reset, p471, and APB4 runs at 64 MHz). The guard judges only at a write, so the reset itself passes.

**The kind depends on the input** (this reconciles §1's `f4pwr` with these cases):
- `f4pwr` changes sys_ck while `ACTVOSRDY` = 0. That's the `unmodeled` branch, "sys_ck before the supply configuration" (`GuardedSTM32H7_RCC.cs:947`, p308, p262).
- These cases never change sys_ck. They enable an APB bus above the current scale's limit, which is the `predicted-fault` branch (`:959`, p310, p210). The supply configuration plays no part in it.

**Real ArduPilot isn't the problem.** Both Sentinel boots run with the PWR guard present and enforcing (two `GuardedSTM32H7_PWR` witnesses in `ap2/*/2-accept.console.txt`), and `TVI-RCC-VOS` never fires. So ArduPilot raises the scale before it clocks any APB bus above VOS3's limit. I didn't extract the PCs' order, because a disassembly needs the image and only one container runs at a time. The rule's silence on an enforcing boot is the evidence.

**What the fix costs on the board as committed:** S3a can be green alone. The stock `pwr` (Renode 1.17.0 `stm32h7.repl` L728) serves `CSR1` = 0x6000 (`ACTVOSRDY`) and `D3CR` = 0x2000 (`VOSRDY`) on every read. So a firmware prelude that waits on both flags ends at once there.

**`probe-pwr`, the board with `pwr` and the firmware as committed** (`~/.cache/tvi-1309/suite-probe-pwr`; diffed by case against `probe`, and by Renode log on the first refusal):
- **262 of 527 cases newly fail; none newly passes** but `adc-query`, which was the probe artefact of §4. 252 of 507 logs have a different first refusal:

| Logs | First refusal now | What it is | Where it's fixed |
|---|---|---|---|
| 147 + 51 + 1 | `TVI-RCC-VOS` predicted-fault at `RCC_APB2ENR`, `RCC_APB1LENR` or `RCC_C1_APB2ENR`: an APB at 64 MHz at VOS3 | The planted firmware enables an APB peripheral at reset clocks (above) | S3a's prelude |
| 16 | `TVI-PWR-VOS` unmodeled at `PWR_D3CR` (VOS = 11 or 10): `flash/wrhlow`, `clockfirst`, `wrhpg`, `edge`, `divp1odd`, `d1cpre`, `prescaler`, `order`, `alias`, `ap`, `lowerfast`, `wrhrcc`, `divp1zero`, `worse`, `vos2`, `gen` | `flash.rs` writes VOS with no supply configuration first (`ACTVOSRDY` = 0, p262). It's the first refusal, and it masks the p210 breach that `docs/roadmap.md:170` names (see `flash-cr3` below) | S3a: CR3 before VOS in `flash.rs` |
| 12 | `TVI-RCC-VOS` unmodeled, "sys_ck before the supply configuration": `flash/vos3`, `vosunknown`, `vosunknownlow`, `over225`; `usart/hzsyshse`, `hzsyscsi`, `hzvcoh`; `rcc/ardupilot`, `pll1src`, `gen-hc16`; `pwr/nopwr`, `notjudged` | Firmware or monitor plants that change sys_ck with no CR3 written (p308) | S3a for the firmware ones. `pwr/nopwr` and `notjudged` are cases whose subject is having no PWR, and they lose meaning on a PWR board |
| 2 | `TVI-RCC-DBP` unmodeled at `RCC_BDCR`: `rcc/rtcen`, `rtcen-reset` | `rcc.rs` writes BDCR without `PWR_CR1.DBP` | S3a: DBP first in `rcc.rs` |
| 1 | `TVI-FLASH-WAIT` predicted-fault, `LATENCY` = 0: `flash/fields` | The flash guard judging at the real scale (VOS3), not at VOS1 | S3a's prelude raises the scale |
| 22 (74 boots) | none: Renode stops at `E02: Variable 'tviburiPwr' was already declared` | **My variant's artefact:** `tests/1308/pwr.sh` appends the restatement to a board that now has it. The whole pwr suite is unmeasured here | Fixed for `probe-pwr-vos1` (`suite.sh` `95ce756`); S3b does the same to `pwr.sh` |

- First refusals hide what comes after them. `probe-pwr-vos1` (the firmware given the supply and VOS1 first, `prelude.py`; `pwr.rs` and `flash.rs` left as they are) measures what's left.
- It moves every firmware's code, so armed-replay stamps and microsecond margins shift. A case that fails there only for that reason is S3a's code-shape cost, not F4's.

**`probe-pwr-vos1`, the same board with the firmware's supply and VOS1 written first** (`~/.cache/tvi-1309/suite-probe-pwr-vos1`; `pwr.sh` taking the board as it is):
- **76 of 527 cases newly fail, against 262.** None fails for code shape alone: each one has a new refusal or would-refuse record, or an expectation that names the board. Every one is accounted for by its first refusal:

| Cases | Cause | Fix, and its stage |
|---|---|---|
| 48 | **Monitor plants** (`pc: none`) that enable an APB peripheral at reset clocks: `conditions`, `fields`, `load`, `recorded`; rcc `reset`, `resetfwd`, `spi1rst`, `tim2`, `kernelq`, `spi1off`, `lost-alias`, `cstart`; all six timer cases; 18 usart cases (with `rxoff`) and 11 i2c cases; `flash-fields`. In Recorded mode it's a would-refuse `TVI-RCC-VOS`. In enforcing mode the RCC guard refuses the enable, so a later SPI access records `TVI-SPI-ENABLE` (`recorded-monitor`) | Each harness writes the supply and VOS1 before its plant: one shared monitor prelude per suite (S3b) |
| 16 | `flash.rs` writes `PWR_D3CR` with no CR3 first: `TVI-PWR-VOS` unmodeled (p262) | `flash.rs`: CR3, then VOS (S3a) |
| 5 | sys_ck changed before the supply: `flash` `vos3`, `vosunknown`, `vosunknownlow`, `over225`; `rcc-pll1src` | CR3 first in `flash.rs` and in `rcc-pll1src`'s plant (S3a, S3b) |
| 2 | `rcc-rtcen`, `rtcen-reset`: BDCR written with `DBP` = 0 (`TVI-RCC-DBP`) | `rcc.rs`: DBP first (S3a) |
| 2 | `dmamux-f11full`, `f11dma`: their `--expect` file names `pwr=none` for rcc and flash | The expectation follows the board (S3b) |
| 3 | `pwr-nopwr`, `pwr-notjudged`, `pwr-addr`: their subject is a board without PWR, or a PWR at another address | **Each changes verdict: listed for a ruling (Q6).** My lean: keep them on a `NOPWR`/other platform of their own, so the subject still holds |

- **These are first refusals.** What sits behind a monitor plant's first refusal is unmeasured. For `flash.rs`, it's measured next.

**`flash-cr3`, the flash tests alone, with `flash.rs` given the supply configuration only** (CR3 = 0x02, then `ACTVOSRDY`; each path still writes its own VOS; `~/.cache/tvi-1309/suite-flash-cr3`). 17 of 39 fail:

| Cases | First refusal now | What it is |
|---|---|---|
| 12: `order`, `clockfirst`, `lowerfast`, `prescaler`, `alias`, `edge`, `d1cpre`, `wrhrcc`, `wrhlow`, `wrhpg`, `worse`, `vos2` | `TVI-RCC-VOS` predicted-fault at `RCC_CFGR` or `D1CFGR`: "APB1 (rcc_pclk1) at 200000000 Hz, above 100 MHz at VOS1" (`edge` 140 MHz; `vos2` 120 MHz, above 75 MHz at VOS2) | **The p210 breach `docs/roadmap.md:170` names:** `flash.rs` raises the AXI clock with every APB prescaler left at /1 (DS12117 Rev 10 Table 111 p210). Fix: the APB prescalers at /2 before the raise, in each path (S3a) |
| 4: `vos3`, `over225`, `vosunknown`, `vosunknownlow` | `TVI-RCC-VOS` predicted-fault: "CPU (rcc_c_ck) at 400000000 Hz, above 200 MHz at VOS3" | These cases plant VOS3, or a VOS the stock `pwr` can't report, to test the flash guard's scale handling. On a PWR board the RCC guard refuses the CPU first. `vos3` and `over225` can be re-planted with the CPU within VOS3's 200 MHz. `vosunknown` and `vosunknownlow` are about the stock `pwr`, so they keep a stock-`pwr` platform. **Each changes its rule: Q6** |
| 1: `fields` (gate clause 6) | `TVI-FLASH-WAIT` predicted-fault, LATENCY 0 at 64 MHz at VOS3 (`pc: none`) | A monitor plant: the harness prelude (S3b) |

- **So F4's cost after the fix is our own firmware and plants, not ArduPilot.** Every residual is a planted firmware or monitor plant breaking DS12117 p210 or RM0433 p262, or a case whose subject is VOS3, an unknown VOS or no PWR.
- **Unmeasured:** what sits behind the 48 monitor plants' first refusals, and whether S3a's APB /2 in `flash.rs` reaches any further rule.
- **S3a** (a prelude in each firmware; in `flash.rs`, CR3 first and APB at /2; DBP in `rcc.rs`) is expected to change no verdict on the board as committed, because the stock `pwr` serves both ready flags. That's inferred, not run; S3a's own gate proves it. **S3b** adds `pwr` to the board and the harness preludes, and its verdict changes, as far as first refusals show, are the seven of Q6.

## 9. The predictions, marked

| # | Mark | Measured |
|---|---|---|
| P1, P2 | ✔ | §1 |
| P3 | ✘ as written, ✔ for F3 | The audit's input is refused by `TVI-SPI-KERNEL`; `f3mux` passes with an 8 MHz VCO |
| P4 | ✔ | §1 |
| P5 | partly | The input refuses, but by the supply clause (`unmodeled`). With CR3 written first, by p210 (`f4vos3`) |
| P6 | ✘ | Not 10–40 cases: 262, through the APB enable at reset clocks (§8), which I didn't foresee. After the firmware fix, 76, of which 48 are monitor plants |
| P7 | ✔ at SPE | 129 logs. At CSTART, the SPI share falls to the cases that transfer. The control run's key had no moment, so that count isn't measured |
| P8 | ✘ | 2 hits per boot, spi1 and spi2 SCK, at SPE (§5.1). 0 at CSTART (§5.2) |
| P9 | ✔ for ArduPilot, ✘ for the suite | 0 ArduPilot hits; 7 suite cases out of range, not 1–5 (Q2) |
| P10 | not measured | It's a design choice (§10, Q1) |
| P11 | ✘ | 505 and 700 per boot, not about 250 |
| P12 | not measured | The record's memory cost is measured in S5 |
| P13 | ✘ | 82 rows move, not about 200; 3 are "every value", not 10–30; 231 have no "read for" evidence, not about 150 |
| P14 | ✘ | 28 of the 69 rest on the guard's own registers, and 8 more have a wrong path the guard can see (`MINC`) |
| P15, P16, P17, P18 | ✔ | §3, §6. P17 holds by construction; I didn't run its mutants |

## 10. The stop: the table, the staging, my leans

### 10.1 The table

| Finding | Reproduced | What a rule costs | Stop or question |
|---|---|---|---|
| F2 pins | ✔ `f2spi`, `f2usart`, `f2i2c` (§1) | At SPE: 129 suite logs, and **both ArduPilot boots** (§5.1). At CSTART: ArduPilot clean (§5.2); USART at UE and I²C at PE clean on ArduPilot | **Ruled (02 Dec, early; architect 08:02Z):** judge at the transfer, CSTART with SPE (RM0433 Rev 9 p2172; DS12117 Rev 10 p89, p91). SPE with no pin routed says nothing, and a test holds it. `f2spixfer` is the planted transfer |
| F3 PLL ranges | ✔ `f3mux` (the audit's own input is refused by `TVI-SPI-KERNEL`) | 0 on ArduPilot; 7 suite cases change their rule (Q2's table) | **Stop:** cases change verdict. Q2 |
| F4 PWR | ✔ `f4`, `f4pwr`, `f4vos3` | 262 cases with the firmware as committed, 76 with a firmware prelude. `flash.rs`'s p210 breach is confirmed behind its supply clause (12 cases). ArduPilot is unaffected (§8) | **Stop:** 7 cases change verdict or rule. Q6 |
| F5–F7 record kind | measured | 505 / 700 per ArduPilot boot on any write; 326 / 461 on a non-zero value (§5) | Q3 |
| F5–F7 narrowing | 82 rows move (§2, §7) | As written it refuses Sentinel-03 (group A, §5) and modelled RCC paths | **Stop**, because real ArduPilot would refuse. Q4 |
| F5–F7 predicates | 69 rows sorted (§7) | Not run | Lean in §7 |
| F9 bench | 6 rules and 2 branches have no row; no Nucleo (§3, §6) | — | Q5 |
| F12, F23 | not measured (not in stage (1)'s list) | — | Staged as S8 |
| F13 | ✔ unreached; its mutants survive by construction (§6) | — | S2 |
| P18 by-name | ✔ all four guards abort (§6) | — | S1 |

### 10.2 The staging

Each stage is green alone, and each line count is an estimate. A stage whose verdict changes go past what a ruling names stops.

| Stage | What | Lines | Verdicts that change |
|---|---|---|---|
| **S1** | `Records.Named` at the 12 runtime sites; a stock-rcc case per guard (`spike/1309/stock-rcc.repl` as a fixture) with a mutant each; `scripts/renode-held`'s trap kills the writer and removes the fifo directory | ~150 | none |
| **S2** | PLL range at `PLLxON` (`unmodeled`, p404, p407, p410) and `Running` using the same range; `f3mux` planted; F13: a case per `PLLCKSELR` branch, plus a `machine Reset` case for I²C and ADC, each with a mutant | ~350 | The 7 of Q2's table, re-planted per its ruling |
| **S3a** | The board's firmware: supply, then VOS1, before anything (9 files); in `flash.rs`, CR3 before VOS and the APB prescalers at /2 before each raise (the 12 cases of `flash-cr3`, p210); DBP before BDCR in `rcc.rs` | ~200 | none on the board as committed. **That's inferred:** no run had the prelude on the committed board, though the stock `pwr` serves both flags (§8). S3a's own gate proves it. `probe-pwr-vos1` found no code-shape failure |
| **S3b** | `pwr` restated on the board and named in `scripts/guards`; a supply-and-VOS1 monitor prelude in each harness that plants (48 cases); the `f11` expectations; `pwr.sh` taking the board as it is | ~200 | `pwr-nopwr`, `notjudged`, `addr` and flash `vos3`, `over225`, `vosunknown`, `vosunknownlow` (Q6). **Five Phase 1 gate cases are among the 48 plants** that need the harness prelude: `fields`, `flash-fields`, `timer-fields`, `usart-fields` (clause 6) and `load` (clause 7). They stay green only through the prelude, and nothing in them is weakened |
| **S4a** | The firmware routes each started bus's pins (DS12117 Table 9), and so do the harnesses' monitor plants. Of the control's 129 pin logs, 103 load an ELF and 26 are monitor plants (`conditions`, `recorded-write`, rcc `cstart`, `lost-alias`, 15 usart and 7 i2c cases), which firmware routing doesn't reach | ~300 | none expected; nothing has measured it. The I²C and ADC timing cases run on microsecond margins in virtual time, and moved code can cross one |
| **S4b** | The pin query at CSTART with SPE (SPI; ruled), UE with TE or RE (USART) and PE (I²C); `f2spixfer` planted; a test that SPE alone says nothing; mutants | ~400 | Without S4a: by moment, in `probe-pwr-vos1` (a lower bound, because plants refused earlier there), 3 logs at CSTART (`ardupilot`, `generated`, `rcc/cstart`: the planted firmware's, not real ArduPilot's), 37 at UE and 30 at PE. With S4a: none expected |
| **S5** | The record kind: the guards' common path (`Refusal.cs`), `cls` kept at run time, `tviburi-check` counting it, `--expect` and CI's enforcing boot naming it | ~500 | none; the kind never fails |
| **S6a** | Ledger data: a `computed` state for group A; the release check "no `Any` row wider than read"; group B handled by judging only a changed field | ~400 | Group E's narrowing hits 29 control logs: `conditions`, `fields`; adc `oneshot`, `oneshotcirc`; dma `axi`, `below`, `circm2m`, `fields`, `irq`, `msize16`, `ndt0`, `reload`, `reloadtcm`, `sizes`, `tcm`, `unmapped`, `wrap`; dmamux `pinc`, `pinc1`; `i2c nackirq`; rcc `dma`, `reset`; timer `cce0`, `fields`; usart `disable`, `fields`, `idle`, `psoff`, `same`. Each is a stop until ruled |
| **S6b** | Predicates: `MINC` first, then the 28 own-register rows | ~400 | none expected |
| **S7** | Bench: a result format, a release check refusing a predicted-fault rule with no row, and the 8 rows | ~250 | none |
| **S8** | F12 (reclass the stored-only rows, or add their rule) and F23 (an address-space field) | ~300 | to be measured |
| **Release** | v0.3.0 by `RUL-09` (e) and (f) | — | — |

**The order:**
- S1 first. It's a crash fix, and the later stages' stock-rcc cases need it.
- S3a before S3b, and S4a before S4b, so each rule lands on firmware that already obeys it.
- S5 before S6, so a narrowed row's path still emits the record.
- S7 can go anywhere.

### 10.3 The questions, with my leans

- **Q1, the pin moment: ruled 02 Dec, early (architect, 08:02Z).**
  - SPI is judged at the transfer, when CSTART is set with SPE, never at SPE alone (RM0433 Rev 9 p2172; DS12117 Rev 10 Table 9 p89, p91).
  - SPE with no pin routed says nothing. A test holds that, so the rule can't move back: `f2spi` is that case, `CHECK PASS`.
  - **`f2spixfer`** (`repro.sh`) is the planted transfer, derived from `f2spi`: the same firmware path, then one byte into TXDR and CR1 = 0x1201 (SSI, CSTART, SPE). It's the case S4b's rule must fail by name.
  - **Still my lean, not yet ruled:** USART at UE for the enabled directions, and I²C at PE. P10 (clock before pins, so one record per start) and the kind (`unmodeled` where the manual is silent, per the WO) wait for the full table.
- **Q2, PLL:**
  - **Lean:** `unmodeled` at `PLLxON`.
  - **The cases, with their records today** (control run) and what a rule at `PLLxON` does. Each today is `REFUSED` by the rule its check asserts. Under the new rule each is refused earlier, at `PLLxON`, by the PLL rule, so the check's rule changes:

| Case | Today's records | The PLL at PLLxON | Subject of the case | My lean |
|---|---|---|---|---|
| `i2c nackclock` | `TVI-I2C-NACK` unmodeled | PLL3: ref 2 MHz, VCO 20 MHz (p404) | a START whose kernel clock has no frequency (ruled Q2) | re-plant: no frequency by an unknowable value |
| `rcc gen-hc16` | `TVI-FLASH-WAIT` unmodeled | PLL1: VCO 128 MHz | hse-crystal-16's generated sequence on this board's 8 MHz HSE. Its own board runs 256 MHz, in range (`rcc.sh:217-220`, 1300c Q9) | becomes the PLL rule's case: the planted board mismatch is out of range. Not a finding about real firmware |
| `rcc oscclear` | `TVI-RCC-PLL-REF` unmodeled | PLL2: ref 250 kHz, VCO 32 MHz, already at PLL2ON | a running PLL whose oscillator is cleared (p384, p399) | re-plant PLL2 in range, so the case still reaches its subject |
| `usart hzrge` | `TVI-USART-IDLE` unmodeled | PLL2RGE = 00 with ref 8 MHz (p347) | a kernel clock with no rule for its frequency | re-plant by an unknowable value (`hzdivr`'s path) |
| `usart hzvcoh` | `TVI-USART-IDLE` unmodeled | PLL2VCOSEL = 0 with ref 1 MHz (p346) | the same | the same |
| `usart idlenorule` | `TVI-USART-IDLE` unmodeled | PLL2: VCO 6 MHz | the same | the same |
| `usart idlenone` | `TVI-FLASH-WAIT` ×2, `TVI-USART-IDLE` ×4, unmodeled | PLL1 (ref 2 MHz, VCO 500 MHz) and PLL2 (ref 125 kHz) | the same | the same |

  - **`hzdivr`** (among `PLLON`'s 8 logs), **`hzcfgon` and `hzpllon`** (among `PLLRUN`'s 9) have a reason that isn't a range. It's a value written while the PLL ran, or after a write the stock model didn't keep, which `Running` already reports. A range rule at `PLLxON` leaves them as they are. **So 7 cases change, not 8–10.**
  - Each is a verdict change, so each is listed for your ruling, not changed silently.
- **Q3, the record kind, and what "path taken" means:**
  - **Lean:** once per (instance, field), at the first write whose value differs from the field's reset value. **That definition is unmeasured.** The nearest measured one is "a non-zero value": 326 and 461 per boot, against 505 and 700 counted on any write (§5).
  - The name, per the WO: `acknowledged`.
- **Q4, narrowing (the stop for Sentinel-03):**
  - **Lean:** group A becomes `computed`. Its value is judged by the formula rule, never narrowed.
  - Only a changed field is judged (group B).
  - Groups C and E narrow. Group D refuses `unmodeled` when an unaudited block is turned on, which is the audit's point.
- **Q5, bench:**
  - **Lean:** each guard declares its predicted-fault rules in its own table. A text search can't find them, because the kind is often a variable. The release check compares that table with `model/bench-checks.tsv`.
  - The result format: rule, board, date, firmware sha256, read-back, and verdict.
  - B1–B4 need only a bare Nucleo with SWD, and none is attached: that's for Scotty.
- **Q6, PWR on the board, or a witness field:**
  - **Lean:** on the board, with the firmware fixed (S3a, S3b), as the WO's "fix the firmware, don't leave the guard off" says.
  - §8's residual is small, and none of it is ArduPilot. So I lean against a `pwr: guarded|none` witness field as the fix. A consumer already reads `pwr=guard` in each end record's `live` (F11).
  - **Seven cases change verdict or rule on the new board. Each is listed for your ruling:**
    - the three pwr cases whose subject is having no PWR, or a PWR elsewhere (`nopwr`, `notjudged`, `addr`): my lean is to keep each on its own platform;
    - flash `vosunknown` and `vosunknownlow` (the stock `pwr`): the same lean;
    - flash `vos3` and `over225`: re-plant with the CPU within VOS3's 200 MHz, so the flash rule is still what they test.
