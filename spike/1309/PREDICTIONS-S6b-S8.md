# TVI-WO-1309 S6b + S8: predictions, before any measurement (2026-12-20)

Ordered 2026-12-20 (owner's go; the architect's brief, quoted in FEEDBACK § S6b+S8 at close). Scope ruled 17:50Z: S6b is `MINC`, then the
28 own-register rows of `RESULTS.md` §7; F12's six items; F23's flash-offset address space and `TVI-DMAMUX-PAIR`'s instance. The adc
`query` interleave (ruled 2026-12-07T00:06Z) is in, as its own commit (`dfa46cc`).

**What these rest on, read before writing (no run made for this stage):**
- four static maps of `main` `38d4753`: the code, the stock Renode 1.17.0 source, RM0433 Rev 9, DS12117 Rev 10;
- #95's CI enforcing log (run 47753902096): each boot's acknowledged fields, HSI 316 and HSE 479, on a model identical to `main`'s
  (`git diff 3fb835b origin/main -- model` is empty);
- S6a's gate logs (`~/.cache/tvi-1309/s6a-gate2`).

A claim marked **(unverified)** is a static reading no run has checked. Each can fail.

## S6b: the 29 rows (MINC and §7's 28)

**The design, as I read §7's lean** (open: question 1 of the stop): a row's record moves from the value trigger (Q3, 11:57Z: the first
write whose value differs from the twin's reset) to its path: the guard records the row when the stock model's wrong path is taken,
and not otherwise. Every other value passes as modelled, with no record.

**P1. The rows sort three ways:**

| Sort | Rows | n |
|---|---|---|
| **The path is observable and the excuse is off-chip.** A non-failing record at the path | `DMA_SxCR.MINC` (M2P, MINC = 0, NDT > 1, M0AR in memory, at EN; p663) | 1 |
| **The path is observable, but it is true only when the row's own excuse is false.** The firmware sees the twin's error | timer `DIER.CC1IE`–`CC4IE`, `UIE`, `CR1.URS`, `EGR.UG` (an SR read while the stock flag is wrong; p1597, p1589, p1599); `PSC`, `CR1.ARPE` (a change that takes effect at once while the counter runs, or at a UG with ARPE = 1; p1531, p1609); `RCC_RSR.RMVF` (an RSR read while RMVF should read 1; p451); `SPI_IFCR.EOTC` (EOTC with CSTART = 1, then an SR read with TSIZE ≠ 0; p2227); `I2C_CR1.RXIE` (RXNE with RD_WRN = 0; p2003, p2011); `USART_CR2.STOP` (a TDR write with STOP ≠ 00; p2076); `USART_CR1.PS` (a parity-bearing byte sent or read wide; p2042); `USART_CR1.RXFNEIE` (a FIFO-mode overrun; p2030) | 16 |
| **Does not fit** | `RCC_AHB2ENR.SRAM1EN`–`SRAM3EN` (a memory access the guard never sees); `RCC_CSR.LSION` (the IWDG's forced LSI, outside the guard); `RCC_D3CFGR.D3PPRE` (LPTIM2–5EN are `Zero` rows, so the path is unreachable when enforcing); `USART_CR1.PEIE` (a parity error is off-chip); `RCC_CR.HSEON`, `HSI48ON`, `PLL1ON`–`PLL3ON` and `CFGR.SW` (a time threshold DS12117 bounds only by typ/max, with no minimum, taken by every polling firmware: nothing narrows); `SPI_CR1.CSUSP` (its only observation already refuses `TVI-SPI-READ`) | 12 |

**P2. Rows S6b moves:** 17 (P1's first two sorts). 12 keep the value trigger, and their texts gain why. **This is fewer than 29,** so it
is a question for the ruling, not my choice.

**P3. Paths taken today (unverified, static):**
- No suite case takes any of the 16. Of the 16, neither CI ArduPilot boot takes any either (the row texts' armed-run evidence, and
  the firmware/monitor plants as decoded).
- Each of the 17 needs a planted case, and a mutant that case kills.

**P4. CI's enforcing boots, under the design above** (per-boot `acknowledged=`, today HSI 316 and HSE 479):
- HSI: −6 MINC value records, −5 others (RMVF, usart1 RXFNEIE, spi1/spi2 EOTC, i2c1 RXIE), plus MINC's path records.
- HSE: −12 MINC value records, −13 others (RMVF, RXFNEIE ×4, timer1 PSC/UG/ARPE/URS, EOTC ×2, RXIE, STOP), plus MINC's path records.
- **MINC's path records:** 1 per DMA stream that sends SPI1's dummy bytes with MINC = 0 (unverified: the row cites the armed run
  and the fixture, not these CI ELFs). So HSI 306 and HSE 455, within 1–2 each way.
- `tests/1301/acknowledged.tsv` is re-pinned to the measured counts.

**P5. Verdicts and rules in today's suite: none change** (unverified). Two test effects are known:
- `rcc-ackgate`'s TIM1 leg asserts no PSC record. Under the design it is vacuous, so `S5-11` would survive. Its leg is re-planted
  on a path.
- The 16 "excuse false" rows: if they become refusals (question 2), still no current case or boot takes them, so no verdict changes.
  If one does, that is a stop.

## S8

**F12** (reclass, or a rule; delegated by the brief, except where a case moves):

| Item | Lean | Cases that move |
|---|---|---|
| 1. PWR rev Y: no AHB/APB limit | **Reclass:** the rule headers and rows say "rev Y: CPU only; DS12117 states no rev Y bus limit". A rule would need a threshold no source states (only the test conditions /2, /4, DS12117 p109, p115): a value for the owner | none. A rule instead flips `pwr-revy200` (pass → refuse) |
| 2. RCC: sys_ck of unknown frequency | **A rule:** `TVI-RCC-VOS` refuses `unmodeled` when a write leaves the clocks uncomputable that were computable | **rule moves:** `flash-divp1zero`, `flash-divp1odd` (TVI-FLASH-WAIT → TVI-RCC-VOS, same write); `pwr-noclock` (TVI-PWR-VOS at D3CR → TVI-RCC-VOS at the earlier CFGR); records added in `usart-idlenone` (unverified) |
| 3. I2C TIMINGR "modeled", any value passes | **A rule** `TVI-I2C-TIMING`, `unmodeled`, at PE 0→1 (p1954, p2008): PRESC/SCLL/SCLH. SCLDEL/SDADEL reclassed (they need the bus mode) | none. `i2c-fields` sets PE with TIMINGR = 0: its plant writes TIMINGR first. Every generated boot's and ArduPilot's TIMINGR passes (`0x10C7123C`, `0x50D32A40`, `0x10D81340`, `0x10C7123B`, `0x300F38`) |
| 4. GPIO OTYPER "modeled", open-drain not | **A rule** `TVI-GPIO-OPENDRAIN`, `unmodeled`, when a pin is left in output mode (MODER = 01) with OTy = 1 (p538). AF open-drain passes | none in the suite (unverified). **It can fail on ArduPilot:** ChibiOS writes OTYPER before MODER, so an I²C bus clear restoring PB6/7 from push-pull output to AF open-drain passes through MODER = 01 with OT = 1. If the CI boot does, that is a stop |
| 5. DMA EN/NDTR reads when "completed" | **Reclass** EN and NDT to `stock, wrong` (a read rule refuses ArduPilot, which reads CR 11,770 times per stream; 1303 measure:98) | none in verdicts. EN and NDT records are added to the CI boots' dma counts; NDTR joins `baselines.tsv` |
| 6. `TVI-I2C-RESET` evaded by any access | **Reclass** (any one port access is taken as the three APB cycles: inferred, a bench row) | none. Tightening refuses ArduPilot (544 restarts, no CR1 read after the PE clear; 1306 measure §2.1) |

**F12 counts:** 3 reclassed (1, 5, 6), 3 with a rule (2, 3, 4).

**F23:**
- Every record's `access` gains `space`: the instance whose register map `offset` is in.
- The flash record raised by an RCC or PWR write gets `space` "sysbus.rcc" or "sysbus.pwr".
- `TVI-DMAMUX-PAIR` gets `space` "sysbus.dma1"/"dma2" and stays the dmamux1 guard's record.
- **Records that change:** the flash records in `tests/1304/flash.sh` (5 offset assertions) and `tests/1308/pwr.sh` (2), and the
  PAIR records in `tests/1308/dmamux.sh` (3). The flash offset changes value (question 4); PAIR's 0x10 stays.
- No verdict changes. `tviburi-check` ignores `access`, so an older checker passes the new key.

## Totals

- **Lines:** ~650 model, ~350 tests and plants, ~150 rows and texts: about 1,150, under the ceiling.
- **Verdict or rule changes predicted:** F12.2's three (no quoted ruling names them, so they are a stop). None in S6b or F23.
