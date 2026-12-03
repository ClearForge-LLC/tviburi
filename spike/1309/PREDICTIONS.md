# TVI-WO-1309 stage (1): predictions

Written by the TVI-WO-1309 builder on 2026-12-02, before any run, on `main` `8be4b0f5`. `RESULTS.md` holds the measurements, each set against its row here. A wrong prediction stays as written.

**What was known when these were written:**
- I had read the work order, the 2026-11-30 audit and its response, and RUL-09 (e) and (f).
- The planted firmware `firmware/{rcc,spi1,usart,i2c,dma,dmamux,adc,flash,pwr}.rs` never writes a GPIO register. Only `gpio.rs` and `timer.rs` do.
- No Nucleo is attached to Furnace: `lsusb` shows no ST-LINK, and there is no `/dev/ttyACM*`.

| # | What is measured | Prediction | Confidence |
|---|---|---|---|
| P1 | **F2:** SPI1 started correctly by `rcc.rs` `clocked`, with PA5–PA7 left at reset | `CHECK PASS`, 0 records. `WhichSignal(5..7)` on `gpioPortA` reads analog | high |
| P2 | **F2:** the same for a USART (`usart.rs`) and an I²C (`i2c.rs`) planted pass case | Each `CHECK PASS`, 0 records, and no pin of either carries the bus's signal | high |
| P3 | **F3:** the audit's input (HSI, `DIVM2` = 32, `DIVN2` = 3, `PLL2ON`, `DIVP2EN`, `SPI123SEL` = 001, then SPI1's start) | 0 records. The kernel-clock query says spi1 is running on `pll2_p_ck`, and the frequency rule says "outside the ranges p404 gives" (ref 2 MHz, VCO 8 MHz) | high |
| P4 | **F4:** the audit's input on the board as committed (sys_ck 400 MHz, AHB 200, every APB 200; no PWR guard) | 0 records | high |
| P5 | **F4:** P4's input with `pwr` restated on the board | `TVI-RCC-VOS` refuses at the first write that raises a clock past VOS3's limit (DS12117 p210), which is the switch to 400 MHz or the first APB at 200 MHz | medium |
| P6 | **F4:** the board's suites with `pwr` added (`scripts/guards` + the restatement) | Cases whose planted firmware clocks past VOS3 without writing `PWR_D3CR` change verdict to `TVI-RCC-VOS`: the RCC suite's ArduPilot and generated sequences, and `flash.rs`'s paths, which write D3CR with no `PWR_CR3` before it. **Between 10 and 40 cases.** Fixing the firmware (CR3 once, then VOS1, then wait for `VOSRDY`) restores each | medium |
| P7 | **The pin rule against existing cases:** a start with a required signal on no pin refuses | **Every case that starts SPI1, a USART or an I²C changes verdict.** None of their firmware routes pins. Between 80 and 200 cases across `rcc.sh`, `spike.sh`'s SPI cases, `usart.sh`, `i2c.sh`, `dma.sh` and `dmamux.sh`, and a similar share of the mutants. One shared pin setup per firmware file restores them | medium |
| P8 | **The pin rule on real ArduPilot:** Sentinel-02 (HSI) and Sentinel-03 (HSE), every guard enforcing | 0 hits. ChibiOS routes every hwdef pin in `__early_init` before any driver starts. The risk is a UART started with `RE` = 1 whose RX pin the hwdef omits | medium |
| P9 | **The PLL-range rule (`PLLxON` refused outside p404, p407, p410)** | 0 hits on either ArduPilot boot. Among existing cases, `rcc.sh` `gen-hc16` changes (VCO 128 MHz), plus 1–4 others that plant an out-of-range PLL on purpose (`oscclear`, `pllref`, `divm0`, `lost-pll`) | medium |
| P10 | **Which fires first** when a start has both a pin fault and a clock fault (the scar case) | The clock rule (`TVI-SPI-KERNEL`), if the pin check runs after it at the same start. Cases asserting `len(recs) == 1` then hold. That is a design choice to make, not a measurement | n/a |
| P11 | **The non-failing record:** distinct (instance, field) pairs whose `stock-wrong` or acknowledged path one ArduPilot boot takes, emitted once each | **Between 100 and 500 per boot, about 250.** Most are DMA, timer, SPI and USART rows. Sentinel-03 (HSE, USART6, DShot timers dropped) differs from Sentinel-02 by tens | low |
| P12 | **The record prototype's memory cost** on the budget's boot | Under 8 MiB: strings built once per field, a `HashSet` per guard | medium |
| P13 | **Rows that narrow**, out of the 435 rows of class `stock-wrong` (143) or `acknowledged` (292) in v0.2.0's ledger | Rows allowing `Any` with a finite "read for" set narrow to it: **about 200**. Finite rows wider than their read set: **16**, the audit's count. "Read for every value" (such as `SPI_TXDR`): **10–30**, which need a ruling. Rows with no "read for" set (pre-1206 A-rows): **about 150** | low |
| P14 | **"Unaffected" preconditions a guard can check** (the audit's `MINC` = 0 with `NDT` > 1) | Fewer than 20 are a single-register predicate like `MINC`. Most cite run behaviour ("never reads SR") that no write-time predicate can hold | low |
| P15 | **`predicted-fault` rules with no bench row** | 8, the audit's list: `TVI-DMA-EN`, `-ROUTE`, `-SHARED`, `TVI-USART-KERNEL`, `TVI-I2C-KERNEL`, `TVI-ADC-KERNEL` and the two `TVI-RCC-PLL` branches. Of the 36 existing rows, all read "not run" | high |
| P16 | **Which bench rows can run on a Nucleo now** | None from Furnace: no board is attached. That's the architect's question | high |
| P17 | **F13:** a mutant `if(false)` on each untested `TVI-RCC-PLL` branch (PLLSRC under a running PLL; `DIVMn` under `PLLnON`) | Both survive the suite as it stands | high |
| P18 | **The folded-in runtime by-name lookups** (SPI `Rcc(out …)`, the USART, I²C and ADC runtime paths) with a stock `rcc` | Each throws `InvalidCastException` at its first runtime use: the SPI at its first access, the USART at UE, the I²C at PE, the ADC at ADEN. Renode logs it, and the guard's record is missing | medium |

**Staging, predicted:**
- **The pin rule:** the firmware pin setup, the query at three starts, `live`, and the mutants. Over 600 lines, so it splits in two: the firmware first, then the rule.
- **PLL ranges, with F13 and the `Records.Named` runtime lookups:** under 400.
- **PWR on the board, with `firmware/` fixed:** under 400.
- **The record kind:** the guards' common path, the check's counting and the `--expect` interplay. About 500.
- **Narrowing and preconditions:** generator data plus the release check. About 600.
- **Bench rows:** the format and the release refusal, under 300.
- **F12 and F23:** under 300.
