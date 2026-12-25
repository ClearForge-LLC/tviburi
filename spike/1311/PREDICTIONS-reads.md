# TVI-WO-1311 stage 2 (the read side): predictions

The `tvi1311` builder wrote these on 2026-12-24, on branch `wo/tvi-1311-reads` at 2d9ddab (stage 1, #110), and committed them before any measurement.

**The ruling.** RUL-18 was amended on 2026-12-24 by Scotty (#111):
- a clock-off read is recorded, naming p373;
- it does not fail the run;
- the twin returns 0, as before;
- a bench row asks what silicon returns.

These predictions assume form (i), which is still to be ruled: an `acknowledged` record with class `acknowledged`, once per (peripheral, register).

- **R1. The CI boots.** Both still give `ENFORCING PASS`.
  - **hsi** gains exactly one acknowledged field: i2c1 `I2C_CR1`, read by `i2c_lld_start`.
  - **hse** gains 11:
    - i2c1 and i2c2 `I2C_CR1`;
    - usart2, usart3 and usart6 `USART_CR1`, `CR2` and `CR3`, read by `set_options`.
  - `tests/1301/acknowledged.tsv` moves by exactly those counts. No other instance's count moves.
- **R2. No refusal is added or removed in either boot.** Both boots already reach their end with these reads dropped and no record.
- **R3. SPI.**
  - A clock-off SPI1 read is no longer refused (`TVI-SPI-ENABLE` keeps writes only); it records like the other classes.
  - `conditions` and the cases that read SPI1 unclocked change:
    - `rcc-unenabled` loses its read refusal (one of its four records);
    - `conditions` loses the branch it lists for an SPI1 read.
  - Each needs its expectation rewritten. Between 1 and 4 cases.
- **R4. The suite otherwise.** The cases that read a guarded peripheral unclocked keep their verdicts, because a record does not fail a run. They are:
  - the five USART1-ISR monitor-read cases;
  - `i2c-clock`;
  - `dmamux-clock`'s UNCLOCKED read;
  - `rcc-reset`'s TIM1 read.

  Each case that holds the acknowledged count of an instance it reads unclocked changes; I expect none outside `ci-enforcing.sh`.
- **R5. The planted read cases** (`tests/1311/enable.sh`, one read per class) now expect the record. Each class's read mutant (the record removed) is killed by its case.
- **R6. Wall time and memory:** no measurable change in the boots. The record is emitted at most once per (peripheral, register), and there are at most 11 per boot.
