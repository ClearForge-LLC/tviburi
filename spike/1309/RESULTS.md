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
| `PLLRUN` (F3, in `Running`) | 9 | 3 | The same cases, plus `usart hzcfgon` and `hzpllon`. Today they refuse later, at the kernel-clock query, and with the rule at PLLxON they would refuse earlier and by another name. **Each is a case whose verdict or rule changes: a stop, listed for a ruling** |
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

