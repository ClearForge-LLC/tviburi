# TVI-WO-1309 S7: predictions (committed before any measurement)

Ordered 2026-12-24 (the architect's kickoff; owner's go the same day). Off main `e759580`. S7 is the bench (Q5, ruled
2026-12-02T11:57Z, quoted in `TVI-WO-1309.FEEDBACK.md`), with the companions ruled 2026-12-21 (1309-F16, F17, F18, F20,
F21). Everything below is read from the source, not measured. A prediction that fails is a stop only where the kickoff says:
a case's verdict or rule changing beyond what a quoted ruling names, or a declared `predicted-fault` rule the audit did not
name that cannot be given a row.

## What will be built

- **Each guard's table.** `private static readonly string[] PredictedFaults = { ... }` in each of the eleven guards (DMAMUX's
  empty), passed to its `Records`. It lists every rule the guard can refuse as `predicted-fault`, by name.
- **The table tied to the code.** `Records.Refuse` refuses a rule its guard does not declare with kind `unmodeled`, not
  `predicted-fault`, and the condition says so. RUL-18 asks a bench row of a `predicted-fault`, so without one the honest kind is
  `unmodeled`. With every table complete nothing moves (P4); a table entry removed turns that rule's cases' kind to
  `unmodeled`, which they assert.
- **The release check** (`tools/tviburi-release`): reads each guard's table. It refuses:
  - a declared rule with no bench row for that guard;
  - a table entry that names no rule of its file;
  - a bench row whose result is malformed.

  It never refuses a row with no result, and never a row whose rule is not declared (R10, R11, G3, U1, U2, P1, P3 and I1 are
  rows for `unmodeled` or acknowledged rules, and stay).
- **The result format** (Q5): the bench file's ninth column (`result`, "not run") becomes five, after the rule's eight:
  `board`, `date`, `firmware_sha256`, `read_back`, `verdict`. An unrun row is `-  -  -  -  unrun`. A run row needs a board, an
  ISO date, 64 hex, a read-back, and `confirms` or `refutes`. **My lean on `refutes`:** the release refuses it, since a
  refuted row means its rule's kind or acknowledgement is wrong ("a confident wrong answer", RUL-18) and needs a ruling
  before it ships. The ledger's bench rows carry the five keys in place of `result` (consumer-visible: the v0.3.0 notes).
- **F21:** `tests/mutants.sh` checks every anchor of the rows it will run before it runs any; a stale row fails as that row
  (`FAIL <id>: ...`, not killed), and the run goes on with the rest.
- **F18:** `ResetCopies` keeps `rmvfHeld` (a machine Reset is a system reset; RCC_RSR is reset by power-on only, Table 65
  p450).
- **F17:** TVI-USART-PARITY's condition names M = 01 (9-bit frames, parity in bit 8, Table 408 p2042).
- **F20:** one comment per guard that carries the path plumbing, on why it is its own copy.
- **F16:** `pscActive` loads at the stock overflow's update event, if it stays under 30 lines with its case.

## Predictions

- **P1. The guards declare 26 `predicted-fault` rules,** over ten guards; DMAMUX declares none.
  - SPI 6: MODF, IOLOCK, CFG2-SPE, CFG1-SPE, ENABLE, KERNEL.
  - RCC 4: KERNEL, PLL, CLOCK, VOS (VOS's kind comes from `GuardedSTM32H7_PWR.Exceeds`).
  - DMA 4: EN, TCM, ROUTE, SHARED.
  - Flash 4: KEY, LOCK, WAIT, PROG.
  - GPIO 2: AF, PACKAGE.
  - PWR 2: VOS, SUPPLY.
  - Timer 1: LOCK.
  - I2C 1, USART 1, ADC 1: KERNEL.
- **P2. Six of them have no bench row, the audit's six,** and no other: USART-KERNEL, I2C-KERNEL, ADC-KERNEL, DMA-EN,
  DMA-ROUTE, DMA-SHARED. The release check, run with the tables and without the new rows, refuses exactly these.
- **P3. `bench-checks.tsv` gains 8 rows, 37 → 45:**
  - U3 (TVI-USART-KERNEL), I2 (TVI-I2C-KERNEL), A1 (TVI-ADC-KERNEL), D2 (TVI-DMA-EN), D3 (TVI-DMA-ROUTE), D4
    (TVI-DMA-SHARED), each keyed by the bit its existing case emits;
  - R13 (TVI-RCC-PLL, PLLSRC under a running PLL) and R14 (TVI-RCC-PLL, DIVM1 under PLL1ON), each with a new rcc case
    (`pllsrc`, `divmon`).
  - **The S6b+S8 rules add none:** every rule S6b+S8 added is `unmodeled` (or non-failing, MINC), and its bench row I1 is
    already in the file.
- **P4. No case's verdict or rule changes, except F18's.** With all 26 declared, the kind check moves no record.
  - **F18 moves one:** `rcc-rmvf`'s control "a read after a machine reset" now records a third TVI-RCC-RMVF (RMVF held across
    the system reset). As ruled 2026-12-21 (1309-F18).
  - **Expectations that move, by design (the rows added):** `rcc-ledger` (R1–R12 → R1–R14, with the two pairs), `dma-ledger`
    ([D1] → D1–D4), `usart-ledger` ([U1, U2] → U1–U3). No other ledger case pins a guard's bench list (i2c and adc pin
    none).
  - **F17** moves a condition text only, and `usart-frame`'s assertion of it.
- **P5. The anchor check finds 0 stale rows on main** (`e759580`).
- **P6. Neither CI ArduPilot boot changes:** no new rule, the same acknowledged counts. S7 touches no allow-list, and F16 acts
  only after a would-refuse in recorded mode (enforcing never diverges).
- **P7. Size:** about 400 lines (the kickoff's ceiling is about 2,500).
- **P8. F16 fits under 30 lines** with its case.
