# TVI-WO-1311 stage (1): results

The TVI-WO-1311 builder (`tvi1311`), 2026-12-24, on `main` `1f6dfd4` with `PREDICTIONS.md` committed first (`d19f824`).
- Every Renode run is one container in the pinned tools image, through `~/bin/capped-run`, with no network.
- A probe is patched into a scratch copy of the tree, never `model/`.
- RM0433 Rev 9 is the held copy (sha256 `672a9433…`). The stock Renode source read is `~/.cache/aet-4202/renode-src/inf` (`STM32H7_RCC.cs` sha256 `7f10d491…`, the file `1300` pinned; `SystemBusGenerated.cs`). No hash pins that tree to the build, so each claim drawn from it is probed below.

**Harnesses (committed here):**
- `probe/patch.py`: the probes.
  - `CLOCKOFF`: an access with the bus clock off, with read or write, offset, width, value, and whether the write equals the held content.
  - `OSCCLEAR`: an `RCC_CR` clear of HSION, CSION or HSEON, with where that oscillator sits in the clock tree.
  - Both log once per instance and key, and the access goes on as on main: a locked access is dropped by the guard itself instead of by the bus.
- `control.sh`: the positive control, `probe` and `plain` (main).
- `boots.sh`: CI's enforcing boots on the probed release.
- `suite.sh`: the whole suite under the probes.
- `probes.py`: the summary of the probe lines.

## 1. The positive control (`control.sh`)

One monitor-only run from reset, every bus clock off but GPIOB's: a planted read and write per mechanism, then `RCC_CR` = 0x24 (HSION cleared, sys_ck on HSI).

| Instance | Probed (`control-probe.O7ww6T`) | Main (`control-plain.*`) |
|---|---|---|
| gpioPortA | `R 0x000`, `W 0x000 differs` | `sysbus` Warning "Tried to read/write a locked peripheral", no record |
| gpioPortB (GPIOBEN = 1 first) | nothing | nothing |
| timer1 | `R 0x000`, `W 0x000 same` | locked Warning, no record |
| dma1 | `R 0x000`, `W 0x008 differs` (LIFCR all ones), `W 0x010 same` | locked Warning, no record |
| dmamux1 | `R 0x000`, `W 0x000 differs` | **nothing at all**: its guard drops the access itself (`Clocked()`) |
| usart2 | `R 0x000`, `W 0x000 same` | locked Warning, no record |
| i2c3 | `W 0x000 differs` | locked Warning, no record |
| adcM1S2 | `R 0x000` | locked Warning, no record |
| spi1 | `R 0x000` | `TVI-SPI-ENABLE`, `predicted-fault` |
| rcc | `OSCCLEAR HSION sys`, CR 0x25 → 0x25 | an `acknowledged` record, `RCC_CR.HSION` = 0; CR keeps HSION (the stock RCC ignores the write) |

Every planted access is logged, and the enabled port logs nothing. So the probe can see each mechanism, and a zero count below means zero.

## 2. Each guarded instance (M1)

