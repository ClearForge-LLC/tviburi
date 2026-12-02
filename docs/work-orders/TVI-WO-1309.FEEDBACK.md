# TVI-WO-1309 FEEDBACK

Builder: the TVI-WO-1309 builder, 2026-12-02. This file grows with each stage's PR.
- **Stage (1):** measured and stopped (`spike/1309/PREDICTIONS.md`, `RESULTS.md`). Pins ruled early at 08:02Z; the rest ruled at 11:57Z (Q1–Q6, staging S1 → S8, and their conditions).
- **Stage (2):** one PR per stage, S1 first.

## S1 — the runtime RCC lookups by `Records.Named`; `renode-held`'s trap

### What was built

| Item | Where | Evidence |
|---|---|---|
| **The 11 runtime `TryGetByName<GuardedSTM32H7_RCC>` lookups use `Records.Named<T>`** (SPI 1, USART 4, I²C 3, ADC 3) | `model/GuardedSTM32H7_SPI.cs`, `GuardedSTM32F7_USART.cs`, `GuardedSTM32F7_I2C.cs`, `GuardedSTM32H7_ADC.cs` | With the rcc stock, Renode no longer aborts (before: `InvalidCastException`, `renode-exit=134`, no end record; `spike/1309/RESULTS.md` §6, P18). Each guard takes its own no-RCC path: `TVI-SPI-ENABLE`, `TVI-USART-CONFIG`, `TVI-I2C-CONFIG`, `TVI-ADC-CONFIG`, each unmodeled, on every access, and every guard ends with `rcc=none` |
| **A stock-rcc case per guard** | `tests/1309/stock-rcc.repl`; `dmamux-stockspi`, `-stockusart`, `-stocki2c`, `-stockadc` | Renode exits 0 with no monitor error; the read and the write each refuse by that guard's rule; all four guards end. `stockusart` also puts a byte on usart1's line, which reaches the lookup in `Clocked()` with no register access |
| **Mutants** | `tests/mutants.tsv` S1-01 … S1-06 | All six killed: each guard's lookup at the site a stock rcc reaches (SPI `Rcc()`, USART `Unloaded` and `Clocked()`, I²C `Unloaded`, ADC `Config()`), and the trap |
| **`scripts/renode-held`'s trap** | `scripts/renode-held` | The run mode kills its writer and removes the pipe's directory on exit, HUP, INT and TERM. The `held` test runs it on the host: a command that ends (rc 0), one timed out (rc 124), and the script sent TERM (rc 143) each leave no directory and no process holding the pipe. `--fifo` mode is unchanged: its writer must outlive the script |
| **Size** | — | 9 files, about 100 lines changed (S1's code and tests). The branch also carries `spike/1309`, stage (1)'s record |
| **Gate** | — | The whole suite on S1's head `080ccd8` (main `8be4b0f` already in it), under `flock -o`, queued behind 4418's prepush (12:52Z) and run 13:54Z–14:35Z: 531 tests ran, 602 `ok`, 0 failed, `ALL PASS`, `suite-exit=0` |

### Findings

- **Six of the eleven sites can't be reached with a stock rcc.** They sit behind each guard's hold check (`Unloaded`, `Config()`), which refuses every register access before them, in either mode: USART `RefusedKernel` and `KernelHz`, I²C's kernel clock and its query, ADC's query and `AdcHz`. They're converted so every lookup has one form; no case can kill a mutant there, and none is claimed.
- **A TERM to `renode-held` waits for its command.** sh takes a trapped signal once the foreground command returns. Before S1, TERM ended the script at once and left `timeout`, Renode and the writer running. Now the command's lifetime is the same as before, the script waits for it, and then it cleans up. SIGKILL still leaves the writer and the directory, which end with the container.

### Adversarial pass

- **A name holding a non-RCC instance other than the stock rcc:** `Records.Named` returns null for any type but `GuardedSTM32H7_RCC`, the same path as no instance at all.
- **Another lookup by name elsewhere in `model/`:** none. The rest are `GetPeripheralsOfType<T>`, which filters by type and can't throw.
- **A mutant at a site no case reaches:** first tried at the ADC's `AdcHz`, it survived. It was retargeted to `Config()`'s hold check, the site the stock rcc reaches, and killed. The USART's byte path (`Clocked()`) was found the same way and given its own case and mutant.
- **The byte's exception caught by the monitor instead of aborting Renode:** the cases assert no "There was an error" line in `renode.out`, as well as `renode-exit=0`.
- **`rm -rf "$d"` with `$d` unset:** the trap is set only after `held` has made the directory; under `set -e` a failed `mktemp` exits before it.

### Reduction pass

- **Done, ruled 15:52Z:** `tests/1308/f11-stock-rcc.repl` was `tests/1309/stock-rcc.repl` without spi1 and i2c1 (and its header). It's removed, and `f11stock` runs on S1's fixture. Its check lines are unchanged: `CHECK_GUARDS` still holds usart1 and adc3, so `--expect` judges those two as before. On the new platform `f11stock` passes, and `LV06-namedTyped` is still killed by it.
- **Kept:** the six unreachable conversions (one form for every lookup; a revert would bring back the throw on any future path that reaches them).

### After review (15:52Z): `route`

- **CI's `route` failed on `7697d6f`.** `spike/1309/RESULTS.md` and `spike/1309/prelude.py` name `docs/` and `roadmap.md`, and the inventory lists neither. Both only cite `docs/roadmap.md:170`, one in prose and one in a docstring. Neither opens it. The four rows are now in `tests/ci/citations.tsv`.
- **My gate missed it** because `tests/spike.sh` doesn't run `tests/ci/route.sh`. From now on, `route.sh` runs locally before every push.
