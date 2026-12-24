# TVI-WO-1311 stage (1): predictions

The TVI-WO-1311 builder (`tvi1311`), 2026-12-24, on `main` `1f6dfd4`. Committed before any measurement (the process document, §3).

**What I read before writing these:**
- the guards' headers and their RCC lookups (`model/*.cs`), the RCC guard's `Clocked` table, `SyncEnables`, `UnlockGuarded`, `Holds` and `TryGetEnable`;
- the restatements' `RegistrationPeripheralAlias` lines;
- TVI-WO-1300a's measurement, M1 (the bus lock: a dropped access logs `Tried to read/write a locked peripheral` at Warning under `sysbus`);
- Renode's `SystemBusGenerated.cs` in `~/.cache/aet-4202/renode-src/inf` (not pinned to the build by hash);
- RM0433 Rev 9 (sha256 `672a9433…`): p373, p384-386, the `*ENR` pages, and the HSI prose (§8.5.2).

**Not yet run:** any Renode case or boot. I grepped `~/.cache/tvi-1309/suite-probe` and `ap2` for the lock warning and found none. That proves nothing: those logs look pruned, and the boots may not log at Warning.

## M1. Each guarded instance (`scripts/guards`), by mechanism

| # | Instances | Bus-clock enable (RM0433 Rev 9) | What happens today with the enable at 0 (predicted) |
|---|---|---|---|
| P1 | `spi1` | `RCC_APB2ENR.SPI1EN` p469 | It reaches the guard, kept unlocked by `UnlockGuarded`, and refuses `TVI-SPI-ENABLE` `predicted-fault`. That includes a write of the held content, which the amended `RUL-18` passes, so SPI changes too. |
| P2 | `gpioPortA`-`K` | `RCC_AHB4ENR.GPIOxEN` p459-460 | **Dropped at the bus**, because each port is alias-registered on `tviburiRcc` and locked by `SyncEnables`. A write is ignored, a read returns 0, and `sysbus` logs a Warning. No record: a silent pass. **1309-F14's "stores the write and serves the read as if clocked" is wrong here.** |
| P3 | `timer1`, `timer8` | `RCC_APB2ENR.TIM1EN`, `TIM8EN` p470 | Dropped at the bus, as P2. F14 is wrong here too. |
| P4 | `dma1`, `dma2` | `RCC_AHB1ENR.DMA1EN`, `DMA2EN` p455 | Dropped at the bus, as P2. The guard's header already says "covered, not refused" (ruled Q7). |
| P5 | `dmamux1` | `DMA1EN` **or** `DMA2EN` (p455: each "DMA*n* and DMAMUX1 clock enable") | Not alias-registered, so never locked. Its own guard reads `RCC_AHB1ENR` and drops the access itself, with no record ("covered, not refused", ruled Q4). A silent pass. |
| P6 | `usart1`-`uart8`, `i2c1`-`i2c3`, `adcM1S2`, `adc3` | the `Clocked` table (USART p462-470, I2C1/2 p463, ADC p455/p458); `i2c3`: `I2C3EN` p463, **absent from `Clocked`** | Dropped at the bus (`IRccWatched`: "never unlocked", 1300b (2)). A silent pass. For `i2c3`, `TryGetEnable` answers false, so under the new rule it would be `unmodeled` unless `Clocked` gains `I2C3EN`. |
| P7 | `flashController`, `pwr`, `rcc` | none: no `*ENR` bit gates their bus interface (only `FLASHLPEN`, in `RCC_AHB3LPENR`, for CSleep) | Every access passes, as today. **Lean:** outside the rule's reach, stated with the page. Not "no enable rule, so `unmodeled`", which would refuse every firmware. |

- **P8.** A dropped write matches silicon's ignored write (p373). A dropped read returns 0, where silicon returns "invalid data". So the gap the ruling closes is the missing record, not a stored write, for every class but SPI.
- **P9.** Unlocked, as SPI is, the stock GPIO, timer, DMA, USART, I2C and ADC models would store a clock-off write and serve the read as if clocked. F14 describes that counterfactual, not today.

## M2. The suite, and CI's two enforcing ArduPilot boots

- **P10.** The planted probe (M2's positive control) shows a lock warning, or a probe line, for one planted read and one planted write in each mechanism (P1, P2, P5, P6). If the boots' log level hides the `sysbus` Warning, the probe must be in-guard, not a log grep.
- **P11. The suite:** between 5 and 30 cases touch a guarded peripheral with its clock off, mostly by reads (monitor reads in `conditions.resc`, or a register read before the case's enable). A case whose writes were dropped would already have failed its own check. So few writes, and most of those write the reset value.
- **P12. The ArduPilot boots (from memory, ChibiOS `stm32_dma.c` `dmaInit`):** ChibiOS zeroes every stream's `CR` and writes all ones to `LIFCR`/`HIFCR` for DMA1 and DMA2 before any driver allocates a stream, which is when `DMA1EN`/`DMA2EN` are set. So I predict, at about 60%, that **both boots touch `dma1` and `dma2` with the clock off.**
  - The `CR = 0` writes equal the held content.
  - The `xIFCR` writes are to a write-only, write-1-to-clear register, which has no held content. Under the ruling as written, they would refuse.
  - If this holds, it is a stop (the work order's flag condition).
- **P13.** No boot touches GPIO, a timer, a USART, an I2C port, an ADC or SPI with the clock off: ChibiOS enables each before its driver's first access. DMAMUX1 follows P12: its channels are written at stream allocation, after the clock.

## M3. The oscillator clears

- **P14. The manual disagrees with itself on HSI.**
  - The bit text (p386) blocks the clear when HSI is sys_ck, or "selected as reference clock for PLL1 with PLL1 enabled".
  - The §8.5.2 prose blocks it only when PLL1 is also "selected to provide the system clock".
  - HSEON (p384) and CSION (p385) have the bit text's wording. The in-between case (PLL1 on that source, PLL1 not sys_ck) is a separate row.
  - **Lean:** `predicted-fault` where both texts agree; `unmodeled` in the in-between case for HSI. HSE and CSI follow the bit text unless their prose differs too.
- **P15.** The stock RCC clears the bit on a blocked clear, and its ready flag with it (from memory: its `CR` callbacks set RDY = ON). The CPU keeps running, so the run goes on as if the oscillator were off.
- **P16. Cases:** only `rcc-oscclear` (by its name) and at most two other RCC cases write a blocked clear. **Boots:** neither does. ChibiOS clears no oscillator that feeds sys_ck.

## Staging (predicted)

Two stages:
- **(a)** the shared rule, the RCC guard's enable table widened, the bus lock replaced for guarded peripherals, SPI's held-value exception, and the cases' preludes;
- **(b)** the oscillator clears, the bench rows and the mutants.

**P17.** Stage (a) is the larger: at least 1,000 changed lines, most of them in case preludes and the new cases.