| Instances | Enable (RM0433 Rev 9) | Today, with it at 0 | Can its guard ask the RCC guard (`TryGetEnable`)? | Prediction |
|---|---|---|---|---|
| spi1 | `RCC_APB2ENR.SPI1EN` p469 | refuses `TVI-SPI-ENABLE`, `predicted-fault`, every access, including a write of the held content | yes | P1 ✔ |
| gpioPortA-K | `RCC_AHB4ENR.GPIOxEN` p459-460 | dropped by the bus lock (`sysbus` Warning; read 0) | **no**: not in `Clocked` | P2 ✔ (F14's "stores the write" ✘) |
| timer1, timer8 | `RCC_APB2ENR.TIM1EN`, `TIM8EN` p470 | dropped by the bus lock | **no** | P3 ✔ |
| dma1, dma2 | `RCC_AHB1ENR.DMA1EN`, `DMA2EN` p455 | dropped by the bus lock | **no** | P4 ✔ |
| dmamux1 | `DMA1EN` or `DMA2EN` p455 | dropped by its own guard, with no log | reads `RCC_AHB1ENR` from the RCC guard itself | P5 ✔ |
| usart1-3, uart4/5, usart6, uart7/8; i2c1, i2c2; adcM1S2, adc3 | `Clocked` (p455, p458, p462-470) | dropped by the bus lock | yes | P6 ✔ |
| i2c3 | `RCC_APB1LENR.I2C3EN` p463 | dropped by the bus lock | **no**: not in `Clocked` | P6 ✔ |
| flashController, pwr, rcc | none (no `*ENR` bit; `FLASHLPEN` is `RCC_AHB3LPENR`'s, CSleep only) | not gated | n/a | P7 (lean) |

- **P8 ✔.** For every class but SPI, the gap is a missing record, not a stored write. A dropped write is silicon's ignored write. A dropped read returns 0, where silicon returns invalid data.
- **P9 (the counterfactual):** not measured, and not needed. Nothing reaches a stock model with its clock off today.

## 3. CI's enforcing ArduPilot boots (M2; `boots.sh`, `boots.Egvbxr`)

On `d19f824` with the probes: `ENFORCING PASS`, `enforcing-exit=0`, and the plant still `REFUSED`, so no verdict moved. 14:33:46-14:35:53Z; load 4.72 3.87 3.76 at the start, 13.67 7.83 5.25 at the end; 45 GiB available. The PCs are symbolized with `llvm-symbolizer-21` on each fixture's ELF. The source is ArduPilot `fb77356` in its pinned image (`aethelgard-ardupilot@sha256:e1809b90…`).

| Boot | Instance | Access (once per key) | PC | Function | On silicon |
|---|---|---|---|---|---|
| hsi, hse, plant | dma1, dma2 | W S0CR-S7CR (0x10 + 0x18·n) = 0, `same` | 0x08100598 (hsi), 0x081049D4 (hse) | ChibiOS `dmaInit` (`stm32_dma.c:458-461`), run at HAL init, before any stream's allocation sets DMAxEN | ignored, and changes nothing |
| hsi, hse, plant | dma1, dma2 | W LIFCR (0x08), HIFCR (0x0C) = 0xFFFFFFFF, `differs` from the read value 0 | 0x081005AC-B4 (hsi), 0x081049E8-F0 (hse) | `dmaInit` `:462-465` | ignored. Every flag it would clear is already 0 at reset, so by effect it changes nothing |
| hsi, hse, plant | i2c1 (hse: also i2c2) | R CR1, then W CR1 = 0, `same` | 0x08100AE0/AE6 (hsi), 0x081050BE/C4 (hse) | ChibiOS I2Cv3 `i2c_lld_start` `:939` `dp->CR1 &= ~I2C_CR1_PE`, before the clock enable (`:942`) | the read returns invalid data, and the write of it is ignored |
| hse | usart2, usart3, usart6 | R CR2 (0x04), CR3 (0x08), CR1 (0x00) | 0x080FE396-9A | `ChibiOS::UARTDriver::set_options` (`UARTDriver.cpp:1574-1576`). It keeps the options for `begin()`, and returns at `:1699-1702` when CR2 and CR3 read back unchanged, so it writes nothing with the clock off | invalid data, compared and dropped |

- **No boot touches GPIO, TIM1/8, SPI1, the ADCs or DMAMUX1 with the clock off, and none clears an oscillator.**
- The HSE boot also writes the unguarded BDMA (`machine-0.bdma`, 9 writes) while it is locked. That is outside the guarded set (`RUL-17`).
- **P12 ✔** (`dmaInit`, both boots).
- **P13 ✘:** I2C (both boots) and the USARTs (HSE) are touched too, by `i2c_lld_start` and `set_options`.
- **P16 ✔** for the boots.
- **The work order's flag condition fired.** Built as ruled, both boots refuse: first at the DMA1 LIFCR write, if a write-only register's held content is its read value; then at the I2C1 CR1 read in any case. It was posted on the bus at 14:37Z, with the forks.

## 4. The oscillator clears (M3)

- **The manual disagrees with itself, for all three oscillators, not only HSI (P14 widened):**
  - The prose (§8.5.2: HSE p340, HSI p341, CSI p342) blocks a clear when the oscillator "is used directly (via software mux) as system clock" or "is selected as reference clock for PLL1, with PLL1 enabled and selected to provide the system clock".
  - The bit texts (HSEON p384, CSION p385, HSION p386) block it when the oscillator "is selected as reference clock for PLL1 with PLL1 enabled (PLL1ON bit set to '1')", with no condition on sys_ck.
- **The stock RCC already ignores a blocked clear (P15 ✘), on the prose's condition.**
  - `STM32H7_RCC.cs` L137-145, L160-167, L176-184 restore the bit when `IsSystemClock<osc>` or `Is<osc>DrivingSystemClockThroughPll1` (L1568-1578: the PLL source and `SW` = PLL).
  - It logs a Warning and writes no record.
  - Measured in §1: CR stays 0x25.
  - So in the "sys" and "pll1sys" cases the twin already does what silicon does, silently.
  - In the in-between case (PLL1 on that source, sys_ck not PLL1), the stock clears the bit, which the bit text forbids and the prose allows.

## 5. The suite (M2)

`suite.sh probe` on d19f824 with the probe patch, under the Tviburi suite lock: 15:35-16:16:10Z, 565 tests, load at the end 7.37 7.98 7.23. Seven FAILs, all from the probe patch's own unlock (it keeps every guard unlocked to see the access), not from main: `rcc-reset`, `rcc-adc3`, `gpio-adv-monitor`, `dma-clock`, `usart-clock`, `i2c-clock`, `dmamux-norcc`. The probe lines, by `probes.py` on `/scratch/forge/tvi-1311/suite-probe/spike.EdmOfT`:

- **24 cases touch a guarded peripheral with its bus clock off** (or write an oscillator clear the manual blocks).
- **19 of them write; 5 only read.**
  - The 5 read-only cases are `dma-offset`, `dma-offsetndt`, `dma-registrations`, `dmamux-byte` and `dmamux-registrations`, all USART1 ISR monitor reads.
- **Writes, by peripheral:**
  - **spi1:** in 5 cases (`conditions`, `bench-undeclared`, `rcc-unenabled`, `rcc-dma`, `rcc-spi1off`). These already refused `TVI-SPI-ENABLE` on main.
  - **The DMA streams' USART TDR writes,** with the USART never clocked: 6 cases (`dma-reassert`, `dma-done`, `dma-disable`, `dma-usart23`, `dma-usart6`, `dmamux-livedone`). On main the bus lock dropped them, and the cases assert DMA behaviour, not the USART's.
  - **The lock's own cases:** `dma-clock`, `usart-clock`, `i2c-clock` (a read, then a write of the held 0), `dmamux-clock`, `rcc-reset` (TIM1 after TIM1EN cleared), `gpio-adv-monitor` (GPIOAEN never set).
  - **The blocked HSION clear:** `rcc-oscsys` and `rcc-blocked`, both with the HSI as sys_ck.
- **On the stage-1 build (HEAD), 15 of the 24 fail as written.** The rewrites are in §6.
  - The SPI five and the read-only five pass unchanged.
  - `i2c-clock` and `rcc-adc3` asserted the lock itself.

## 6. The write side, built (stage (2), ruled 2026-12-24T14:48Z (a))

- **CI's enforcing boots on 5b16b3f** (`boots.sh plain`, `boots.CBrkW0`, 15:02:33-15:04:34Z, load 3.91 → 11.06, 46 GiB available):
  - `ENFORCING PASS`, exit 0; the plant still refuses as before.
  - No `TVI-*-ENABLE` record: every clock-off write §3 lists changes nothing by effect.
  - The only locked accesses left are the hse boot's 9 to the unguarded `bdma`.
- **The sweep** (`sweep.sh`, `control-plain.0llfNP`, 15:05:41Z, load 4.72, 46 GiB) took each of the 31 gated instances from reset, with its clock off, through three accesses:
  - a write of a register's reset value: no record;
  - a read: no record (SPI1 refuses, as on main);
  - a changing write: exactly one `TVI-<CLASS>-ENABLE` `predicted-fault`, naming that instance's own enable bit.

  No access met the bus lock.
- **`Records.Writable`** is 0 for every read-only register (DMA LISR/HISR, USART ISR/RDR, I2C PECR/RXDR, SPI SR/RXDR/TXCRC/RXCRC, ADC DR/JDR1-4/CSR/CDR/CDR2, DMAMUX CSR/RGSR). So a write there is dropped, and never reaches a stock read that pops.
- **The cases** (`tests/1311/enable.sh`, nine) all pass on 2bbf9c1. The mutants (`mutate.sh`, rows from `mutants-1311.py`) are counted in FEEDBACK.
- **After the 15:37Z rulings:**
  - TVI-RCC-OSC, the JDR fix and the reduction; their cases (`oscsys`, `oscpll`, `oscgap`, `oscfree`, `adcjdr`) pass, as do the first nine. All 14 pass again on 4edf083.
- **CI's enforcing boots on 0ffdfeb** (`boots.sh plain`, `boots.ehPv1b`, 16:39:58-16:42:55Z, load 6.94 → 24.14, 43 GiB available):
  - `ENFORCING PASS`, exit 0; hsi, hse and the plant are as before.
  - The only locked accesses are still the hse boot's 9 to `bdma`.
- **The cases §5 found failing,** rewritten (FEEDBACK F10), on the stage-1 tree (`fix2`, `fix3`, `fix4`; 16:2x-16:38Z):
  - the 15, the 7 ledger cases, `adv-bench`, `adv-release` and `conditions` all pass.
  - `dma.sh` whole (57 cases, with the USARTs clocked): all pass but `ledger` and `clock`, both since rewritten and passing.

## 7. The read side (stage 2: RUL-18's read clause, amended 2026-12-24; form (i), ruled 2026-12-24T21:30Z)

The predictions are `PREDICTIONS-reads.md`, committed before any of this ran.

- **CI's enforcing boots on bc39c40** (`enf-reads.sh reads1`, 21:37-21:39Z, load 7.73 → 14.08, 45 GiB available):
  - **hsi** gains exactly one clock-off read record: i2c1 `I2C_CR1 (read, bus clock off)`.
  - **hse** gains exactly 11:
    - i2c1 and i2c2 `I2C_CR1`;
    - usart2, usart3 and usart6 `USART_CR1`, `CR2` and `CR3`.
  - The only problems in either boot are those counts against the old `tests/1301/acknowledged.tsv` (hsi 1, hse 5). Neither boot has a refusal, and the plant refuses as before.
  - `acknowledged.tsv` now holds the measured counts.
- **The affected cases on cbdcbf9** (`reads-cases`, 21:40-21:42Z, load 9.82 → 10.11): all 21 checks of 17 tests pass:
  - `enable-reads`, `enable-i2cclear`, `enable-spi`, `conditions`;
  - `rcc-unenabled`, `rcc-spi1off`, `rcc-dma`, `rcc-unheld`;
  - six ledger cases;
  - `i2c-clock`, `usart-clock`, `dmamux-clock`.
  - `rcc-unenabled` now has three TVI-SPI-ENABLE refusals, all writes, where it had four. Its SPI1 CR1 read is an acknowledged record.
- **`enable-reads`:** with every bus clock off, one read per class serves 0 and passes:
  - GPIOA_MODER, TIM1_ARR, DMA1_S0FCR, DMA1 offset 0xD0, DMAMUX1_C0CR, USART2_ISR (read twice), I2C1_ISR, ADC1_CR and SPI1_CFG1;
  - nine records in all, one per register, the hole named `offset 0xD0`.
- **After the review fixes, on c502a09** (21:47-21:48Z, load 7.16 → 10.66, 45 GiB available): `enable-reads` (now also SPI1_CFG2 by a 16-bit read and SPI1_CR2 by an 8-bit one, each pinned to its class's rule), `enable-spi` and `conditions` pass. CK47, CK54-CK59 are killed. On 58ba56d, CK40, S5-03 and CK47-CK57 were all killed, and `i2c-clock` and `dmamux-stockspi` passed.
