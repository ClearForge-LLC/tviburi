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

- **Withdrawn (ruled 15:52Z, withdrawn 16:42Z):** moving `f11stock` to `tests/1309/stock-rcc.repl`. S1's platform also guards spi1 and i2c1, so the case would boot something else, and `--expect` with `CHECK_GUARDS="usart1 adc3"` refuses their records ("a record from a source not named on the command line"). `tests/1308/f11-stock-rcc.repl` and the f11stock block are as on main.
- **Kept:** the six unreachable conversions (one form for every lookup; a revert would bring back the throw on any future path that reaches them).

### After review: CI on `7697d6f` and `a807e60`

- **`route` (on `7697d6f`).** `spike/1309/RESULTS.md` and `spike/1309/prelude.py` name `docs/` and `roadmap.md`, and the inventory lists neither. Both only cite `docs/roadmap.md:170`, one in prose and one in a docstring. Neither opens it. The four rows are now in `tests/ci/citations.tsv`.
- **`f11stock` (shard 9, `a807e60`): why my local run passed and CI's failed.**
  - `tests/spike.sh` tests a `git archive HEAD` export, not the working tree. I ran the case before committing the move, so it ran the old platform.
  - `LV06-namedTyped`'s "killed" ran on the old tree the same way.
  - On the committed `a807e60` it fails locally too, as in CI: `PROBLEM line 2: spi1: a record from a source not named on the command line` (and i2c1's).
  - No build or cache differed. **The rule now:** commit, then run.
- **`AD35-held` (shard 10, `a807e60`): its text no longer matched.** AD35's old text was the ADC hold check, which S1 rewrote to `Records.Named`, so `mutants.sh` stopped at "mutant text not found exactly once".
  - The row now has the new text, and the mutant is the same: the hold check becomes `if(false)`, killed by `adc-unheld`.
  - Every other row in `tests/mutants.tsv` matches exactly once. I checked that by script with the harness's own unescape.
- **Finding: `planted-64-MiB` is a flaky test (ruled 17:31Z; for the Tviburi backlog; not changed in S1).** On `a807e60` it refused `budget spread` where `budget` was wanted.
  - **The test doesn't run S1's code.** It boots main's tree against main's tree with `Planted64MiB.cs`; no S1 file is in either. Its harness files (`tests/1201`, `tests/1301`, `tools/tviburi-budget`, the IMAGE line of `tests/spike.sh`) are identical to main's.
  - **The plant's five boots on CI:** 741884, 740744, 739604, **704028** and 742972 KiB. One boot came in 36 MiB low, a spread of 38,944 KiB against the 32,768 KiB the judge allows. The median difference, 65,212 KiB, was in its window.
  - **Main's run on `8be4b0f`:** 733356–736216 KiB, a spread of 2.9 MiB.
  - **The same run's `budget` job** measured S1 against main at −416 KiB (medians 674836 / 674420).
  - **Locally on Furnace (`3942eb5`'s harness, then main's), both passed:** the plant's boots spanned 649144–656216 and 652792–660324 KiB, medians +64,648 and +69,324 KiB.
  - **For the backlog:** the spread judge is sensitive to a single outlier boot on a shared runner.
- **My gate didn't run what CI runs.** It ran `tests/spike.sh`'s cases only: not `route`, not the mutants, not `budget-tests`. Before every push I now run, under `flock -o` and in this order:
  1. `tests/ci/route.sh origin/main`;
  2. `tests/ci/shard.sh 1 1` (every case, then every mutant);
  3. `tests/1201/test-budget.sh origin/main`.
- **That gate on `3942eb5`** (under `flock -o`, 16:58Z–18:47Z, Furnace's Core Ultra 7 265K):
  - route: exit 0;
  - budget-tests on this tree and on main: ALL PASS;
  - `shard.sh 1 1`: 531 cases, ALL PASS (602 checks, 0 failed); 706 mutants, ALL MUTANTS KILLED; recorded 1237 of 1237 planned.
  - The commit after it adds only this FEEDBACK.

## S2 — TVI-RCC-PLL-RANGE at PLLxON; the Q2 cases re-planted; F13

### What was built

| Item | Where | Evidence |
|---|---|---|
| **TVI-RCC-PLL-RANGE** (ruled Q2), unmodeled. It fires on a CR write that sets PLLxON from 0 to 1 with PLLx outside RM0433's ranges: refx_ck 1–16 MHz; VCO 192–960 MHz (VCOH) or 150–420 MHz (VCOL); PLLxRGE holding refx_ck; VCOH not below 2 MHz. It's evaluated after TVI-RCC-PLL-REF, on RCC_CR as it would be after the write (HSIDIV) | `model/GuardedSTM32H7_RCC.cs`: `RefusedPllRange`, and `PllInRange`, split out of `PllHz` with its order and words | `f3`, `f3mux` (the audit's F3); `gen-hc16`; `rangeonce` (recorded: one record at the edge, none for a later CR write with the PLL on) |
| **`Running` unchanged** (ruled 19:27Z) | — | Making an out-of-range PLL "not running" would claim silicon stops (`RUL-18`). A PLL already on can't leave its range: TVI-RCC-PLL refuses changes under it, the stock model reverts HSIDIV under a PLL on the HSI (p385), and HSE and CSI are fixed |
| **Q2's 7 cases** | `tests/1300/rcc.sh`, `tests/1305/usart.sh`, `tests/1306/i2c.sh` | With the rule committed alone (a85f11a), exactly these 7 failed, and ArduPilot's hsi and hse each passed CHECK PASS with 0 problems (02:07Z–02:52Z) |
| — `gen-hc16` | rcc.sh | Now the rule's own case, a planted board mismatch: on this board's 8 MHz HSE, PLL1's ref is 1.6 MHz and its VCO 128 MHz. It's refused at PLL1ON (0x1090001) and nothing else refuses. SPI1 is never enabled, because the firmware stops at the refusal |
| — `oscclear` | rcc.sh | DIVM2 changes from 32 to 4, so PLL2 is in range (2 MHz ref, 258 MHz VCO). It's still refused by TVI-RCC-PLL-REF at the HSE clear |
| — `hzrge`, `hzvcoh`, `idlenorule`, `idlenone`, `nackclock` | usart.sh, i2c.sh | The RCC is recorded through hzpllon's sed (`/^tviburiRcc:$/,/mode:/s/enforcing/recorded/`), test-only. Each keeps its assertion word for word, and adds TVI-RCC-PLL-RANGE would-refuses with their range text: one each, and three for idlenone (PLL1, then PLL2 from the CSI and from the HSI) |
| **F13** | rcc.sh `pllsrcon`, `divmon`; i2c.sh and adc.sh `mreset` | PLLSRC and DIVM2 changed with their PLL on: TVI-RCC-PLL, predicted-fault (p398-399). `machine Reset` resets the I²C and ADC guards' copies, as their RCC reset pulses do |
| **Mutants** | `tests/mutants.tsv` S2-01 … S2-08 | All eight killed: rcc-f3mux, rcc-rangeonce, usart-hzdivr, rcc-f3, rcc-pllsrcon, rcc-divmon, i2c-mreset, adc-mreset |
| **The re-planted cases' killers** | — | All killed again: HZ01-rge by hzrge, HZ02-vcoh by hzvcoh, I259-kernelHzVcoRange and I255 by nackclock, US50 by idlenorule, US62 by idlenone, C22 by oscclear, C09 by pllref |
| **Size** | — | Code and tests: 8 files, about +215/−40, not counting this FEEDBACK. That's under §10.2's ~350, because Running is dropped |

### RESULTS §10.2, S2's row amended (the staging doc is the architect's, so the amendment lives here)

| Stage | Scope | Size | Cases changed |
|---|---|---|---|
| **S2** | PLL range at `PLLxON`, at the 0→1 edge only, after TVI-RCC-PLL-REF (`unmodeled`; p404, p407, p410). ~~`Running` using the same range~~ is dropped (ruled 19:27Z). `f3` and `f3mux` planted. F13: `pllsrcon`, `divmon`, and a `machine Reset` case for I²C and ADC, each with a mutant | about +215/−40 | The 7 of Q2's table: gen-hc16 becomes the rule's own case; oscclear gets DIVM2 = 4; five recorded-mode re-plants (ruled 19:27Z) |

### Findings

- **The memory budget's own test was flaky, and its plant has been replaced** (#87, ruled 20:22Z and 20:27Z; the judge is untouched). `planted-64-MiB` failed three ways on #86's three CI runs:
  1. **`a807e60`, EPYC 7763:** one outlier boot made the branch's spread 38.9 MiB (in S1's findings above).
  2. **`ac5f3c2` attempt 1, Xeon 8573:** the plant was absorbed. The branch median was 735,980 KiB against main's 733,132 (+2,848 KiB), with the plant run in 5 of 5 boots and no refusal. A 64 MiB managed array lands on the large-object heap and triggers a full GC, which frees about as much garbage as it adds.
  3. **`ac5f3c2` attempt 2, Xeon 8370:** main itself was bimodal, with peaks 684,324 / 617,508 / 682,056 / 614,192 / 684,252 KiB. The branch median was 654,856 KiB, −27,200 KiB.
  - The test's plant is now 256 MiB unmanaged (`Marshal.AllocHGlobal`, every page written, held). It expects the refusal `{budget}` or `{budget, spread}`, with the difference over 128 MiB and at most 512 MiB.
  - **Ceiling:** the worst post-F14 main boot (799,508 KiB) + 262,144 = 1,061,652 KiB; the worst recorded boot (1,172,624) + 262,144 = 1,434,768 KiB. Both are under 1,572,864.
- **Finding for the backlog: the judge's `spread` rule (32 MiB) can refuse an unchanged branch on a bimodal runner.** The noise is all RssAnon, the .NET heap; RssFile spreads 0.2–5.5 MiB in every job.
  - **Main's spread by CPU since F14:**

    | CPU | Main's spread |
    |---|---|
    | EPYC 9V45 / 9V74 / 7763 | 1.0–2.8 MiB |
    | Xeon 6975P-C | 1.0–13.2 MiB, then 52.8 MiB (below) |
    | Xeon 8573 | 9.8 MiB |
    | Xeon 8370 | 70.1 MiB |
    | Furnace | 6.9–7.3 MiB |

  - **The `{budget, spread}` allowance fired on its first CI run after #87.** #86 at `308e530`, run 47013454896, `budget-tests` on a Xeon 6975P-C (L3 480 MiB):
    - main's peaks: 699,728 / 699,272 / 649,760 / 645,704 / 645,648 KiB, a spread of 54,080 KiB, bimodal;
    - the planted branch's spread: 53,724 KiB;
    - the medians: +258,532 KiB.

    Under "budget alone" it would have failed. On that runner the real `budget` job would refuse `spread` with no change at all. The judge's rule is out of TVI-WO-1309's fence.
- **At exactly 2 MHz, PLL range checking allows VCOH.** It's pre-existing in `PllHz`, and PLL-RANGE inherits it. p346 gives VCOH "2 to 16 MHz", and p347 says "lower or equal to 2 MHz, then VCOL must be selected". The manual disagrees with itself at 2 MHz, and the guard takes p346. Not changed.

### Adversarial pass

- **A PLL already on that leaves its range:** it can't. TVI-RCC-PLL refuses changes to PLLSRC, DIVMx, PLLxRGE, PLLxVCOSEL and PLLxDIVR while the PLL is on, and the stock model reverts HSIDIV under a PLL on the HSI (p385). `rangeonce` writes HSEON after an out-of-range PLL2ON and gets no second record. S2-02-rangeEdge, which drops the edge test, is killed by it.
- **Two PLLs set on in one write (by reading the code; no case):** each is tested in order, and the first out of range is refused; a refused write is dropped whole.
- **A PLLxON with no reference, in recorded mode (by reading the code; no case):** TVI-RCC-PLL-REF and TVI-RCC-PLL-RANGE both record, because recorded mode evaluates every rule per access. PLL-RANGE's text says "or with no reference", so the two agree. In enforcing mode only PLL-REF fires, since it's evaluated first.
- **The trial value of RCC_CR:** `crAfter` is swapped in for `PllInRange` and restored in a `finally`. A throw can't leave the trial value behind.
- **The would-refuse text:** each re-plant's `pllrange` check counts the RCC's TVI-RCC-PLL-RANGE would-refuses, requires unmodeled and RCC_CR on all of them, and the range text on the first. idlenone's count is 3, as ruled 02:07Z.
- **Recorded mode hiding another RCC refusal in the re-plants:** compared before and after, each re-plant gained only its PLL-RANGE rows (the PR's table). No other RCC record appeared.

### Reduction pass

- **Removed:** `PllHz`'s range code. It now calls `PllInRange` (one copy of the range test, its order and its words), so the rule and the frequency can't drift apart.
- **Kept:** `spike/1309/caserecords.py`, which made the before/after table, and `spike/1309/mutants-once.py`, which checks that every row's text matches exactly once. Both are stage records under `spike/1309`; neither is run by CI.
- **Considered, not done:** dropping PLL-RANGE's record when PLL-REF also fires in recorded mode. It would add a branch to save a duplicate that only recorded mode shows.

## S3a — the planted firmware's supply, its scale and its APB prescalers (F4's firmware half)

### What was built

| Item | Where | Evidence |
|---|---|---|
| **The supply, then Scale 1, first in every planted `reset`** (ruled Q6; stage (1) `prelude.py`, made a shared file) | `firmware/supply.rs`, `include!`d by adc, dma, dmamux, gpio, i2c, rcc, spi1, timer and usart `.rs` | `supply_vos1()`: PWR_CR3 = 0x02, wait for ACTVOSRDY (p262, p305-308), PWR_D3CR.VOS = 11, wait for VOSRDY (p310). `pwr.rs` is untouched (PWR is its subject) |
| **`flash.rs`: the supply configuration only**, then each path's own VOS | `firmware/flash.rs` `reset` | `supply()`; the 16 paths stage (1) saw refused TVI-PWR-VOS (`ACTVOSRDY` = 0) pass with PWR on the board (below) |
| **`flash.rs`: every APB prescaler at /2 before the raise** (`docs/roadmap.md:170`'s p210 breach) | `pll_p`: D2CFGR 0x440, D3CFGR 0x40, D1PPRE OR'd into D1CFGR; `prescaler` and `d1cpre`'s later D1CFGR write 0x8 → 0x48 | The values in `path="ap"`'s own SEQ (ArduPilot's). The 12 paths `flash-cr3` saw refused TVI-RCC-VOS at an APB above p210 pass with PWR on the board |
| **`rcc.rs` `rtcen`: PWR_CR1.DBP set before the first BDCR write** (p305, p427) | `firmware/rcc.rs` | `rcc-rtcen` passes with PWR on the board |
| **Mutants: none** | — | No guard, rule or test changed: the diff is firmware only. Mutation is sized to the guards a WO adds or changes, and S3a has none. No mutant row targets `firmware/` (the one firmware fixture, `nomark`, edits spi1.rs's MARK_AFTER line, unchanged) |
| **Size** | — | 11 files, about +64/−5 with `supply.rs`. Under §10.2's estimate |

### The stop condition (before the full gate; 06:02Z–08:44Z, under `~/.cache/tvi-architect/suite.lock`, load 7.72, 36 GiB available)

1. **Every acceptance case on S3a (`3ba9e0f`): 574 ok, 0 FAIL.** The same on main (`1758a25`): 574 ok.
2. **CI's enforcing job (build-release, `ci-enforcing.sh`): ENFORCING PASS**, ArduPilot hsi and hse.
3. **Records, case by case, S3a against main: identical in 506 of 506 logs but two values.** `flash-prescaler` and `flash-d1cpre` keep their one TVI-FLASH-WAIT (predicted-fault, LATENCY = 1, at D1CFGR); the access's value is 0x48 where it was 0x8, the D1PPRE bit S3a adds. **No verdict changed**, so §10.2's inferred "none" holds on the board as committed: the stock pwr serves both ready flags at once (Renode 1.17.0 `stm32h7.repl` L728), so every wait ends on its first read.
4. **The adversarial group** (12 tests, not in `acceptance`): 35 ok, 0 FAIL on S3a and on main (08:46Z–08:49Z). Records identical but their PCs: `adv-hook` and `adv-loglevel-modf`'s SPI1 refusals sit 0x1E later (0x08000030 → 0x0800004E, 0x08000034 → 0x08000052), the length of the prelude. No case pins a PC.
5. **PWR on the board (S3b's edit applied to a HEAD archive, `TVIBURI_TESTS=all`): 63 FAIL lines in 59 tests, against stage (1)'s 80 lines in `probe-pwr-vos1`.** 62 of the lines are in stage (1)'s list. Gone: the 16 `flash.rs` paths and `rcc-rtcen` (S3a), and `usart-idlenone` (its check rewritten in S2). Every new record whose PC is the firmware's is a Q6 subject (`flash` `vos3`, `over225`, `vosunknown`, `vosunknownlow`; `pwr` `nopwr`, `notjudged`). Every other new record is a monitor plant's (`pc: none`). So nothing behind the 12 `flash-cr3` first refusals reaches a further rule.

### Findings

- **RESULTS §8 put `rcc-rtcen-reset` under S3a's `rcc.rs` fix. It is a monitor plant** (`run_case rtcen-reset -`, no firmware): its BDCR write of 0x8000 is the monitor's, `pc: none`, refused TVI-RCC-DBP. S3b's monitor prelude must set PWR_CR1.DBP for it as well as the supply and VOS1, or that case moves to a DBP-setting plant of its own.
- **`i2c-mreset` (S2's F13) is a 49th monitor plant** (TVI-RCC-VOS at RCC_APB1LENR, `pc: none`): written after stage (1) counted 48. With `rtcen-reset`, S3b's harness prelude reaches 50 cases.
- **S3b's measured residual, then, 59 tests:** 50 monitor plants (stage (1)'s 48 less `usart-idlenone`, plus `i2c-mreset`, `rcc-rtcen-reset` and `rcc-pll1src`'s sys_ck plant); Q6's seven (`pwr-addr` loses its TVI-PWR-CONFIG refusal, since the board now has a PWR at 0x58024800); and `dmamux-f11full`, `f11dma`'s expectations.

### Adversarial pass

- **A wait that never ends:** on a platform whose pwr never sets ACTVOSRDY or VOSRDY, a firmware would spin to the case's time limit. Every platform in the suite was run: the stock pwr (L728) and `tests/1304/pwr-vos.repl` both serve the flags, and the PWR guard serves them after the write (the pwr-on-board run). No case timed out in either run.
- **A second CR3 write** (TVI-PWR-SUPPLY, p307-308): `supply()` is called once per `reset`, and only `pwr.rs` (untouched) writes CR3 itself. With PWR on the board, TVI-PWR-SUPPLY is recorded only by pwr's own five cases that plant it (`invalid`, `locked`, `recorded`, `reset`, `second`), with the same records as without.
- **`flash.rs` writing VOS after `supply_vos1`:** it doesn't call it; it calls `supply()`, so each path's own VOS (VOS3, VOS2, unknown) is still its subject.
- **D1PPRE kept across the later D1CFGR writes:** `prescaler` and `d1cpre` rewrite D1CFGR after the switch; both now write 0x48, so D1PPRE stays /2. The other paths write D1CFGR only in `pll_p`.
- **`edge` at 140 MHz:** APB 70 MHz, under VOS1's 100 (p210); it passes with PWR on the board.
- **DBP set by a read-modify-write:** PWR_CR1's other bits keep their reset value; with PWR on the board, `rcc-rtcen` records nothing.
- **The header's source for 0x440 and 0x40:** first written as "firmware/rcc.rs's sequence". It is there (the 71-pair `ardupilot` SEQ), but `flash.rs`'s own `ap` SEQ holds the same pairs, so the header now points there.

### Reduction pass

- **Removed:** `pll_p`'s three-line restatement of the prescaler pages; the header already holds it, and the comment points there.
- **Kept:** `supply()` and `supply_vos1()` as two functions; `flash.rs` needs the first alone. `#[allow(dead_code)]` on both, because each file is built alone and `flash.rs` never calls `supply_vos1`.
- **Considered, not done:** moving `pwr.rs` onto `supply.rs`. Its paths write CR3 and VOS in the orders they test, so a shared prelude would change its subject.

## S3b — PWR on the board; the monitor plants' supply prelude; Q6's platforms; f11 expects pwr=guard

### What was built

| Item | Where | Evidence |
|---|---|---|
| **PWR on the board** (ruled Q6) | `model/tviburi-nucleo-h753zi.repl`: `using "./stm32h7-pwr-restate.repl"` and `tviburiPwr` (enforcing, revision V), last in the file; `scripts/guards` names `pwr` | Every case on the board runs with TVI-RCC-VOS, TVI-RCC-DBP and the flash guard's real scale |
| **The monitor plants' prelude** | `tests/1309/supply.resc` (PWR_CR3 = 0x02, p308), `scale1.resc` (D3CR VOS = 11, p310; CR1 = 0xF000C100, DBP p305), `supply.sh` (`plant_lines`) | A case with no firmware gets supply.resc first and scale1.resc after each `machine Reset`, which puts VOS at Scale 3 and CR1 at reset and leaves CR3 written (p307, `GuardedSTM32H7_PWR.cs` `Reset`). Used by rcc, timer, flash, usart and i2c's `run_case`, spike.sh's `fields` and two `recorded` scripts, and `tests/conditions.resc` (`conditions`, `load`). A case with firmware gets none: its firmware writes its own (S3a), and a second CR3 write is TVI-PWR-SUPPLY. DBP is in it because with no PWR guard the RCC guard read DBP as 1; that keeps `rcc-rtcen-reset` (both BDCR writes, before and after its reset) and every other plant where main had it |
| **Q6: a platform without the PWR guard** | `pwr.sh` and `flash.sh`: `NOPWR=1` takes the restatement's `using` line and `tviburiPwr` off the board and `pwr` off the guard list; `pwr.sh` `PWRAT=<address>` puts the restatement back at another address | `pwr-nopwr`, `notjudged`, `addr`; `flash-vosunknown`, `vosunknownlow`, `over225` (ruled 12:10Z (a)): check lines byte-identical |
| **`flash-vos3` re-planted** (ruled Q6) and on the consumer's VOS-storing pwr (ruled 12:10Z) | `firmware/flash.rs` `vos3`: ACR 0x21, D1CPRE /2, HPRE /2: CPU 200 MHz, AXI 100 MHz, both within Scale 3 (DS12117 Table 111 p210); `NOPWR=1 PWR=1` | "Table 17 needs 2" (the guard's `Latencies17[3]`: 45, 90, 135 MHz). **FL11-vosRead** (`Flash.cs:531`, the read of a pwr *script's* D3CR) had vos3 as its only killer; on the PWR board the guard's `Scale` answers, and FL11 lived (`~/.cache/tvi-1309/s3b-mut/run.txt`: 1 ALIVE). On the consumer's script it's killed (`s3b-mut2/run.txt`). The guard's path at VOS3 is `pwr-flashvos3`'s, word for word |
| **`PWR=1` dropped from the board's flash cases** (ruled 12:10Z) | `flash.sh`: 15 cases (13 paths, `worse`, `gen`; `vos3` keeps it) | On the board it bound to the restatement's cancelled `pwr: @none` and did nothing. For each case, PWR_D3CR read last, main's script against S3b's guard (`~/.cache/tvi-1309/s3b-vos/result.txt`): 0xE000 (Scale 1) for 13, 0xA000 (Scale 2) for `vos2` and `gen`, equal on both |
| **`flash-ap`'s words** (ruled 12:10Z) | `flash.sh` | "PWR_D3CR (Scale 1, held by the board's PWR guard)", not "dropped by the stock pwr". The assertion is unchanged. D3CR read: 0x2000 on main (VOS 00), 0xE000 on S3b |
| **The DMAMUX pair's expectations** | `tests/1301/live-items.sh` | `rcc pwr=guard`, `flashController pwr=guard` |
| **Mutants: none added** | — | No guard changed. FL11 is the one row whose killer moved (above); `spike/1309/mutants-once.py`: 0 rows not exactly once |

### The 59-test residual, one at a time (S3a's PWR-board run)

| Tests | First new record | What fixed it |
|---|---|---|
| **50 monitor plants:** `conditions`, `fields`, `load`, `recorded` (spike); `flash-fields`; i2c `absentname`, `clock`, `clocklost`, `fields`, `isrmonwrite`, `mreset`, `nackpll`, `nacktime`, `rccreset`, `recnack`, `recorded`, `registrations`; rcc `cstart`, `kernelq`, `lost-alias`, `pll1src`, `reset`, `resetfwd`, `rtcen-reset`, `spi1off`, `spi1rst`, `tim2`; timer `config`, `fields`, `rccreset`, `recorded`, `registrations`, `reset`; usart `brrheld`, `clock`, `config2`, `dmarx`, `fields`, `hzbyte`, `hzport`, `idle`, `idleframe`, `idlehse`, `idlekernel`, `idlere`, `overrun`, `recorded`, `registrations`, `reset`, `rxoff` | TVI-RCC-VOS at an APB enable at 64 MHz (VOS3), `pc: none`; `flash-fields` TVI-FLASH-WAIT at VOS3; `pll1src` TVI-RCC-VOS unmodeled (sys_ck before the supply); `rtcen-reset` TVI-RCC-DBP | The prelude |
| **Q6's seven:** flash `vos3`, `over225`, `vosunknown`, `vosunknownlow`; pwr `nopwr`, `notjudged`, `addr` | TVI-RCC-VOS at the firmware's CFGR (PC 0x08000068–74); `addr` lost its TVI-PWR-CONFIG | Their platforms (above); `vos3` re-planted |
| **The DMAMUX pair:** `f11full`, `f11dma` | none: their expectation said `pwr=none` | `live_items` |

### The stop condition (before the full gate)

Every case (`all`) on S3b `e59f251` 12:01Z–12:57Z, CI's enforcing job, then every case on main `51bcccb` (main's own `spike.sh`; HEAD's sources `tests/1309/supply.sh`, which main lacks) 13:02Z–13:54Z, under `~/.cache/tvi-architect/suite.lock`; load 14.19 at the start, 37 GiB available.
- **Cases:** 609 ok, 0 FAIL on each side. **Enforcing:** ENFORCING PASS.
- **Records, case by case (518 logs each; rule, kind, register, value, condition, PC):** identical but for `flash-vos3`, the ruled re-plant: "LATENCY 2 … 200000000 Hz at VOS3: Table 17 needs 4" became "LATENCY 1 … 100000000 Hz at VOS3: Table 17 needs 2", same rule, kind, register, value and PC. **No other verdict or record changed.**
- **The five Phase 1 gate cases** (`fields`, `flash-fields`, `timer-fields`, `usart-fields`, `load`): their check lines are byte-identical to main's; only their monitor scripts gain the prelude.

### Findings

- **`flash-over225` can't be re-planted with the CPU within 200 MHz, and no enforcing PWR board reaches it.** The AXI clock is the CPU's divided by HPRE (rcc_hclk = sys_d1cpre_ck / HPRE, RM0433 Rev 9 p394-395), so AXI ≤ CPU. And on rev V the AHB limit is 200 MHz at VOS1 and 240 at VOS0 (DS12117 Rev 10 Table 111 p210), so TVI-RCC-VOS refuses first. An AXI clock above 225 MHz is a subject only where VOS can't be read: the stock-pwr platform (ruled 12:10Z (a)).
- **`spike.sh` run on another tree sources that tree's `tests/1309/supply.sh`:** an older tree must run its own `spike.sh`. My first "main" run used HEAD's script and stopped at once (no case ran); re-run with main's own.
- **C34-trialRestoresCr was masked on the PWR board** (the first full gate on 0ec1c4e: 1 ALIVE, `~/.cache/tvi-1309/s3b-gate/shard.txt`; killed in S2's gate). The PWR guard's `Clocks()` `finally` (`GuardedSTM32H7_RCC.cs:472`) wipes `crAfter` before `RefusedClockLoss` on a VOS-offset write (`RefusedVos`, :689, runs before it, :690; RCC_APB2ENR is a VOS offset, :1459), so `relost-pll`'s second write no longer saw the leak. A leak would still show through the guard's own queries (`Cr()`, :1212-1215: `PllOn`, the HSI divider, the kernel-clock query) and on non-VOS writes. It would not show in a bus read of RCC_CR, which `Served` (:653-665) takes from the stock model. Ruled (a)+(a′) at 17:56Z: `relost-pll` now reads RCC_CR back (PLL1ON = 1) and asks the guard's `RequireKernelClock("spi1", …)`, which must record nothing; measured on 0ec1c4e plus the change: both cases pass unmutated, and C34 is killed (by the TVI-RCC-KERNEL record the leak adds); the RCC_CR read alone left it alive (`~/.cache/tvi-1309/c34/result.txt`). C34's tests column is unchanged.
- **My wrong premise on C34:** I first told the architect an RCC_CR read returns `crAfter ?? inner` (:1214). That is the private `Cr()`; the bus read is `Served`. Measured before committing, and corrected.
- **sed's `/` delimiter:** my first NOPWR address (`/^using "/repo/…`) ended the regex at `/repo`, and sed read the rest as its `r` command, silently, so nothing was taken off. The smoke run caught it (six Q6 cases failed); it uses `\#…#` now.

### Adversarial pass

- **The prelude on a firmware case:** `plant_lines` passes a firmware case's lines through untouched; a monitor CR3 before the firmware's would be TVI-PWR-SUPPLY. TVI-PWR-SUPPLY is recorded only in pwr.sh's own cases (`fields`, `invalid`, `locked`, `recorded`, `reset`, `second`), as on main.
- **A `machine Reset` written otherwise:** every reset in the five harnesses and `conditions.resc` is the literal line `machine Reset` (grepped); each gets scale1.resc after it.
- **The planted platforms:** `tests/1300/hse16.repl` and `recorded.repl` include the board, so they carry the guard and their plants get the prelude as the board's do. `unregistered.repl`, `usart-unheld.repl` and `tests/1306/unheld.repl` don't, so the prelude's writes reach the stock stub, which drops them. Every case on each has main's records.
- **The timing cases** (i2c `nacktime`, usart `idle`, `idleframe`): the prelude's monitor writes come before the first `RunFor`, so they take no virtual time; the cases pass on their microsecond margins, with main's records.
- **DBP in every prelude:** main had no PWR guard, and the RCC guard read DBP as 1 (`GuardedSTM32H7_RCC.cs:979`), so DBP = 1 is main's state. `pwr.sh`'s DBP cases (`cr2dbp`, `bdcr`, `bdcrbyte`) get no prelude and keep DBP = 0.
- **`revy200`, `norev` and `rec`'s seds** run from `tviburiPwr:` to the end of the file; `tviburiPwr` is the board's last block, so they reach only it.

### Reduction pass

- **Removed:** `live_items`' PWR argument: both callers (CI's enforcing boot, the f11 pair) pass `guard`, so it's fixed in the function. `flash.sh`'s `PWR=1` on 15 board cases (13 paths, `worse`, `gen`).
- **Kept:** `tests/1304/pwr-vos.repl`, the consumer's VOS-storing script: `vos3` (FL11's killer) runs on it.
- **Considered, not done:** the prelude in gpio, dma, adc and dmamux's harnesses. Their plants passed on the PWR board with records equal to main's, so it would add lines that change nothing.

## S4a — the planted firmware and the monitor plants route each started bus's pins

### What was built

| Item | Where | Evidence |
|---|---|---|
| **The firmware's routing** | `firmware/pins.rs`, included by `spi1.rs`, `rcc.rs`, `i2c.rs`, `usart.rs` and `pwr.rs` | `route()`: RCC_AHB4ENR.GPIOxEN by read-modify-write and read back (p461, p372 b)), then per pin its AFSEL (AFRL/AFRH, p545-546) and MODER = 10 (p541), each by read-modify-write, so that no pin sits in AF mode on another AF. One `#[inline(never)]` call first in `reset()`, before the supply (ruled 2026-12-03T22:46Z; ChibiOS's `__early_init` runs `stm32_gpio_init` before `stm32_clock_init`). `rcc.rs` routes SPI1 in the paths that start it, and USART1's or USART3's TX in its three `usart-*` paths and `usart-lost-en` (TE only); `spi1.rs` routes SPI1, plus USART3's TX in `forge`; `i2c.rs` routes I2C1; `usart.rs` routes USART1, plus the other five ports in `kernelports`; `pwr.rs` routes USART3's TX in `bothrec` |
| **The pins** (DS12117 Rev 10 Table 9, all bonded on LQFP144) | `firmware/pins.rs`; `tests/1309/pins.sh` | Sentinel-02's hwdef where it has the bus (`sentinel-02.hwdef.dat:19-30`): SPI1 PA5-PA7 AF5, USART1 PA9/PA10 AF7, I2C1 PB6/PB7 AF4 (p89-90). Otherwise the first cell on a pin that is not a debug pin, not an LED and not used by another route: USART2 PA2/PA3 AF7, USART3_TX PB10 AF7, USART6 PC6/PC7 AF7, UART4 PA0/PA1 AF8, UART5 PB13/PB5 AF14, UART7 PE8 AF7 / PA8 AF11. **UART8_TX is on PE1 AF8** (ruled 21:46Z): PJ8 (p99) isn't bonded on LQFP144. PE1 is the board's `YellowLED`, and no case reads it (grepped) |
| **The monitor plants' routing** | `tests/1309/pins.sh` (`pin_lines`: the same steps as monitor-side Python read-modify-writes, so that two buses on one port both keep their pins), `tests/1309/pins-spi1.resc` (`pin_lines spi1`'s lines, for `tests/conditions.resc`) | Each plant that starts SPI1, USART1, USART2, USART6 or I2C1 routes its pins before the start, and again after each `machine Reset`: `conditions` (before the first SPE of each of its 28 sections), `recorded-write`; rcc `cstart`, `lost-alias`, `f3`, `f3mux`; i2c `recorded`, `rccreset`, `mreset`, `nacktime`, `nackpll`, `fields`, `clocklost`, `absentname`, `recnack`; usart `idle`, `rxoff`, `idleframe`, `idlere`, `dmarx`, `recorded`, `brrheld`, `overrun`, `idlekernel` (USART1, then USART2 after its last reset), `hzbyte`, `idlenone`, `idlehse` (both runs), `hzport` (USART6). Nothing in `supply.resc` or `plant_lines`: those reach every plant, and `rcc adc3` reads AHB4ENR exactly |
| **S3a's comment** (a decision inside the 22:46Z ruling) | `spi1.rs`, `rcc.rs`, `i2c.rs`, `usart.rs` | "the supply, then Scale 1, before anything" now reads "before anything but the pins": the pins' call precedes the supply |
| **Mutants: none added** | — | No guard or rule changes; S4b adds the pin query |

### The stop condition (before the full gate)

Under `~/.cache/tvi-architect/suite.lock`. Main `c062135`'s `all` (on a `git archive`, with its own `spike.sh`): 20:57Z–21:54Z, load 9.01, 609 ok. S4a `b176eac`: the 18 mutant rows whose killers are the timing cases, then `all`, then `all` with `spike/1309/probe/patch.py` applied, 22:07Z–23:50Z, load 12.21, 37 GiB available.
- **The timing mutants:** all 18 killed (I246-I248, I257, I258 by i2c `nacktime` and `nackpll`; US16-US21, US32, US34, US35, US51, US62, HZ08 and HZ17 by usart `idle`, `idlere`, `idleframe`, `hzbyte`, `idlenone`, `hzwide` and `idlekernel`).
- **Cases:** 609 ok, 0 FAIL, unprobed and probed. Every check line is byte-identical to main's (`diff` of the sorted `ok` lines: empty), the five Phase 1 gate cases included.
- **Records, case by case** (518 logs a side, on rule, kind, register, value and condition, ruled 21:46Z): **0 differ.** So the early GPIOxEN write draws no PWR or RCC record (the 22:46Z condition).
- **PCs** (their own table, ruled 21:46Z). Each of the 100 shifted records is the same instruction in both ELFs, its shift the bytes inserted before it. The check aligns the two disassemblies (`llvm-objdump-21`, branch targets masked):

| Firmware | Records | Shift |
|---|---|---|
| `spi1.rs` (spike `adv-*`, `modeled`, `recorded`, …) | 17 | +0x9A |
| `rcc.rs` SPI1 paths | 18 | +0x9A |
| `rcc.rs` `usart-*` (USART1 TX) / `usart-lost-en` (USART3 TX) | 1 / 1 | +0x42 / +0x44 |
| `i2c.rs` | 22 / 6 | +0x9C / +0x8C |
| `usart.rs` | 22 | +0x9A |
| `usart.rs` `kernelports` | 10 | +0x116 |
| `pwr.rs` `bothrec` | 3 | +0x44 |

- **The ELF check, every path:** all 147 paths of the five files were built on main and on S4a. 140 are main's instructions plus insertions only. The other 7 also change instructions of the same size. In rcc `gen-hc16` and `gen-s03` and spi1 `forge`, a `movw` holds a moved data address. In spi1 `field`, `generated` and `spray` and usart `kernelports`, the stack frame is 4 bytes larger, so the sp offsets move.
- **The routing, proven** (ruled 21:46Z: equal records alone would pass a dropped GPIO write). In the probed `all`, every start's key is `PINSOK`: spi1 at SPE 41 and at CSTART 4, usart1 44, i2c1 39, usart3 4, usart6 2, and usart2, uart4, uart5, uart7 and uart8 1 each. **There are 0 `PINS` keys** once `f3` and `f3mux` are routed (below). The probe keys `PINS` apart from `PINSOK`, so a start after a `machine Reset` that missed its routing would have logged one.

### Findings

- **The first two placements broke the PC rule.**
  - *Inline routing before each start:* the pilot was green, with `PINSOK` at every start. But rcc `lost-pll`'s refusal moved +0x86 with r0 and r1 swapped, because inlining reallocates the registers after it.
  - *A non-inlined call in the same place:* it clobbers r0-r3, and the compiler held the PWR base in r4 across it. 70 of 147 ELFs were then not main's code plus insertions.
  - *The fix:* only a call with nothing live at it, first in `reset()`, keeps the code after it main's. I stopped the first stop run for this (its 18 timing mutants had all been killed).
- **The control run's 129 pin logs missed three bus-starting plants added since.** S2's i2c `mreset` (found in the pilot) and rcc `f3`/`f3mux` (found in the probed `all`). Both start SPI1 after their PLL2ON refusal, because the monitor goes on after a refusal. All three are routed; `f3` and `f3mux` pass with main's records (re-run on `0bd41ba`). The probed `all` is the proof, not the 129 list.
- **RESULTS §10.2's count:** its "7 i2c" plants were 8 in the control run's list, and its "15 usart" were 14 logs from 13 cases (`idlehse` runs twice). The total of 26 stands.

### Adversarial pass

- **Routing before the supply:** the AHB4ENR, AFR and MODER writes come before PWR_CR3. RCC_AHB4ENR (0x0E0) isn't in the RCC guard's `VosOffsets`, and no record changed, so neither TVI-RCC-VOS nor TVI-PWR-* fires on them.
- **The pins' AF cells:** `WhichSignal` named every routed signal, including UART5's AF14 cells and UART7_RX on PA8 AF11 (TVI-GPIO-MCO is AF0 only). No TVI-GPIO-AF, -PACKAGE or -MCO record was added.
- **`rcc ardupilot`'s AHB4RSTR pulse** (SEQ `0x088`) would reset the ports. That path starts no bus and routes none; the `gen-*` SEQs that start SPI1 don't pulse it.
- **`load`** (a gate case) runs `tests/conditions.resc` with SPI1's guard failing to load. Its count is of `^sysbus … 0x4001` lines, and the routing's lines are `python` RCC and GPIO accesses, which the other, loaded guards pass. Its check line and records are main's.
- **The timing cases:** monitor lines take no virtual time, and the firmware's call comes before anything timed. All 18 timing mutants are killed, as on main.

### Reduction pass

- **Removed:** the first placement's calls inside rcc's `spi1_start` and `usart_start` (never pushed).
- **Kept:** `pins_usart1_tx` beside `pins_usart1`. rcc's USART1 starts are TE only, and routing RX there would route a signal the start doesn't use.
- **Considered, not done:** generating `tests/1309/pins-spi1.resc` from `pin_lines spi1`. The file is static monitor script; its header names its source, and the probed `all` would catch a drift as a `PINS` key. A check that the two stay equal is a backlog item.

## S4b — the pin query at each bus start: TVI-SPI-PINS, TVI-USART-PINS, TVI-I2C-PINS (F2)

### What was built

The rule's shape was ruled 2026-12-04T04:06Z: items 1-8, my leans held, with item 7 made explicit.

| Item | Where | Evidence |
|---|---|---|
| **The pin query** | `GuardedSTM32_GPIOPort.Pins` | It names the bus by its own bus address, never a platform name (RUL-10): RM0433 Rev 9 §2.3 Table 8 p132-135, the addresses as `stm32h753xx.h` gives them in `spike/1100a/data/cmsis-regs.tsv`. That covers SPI1-6, USART1-3 and 6, UART4, 5, 7 and 8, and I2C1-4. A signal "<bus>_<suffix>" (Table 9's spelling) is on a pin when some guarded port's pin carries it now (`WhichSignal`: MODER = 10 with an AFSEL whose cell names it; a cell can name two, "SPI1_SCK/I2S1_CK"). It cites Table 9's pages for each missing signal, and RM0433's MODER and AFRL/AFRH pages |
| **TVI-SPI-PINS** | `GuardedSTM32H7_SPI` | Judged at a transfer: CSTART rising with SPE (p2172; ruled 2026-12-02T08:02Z). SPE alone says nothing. It needs SCK, MISO and MOSI (`COMM` is 0-only), never NSS (`SSOE`'s row) |
| **TVI-USART-PINS** | `GuardedSTM32F7_USART` | Judged at each write after which UE = 1 and the enabled directions have grown (item 1). It needs the new direction's signal only: TX for TE, RX for RE. `HDSEL`, `CTSE`, `RTSE`, `CLKEN`, `SCEN`, `IREN` and `DEM` are 0-only |
| **TVI-I2C-PINS** | `GuardedSTM32F7_I2C` | Judged at PE rising. It needs SCL and SDA (SMBus is 0-only) |
| **All three** (items 4-7) | the three guards | `unmodeled`, after each guard's existing start rules: recorded mode logs both, enforcing gives the first. The condition gives the reason: on silicon a signal on no pin never reaches the device, while the stock model delivers the transfer anyway. **With no guarded GPIO port to ask, or a bus address no bus has, the start refuses** ("no guarded GPIO port to ask", item 7): a pass that judged nothing is the silent default the northstar forbids |
| **The planted firmware** | `rcc.rs` `f2spi`, `f2spixfer`; `usart.rs` `f2usart`; `i2c.rs` `f2i2c` | The audit's F2 inputs, with their pins left unrouted (each path skips S4a's routing call). `f2spi` passes (`CHECK PASS`, SPE alone). `f2spixfer` (a TXDR byte, then CSTART with SPE), `f2usart` and `f2i2c` each refuse by name, at the firmware's PC |
| **The other cases** | rcc `pinsnoport`, `pinsorder`, `pinsorderrec`; usart `pinsre` | `pinsnoport`: `f2spixfer` on the board without its GPIO guards (`NOGPIO=1` in rcc.sh's `run_case`: the restatement's `using` line, the `tviburiGpioX` blocks and the LEDs' and button's restatement onto them; the check's guard list drops `gpioPort*`). It refuses "no guarded GPIO port to ask". `pinsorder`: an unclocked, unrouted transfer gives TVI-SPI-KERNEL alone. `pinsorderrec`: the same gives KERNEL, then PINS. `pinsre`: with TX routed alone, a TE start passes, and RE set under UE refuses for USART1_RX alone |
| **Mutants: 8** | `tests/mutants.tsv` `S4b-01`…`S4b-08` | The cell split, the SPI moment, the SPI rule, the SPI order, the USART rule, the USART's newly-enabled direction, the I2C rule and the no-port branch. Each is killed by its named test |

### The stop condition (before the full gate)

Under `~/.cache/tvi-architect/suite.lock`.

**On `4e796a9`** (03:23Z–05:02Z, load 8.48, 37 GiB available):
- **Mutants:** all seven killed.
- **Cases:** `all` gives 616 ok: main's 609 plus the seven new.
- **Main `8b6cbcb`:** `all` gives 609 ok.
- **Records, case by case:** all 518 of main's logs are identical on rule, kind, register, value and condition, **with 0 PC shifts**: the firmware gained paths, not code in old ones.
- **Check lines:** every one of main's is byte-identical; the seven new lines are the only additions.

**On `81a511d`** (the 04:06Z rulings: the condition's reason, `pinsnoport`, `NOGPIO`, `S4b-08`): the re-run of rcc's harness (82 tests) with usart `f2usart` and `pinsre` and i2c `f2i2c` (05:02Z–05:10Z) gives 89 ok, and all eight mutants killed. Records are identical to main's in the 77 logs both have, with 0 PC shifts. `pinsnoport` failed there: its board kept the timer guards, whose restatement routes onto the GPIO guards (E01, `tviburiGpioA` never declared). With the timers off too, it passes on `ed0ee5c`, and `S4b-08` is killed.

### Findings

- **SPE and CSTART in one write, from SPE = 0, is TVI-SPI-ORDER first:** CSTART is judged on SPE's old value. So the order cases start SPE on a running clock, then lose the clock (the RCC recorded lets PLL1ON clear) before CSTART.
- **The timer restatement needs the GPIO restatement:** `stm32h7-timer-restate.repl` routes TIM1's and TIM8's channels onto `tviburiGpioX`. So a board without the GPIO guards is without the timer guards too (`NOGPIO=1` drops both, and their names from the check's list), and a consumer's subset is the same.
- **A new mutant text can collide with an old one:** `Pins` first read its bus registration as `points.Length != 1`, which is G23's text in the same file (`spike/1309/mutants-once.py`: 1 row not exactly once). It's named `regs` now.
- **For the release notes (item 7, consumer-visible):** a platform that restates any SPI, USART or I2C guard without the GPIO restatement now refuses every transfer, every USART start and every I2C start: TVI-*-PINS, "no guarded GPIO port to ask". **v0.3.0's notes must name it.**

### Backlog

- **The static check of item 7** (a board shipping a bus guard ships the GPIO guards). Tviburi's own board is held by `tests/spike.sh guards`, but a consumer's board isn't in this repo. A check of it needs the release profile or `tviburi-check` to know the consumer's board. That is a release-profile change, so it's listed here, not built (ruled 04:06Z: "or as a FEEDBACK item"). Until then, the run-time refusal names the cause.
- **A GPIO write that takes a running bus's pin away** (item 8), the counterpart of TVI-RCC-CLOCK. Not built.
- **A port whose clock is off** keeps its configuration, and the query reads it, so its pin counts as routed. RM0433 is silent on whether the AF path drives with GPIOxEN = 0. No case reaches it: every routing enables the clock first.

### Adversarial pass

- **Real ArduPilot** at these moments was clean in stage (1) (§5.2: `PINSOK` at CSTART, UE and PE, HSI and HSE). The full gate's enforcing boot runs it with the rule.
- **A start that re-enables:** `usart reinit` (UE with TE and RE already set) passes with no new direction. `i2c resetok` (PE cleared, checked, set again) is judged again at the rise and passes, its pins routed.
- **The routed cases of S4a** all pass unchanged, so every routed start passes the query. `S4b-01` shows the split on "/" is what lets PA5's "SPI1_SCK/I2S1_CK" count.
- **Recorded mode:** `pinsorderrec` records both rules at the one access, as `Refusal.cs`'s contract says.

### Reduction pass

- **Considered, not done:** moving the three `RefusedPins` bodies' shared condition text into `PinAnswer`. Each is about ten lines and differs in its moment and register. A shared builder would add an abstraction to remove a little text.
- **Removed:** nothing; S4b adds a rule.

## S5 — the acknowledged record kind; TVI-SPI-PINS gated on SPE already set (the #92 nit)

### What was built

Ruled 2026-12-06T03:15Z (S5, the nit) and 04:17Z: the baseline is (B), the twin's value at reset, labelled in every record; my five shape leans held.

| Item | Where | Evidence |
|---|---|---|
| **The nit** | `GuardedSTM32H7_SPI` | A transfer is CSTART rising with SPE **already set** (`(cr1 & SPE) != 0`). SPE and CSTART in one write from SPE = 0 is TVI-SPI-ORDER's alone, in recorded mode too. Plant rcc `pinsspe0` (recorded, clocked, unrouted); mutant `S5-01` reverts the gate |
| **The common path** | `model/Refusal.cs` `Records.Acknowledges`, `TakeBaseline`, `Acknowledge`, `AckRow` | Each guard names, at construction, each register holding a `stock-wrong` or acknowledged row (`Records.AckClass`; `inherited` rows, whose text also says "acknowledged by name", take no record), with how its value at reset is taken. `TakeBaseline` reads them when the guard is named (after load) and at each reset. `Acknowledge(fired, …)` runs at the end of each write path: if no rule fired for the access (either mode), each row the write gives a value other than the baseline's is recorded once per (instance, field), at Info, in the guard's seq stream. A reset does not re-arm a field |
| **The record** | `{"tviburi":"acknowledged",…}` | `class` (`stock-wrong` or `acknowledged`), `peripheral`, `register` (a stream's own: `DMA_S3CR`), `field`, `value`, **`reset`** (`twin`, or `0, not read: …`) and **`reset_value`**, `row` (the class text), `behaves_as`, `citation`, `model_version` and the access (offset, value, width, PC, virtual time) |
| **The count** | the end record's `live` | `acknowledged=<n>` after the live items, after "not started" too (a write before the start records) |
| **Seven guards** | SPI, RCC, USART, I2C, DMA, GPIO, timer | Each: one registration loop, `TakeBaseline` in its `Reset`, one `Acknowledge` call per write path, and `AcknowledgedBaselines` for the monitor. ADC, DMAMUX, flash and PWR hold no such row, so they have no trigger; `baselines` fails if one gains a row |
| **No read with side effects** | `tests/1309/baselines.tsv`, `.py`; rcc `baselines` | Every guard's list (85 registers) is held exactly to the table, and each `twin` row cites the guard's copy or the stock register's definition (Renode 1.17.0 source as held at `~/.cache/aet-4202/renode-src`; no hash pins it to the build). **GPIO `LCKR` is taken as 0, unread:** its stock read moves the lock key sequence (`STM32_GPIOPort.cs` L211-224). The write-only and data registers (SPI IFCR, TXDR; USART ICR, TDR; I2C ICR, TXDR; DMA LIFCR, HIFCR; TIM EGR) are 0, unread, as ruled. **A stock read refreshes the stock cache to its provider's value** and has no other side effect: allowed as state-converging (ruled 09:52Z, below). `tests/1309/reach.py` reads, by reflection, where that refresh can move a later write, and the case holds it to four places |
| **`tviburi-check`** | `tools/tviburi-check` | Accepts the kind in the sequence, needs `class`, `field` and `reset`, prints `ACKNOWLEDGED <record>` and `ACKNOWLEDGED-COUNT <peripheral> <n>`, never changes the verdict. A malformed one fails the run. Unit test `an_acknowledged_record_is_counted_and_never_changes_the_verdict` |
| **CI's enforcing boots** | `tests/1301/ci-enforcing.sh`, `tests/1301/acknowledged.tsv` | HSI and HSE are each held through `--expect` to every instance's count (the plant boot is not: its refusal stops it early), and print every acknowledged field |
| **The cases** | rcc `ackonce`, `ackgate`, `baselines`, `pinsspe0` | `ackonce` (enforcing): a field written with the twin's reset value records nothing (SPI CFG1's DSIZE and CRCSIZE, reset 7); TXDMAEN records once against the twin's 0 and never again, not after SPI1RST; SPE, a TXDR byte and IFCR.SUSPC (0, unread) once each; spi1's end counts 4. `ackgate` (recorded): in each of the seven guards, a would-refused write that sets a stock-wrong or acknowledged field records nothing |
| **Mutants: 13, one retired** | `S5-01` … `S5-13`; `G20` retired as equivalent under (B) (ruled 09:52Z) | The nit; the baseline compare, once-per-field and the count (`ackonce`); each guard's gate (`ackgate`, seven); LCKR unread (`baselines`); the modeled run's SPE record dropped (`identity`, S5-13) |

### Measured: the count per boot and peak RSS (P12), both ArduPilot boots, every guard enforcing

`tests/1301/ci-enforcing.sh` on main `f2628dd` and on `6a3ecf1`, twice each (04:27Z–04:35Z):

| Boot | Main peak (KiB) | Branch peak (KiB) | Acknowledged records |
|---|---|---|---|
| HSI (Sentinel-02) | 588,984; 588,308 | 591,040; 591,820 | 316, 316 |
| HSE (Sentinel-03) | 687,644; 688,988 | 689,776; 689,876 | 479, 479 |

- Both are far under the 943,718 KiB stop line; the branch is +1.5 to +3.5 MiB over main.
- The two runs' per-instance counts and field lists are identical, so CI can pin them (`acknowledged.tsv`).
- **Per instance, HSI:** rcc 174, usart1 26, dma1 43, dma2 8, spi1 22, spi2 22, i2c1 10, each GPIO port 1, the rest 0. **HSE:** rcc 183, dma1 60, dma2 43, usart1/3/6 26, usart2 29, spi1 22, spi2 22, timer1 16, i2c1 10, i2c2 5, each GPIO port 1.

### The stop condition (before the full gate)

Under `~/.cache/tvi-architect/suite.lock`, on `31c317a` (main `f2628dd`), 04:39Z–06:42Z; load at start 8.47 / 11.47 / 11.62, 39 GiB available.

- **Mutants:** all 23 named rows killed: `S5-01` … `S5-12`, and the rows whose lines S5 touched (`C18`, `G21`, `TM22`, `LV01`, `M25`, `N14`, `N15`, `N23`, `M33`, `M35`, `C14`).
- **`all`:** 619 ok and 2 FAIL, against main's 617 ok. **Both failures were checks written before the kind existed:** spike.sh `field` held spi1's first refusal to seq 1 (SPI_CFG1.MBR's record is seq 1 now), and `identity` held spi1's records to exactly witness and end (SPE's record sits between). The ruling puts the record in the seq stream, so `79e3364` restates both. `field` now needs the stream without gaps and TVI-SPI-FIELD as the first record after the witness other than an acknowledged one. **`field` is tighter than before** (the whole stream gap-free, and FIELD first after the witness), accepted as restated (ruled 06:51Z). **`identity`** was first restated to set acknowledged records aside, which held less than before; ruled 06:51Z, `366d07e` pins it exactly: kinds `["witness", "acknowledged", "end"]`, the one record `SPI_CR1.SPE`, value 1, reset `twin` 0, every record carrying the release hash. New mutant `S5-13-spiAckDropped` (SPI's 32-bit write passes `true` as the gate) drops that record. On `366d07e` (06:51Z–06:53Z): `unit field stable identity` all ok; `S5-13` killed by `identity`, and `U07-sourcesInManifest` (the only other row naming `identity`) killed by the release-hash check.
- **Refusal and would-refuse records identical to main's in all 526 of main's logs** (rule, kind, register, value, condition; `seq` is not compared, and it moves now), **with 0 PC shifts**. The only logs that differ are the four new cases'.
- **Check lines:** 615 of main's 617 are byte-identical and pass on `31c317a`; the two restated ones have the same text, FAIL there and pass on `79e3364`. The four new lines (`pinsspe0`, `ackonce`, `ackgate`, `baselines`) are the only additions.
- **The stop evidence spans two commits.** `all`, the mutants and ci-enforcing ran on `31c317a`; `366d07e` changes two check expressions in `tests/spike.sh` and adds `S5-13`, with no model code, and `unit field stable identity`, `U07` and `S5-13` ran on it. The full gate runs on the final head.
- **ci-enforcing on the release built from `31c317a`** (`sha256:51574ffe…`): ENFORCING PASS. HSI 316 and HSE 479 acknowledged fields, each instance's count equal to `acknowledged.tsv`'s (measured on `6a3ecf1`), and the plant boot still REFUSED.

### The first full gate, G20, and the stock cache (ruled 2026-12-06T09:52Z)

**The gate on `2e54a3b` failed** (06:54Z–09:32Z). Every job passed except the shard's mutants, where `G20-staleRefresh` (test `gpio-resetwrite`) survived.

**Why G20 survived.**
- **What G20 removes.** It deletes the GPIO guard's `base.ReadDoubleWord(b)` before a MODER, OSPEEDR or PUPDR write. That read refreshes the stock register's cache. The stock reset leaves the cache at 0 while the port holds silicon's reset values, so without the refresh a write of 00 is dropped.
- **MODER and PUPDR are refreshed anyway.** `Selection()`, the next line, reads both on every write, so the kill rested on OSPEEDR alone.
- **S5 refreshes OSPEEDR first.** S5's baseline reads OSPEEDR (`twin`) at naming and at each reset.

**The finding underneath.**
- Every stock read refreshes the cache. `PeripheralRegister.ReadInner` (L542-547) sets `UnderlyingValue` from each field's value provider, and `WriteInner` (L590 on) decides "changed" by comparing with it.
- So the stop post's "no reads with side effects" was not met as stated.
- **Ruled:** allowed as a **state-converging** read, on three conditions. All three are done.

**1. RCC `CR.HSIDIVF`, the one real reach: shown inert.**
- HSIDIVF is writable, and its provider always gives 1. The stock reset (`Define(this, 0x01)`) leaves it cached as 0. CR's change callback is `PropagateClock()` (STM32H7_RCC.cs L136, L158, L204).
- **New rcc case `hsidivf`.** It writes `RCC_CR` = 0x00000001 (bit 5 = 0) before any CR read. The readout (`tests/1309/clocks.py`) reads, by reflection, every registered peripheral's frequency and the SysTick's. It reads no RCC register.
- **On main `f2628dd` and on the branch, all 122 lines are identical** (09:59Z, under the lock). They show the write propagating on both: TIM1-17 from 250 MHz to 64 MHz, LPTIM2-5 from 32 to 64 MHz, ETH1MAC from 50 to 64 MHz. The lines are held in `tests/1309/hsidivf.expected`.
- **Why, by construction:** the RCC guard reads CR before every CR write reaches the stock model, on main too. `Refused` evaluates `RefusedPllReference`, whose `KeptCr` reads CR, before `Pass`.

**2. G20: no path kills it, so it is retired as equivalent under (B).** The search:
- **Machine reset.** It calls the guard's `Reset`, which calls `TakeBaseline`.
- **RCC `AHB4RSTR` GPIOxRST** (the candidate).
  - It calls `ResetRegisteredPeripheral` (STM32H7_RCC.cs L1377-1383), which calls `Reset()` on the registered peripheral. That peripheral is the guard: `stm32h7-gpio-restate.repl` registers `tviburiGpioA` at `GPIOA`. So `TakeBaseline` runs.
  - Measured in a scratch snapshot (10:00Z), with a GPIOARST pulse, then OSPEEDR A written 0:
    - it passes unmutated, and with G20;
    - with G20 and the guard's `TakeBaseline` removed, both it and `resetwrite` fail.
  - The baseline's read is the only refresh on either path.
- **Construction.** The stock constructor's `Reset()` (STM32_GPIOPort.cs L77) runs before the guard's records exist. The baseline at naming refreshes the cache before any access.
- **Writers of the port's speeds.** Only `Reset` (L93) and OSPEEDR's change callback (L188).
- **A locked pin.**
  - The stock model ignores the change (`GuardPinAction`, L147-155), so the cache holds the written value.
  - Only a reset releases the lock: an armed LCKR ignores writes, and reading it keeps it armed (L215-222, L254-256). Both resets are covered above.
- **What stays.** The guard's refresh line stays, labelled `belt-and-suspenders:`. **Restore G20 with (A): an RM0433 table reads nothing at reset.**
- The retired row, verbatim (its old text now follows the new comment, which the text does not include):
  `G20-staleRefresh	model/GuardedSTM32_GPIOPort.cs	base.ReadDoubleWord(b);\n            }\n            var before = Selection();	}\n            var before = Selection();	gpio-resetwrite`

**3. The wording, and the reach in the test.**
- `baselines.tsv` and `Refusal.cs` now say "a stock read refreshes the stock cache to its provider's value", besides "no other side effect".
- **`tests/1309/reach.py`**, run in the `baselines` case, reads each listed register's stock definition by reflection. It reports one of two things:
  - **READFX:** a read effect of its own (read or before-read callbacks, ReadToClear or ReadToSet fields);
  - **REACH:** a writable field with a provider, under a field or register change callback, or with a write mode that compares with the cache.
- **`baselines.py` asserts:**
  - the probe covers every listed register, as the guard reports it;
  - no read register has a READFX;
  - the read registers with a REACH are **exactly** GPIO OSPEEDR, SPI CR1 (IOLOCK), TIM SR (UIF and CC1IF-CC4IF, W0C) and RCC CR (HSIDIVF);
  - I2C ISR is probed, its reach (TXE, TXIS) is found, and it stays off the list.
- Seven tampered consoles each fail with the right message.
- **The other three places are inert by construction:**
  - GPIO's guard refreshes before every such write;
  - IOLOCK's provider and cache are both at reset when read;
  - TIM SR's work is in write callbacks, which run at every write.

### Findings

- **GPIO `LCKR`'s stock read is not side-effect-free** (`STM32_GPIOPort.cs` L211-224: Step2 to Armed, else Idle), so its baseline is 0, unread, and the table says why. Its rows allow 0 only, so it never records today.
- **A monitor-only run never starts the machine**, so every end said "not started". The count is appended there too, since writes before the start record.
- **Four mutant rows were re-texted, the mutation unchanged:** `C18` (the RCC write's `fired` is now named), `G21` and `TM22` (recorded mode's rules each `fired |= …`), `LV01` (the end's `live` is `items`). The others whose lines S5 touched (`M25`, `N14`, `N15`, `N23`, `M33`, `M35`, `C14`) match their original text again: the SPI's copies are served by one `Served(offset, value)` that the baseline reads too.
- **A narrow write is compared as the register it leaves** (the merged word). A field outside the written bytes differs from its baseline only if a would-refused write or the stock model changed it; a lanes mask for that could not be observed, so it was dropped.
- **The baseline is the twin's, not silicon's.** Where the stock reset differs from RM0433's, the first write recorded can move by one write. Said once, in `Refusal.cs`'s header and `tviburi-check`'s.

### For the v0.3.0 notes (consumer-visible)

- **A new record kind, `acknowledged`.** A `tviburi-check` older than this one fails any v0.3.0 log (an unknown kind fails the check).
- **A refusal's `seq` moves, and a run's records are no longer only witness, refusals and end:** acknowledged records share the seq stream. A consumer check that pins a `seq` or an exact record list breaks as this repository's own two did (`field`, `identity`).
- **Every end record's `live` gains `acknowledged=<n>`.** A reader of the other items is unaffected; `--expect` can hold a run to it.
- **The baseline is the twin's reset, not silicon's** (`reset` names it in each record).

### Backlog

- **(A), the upgrade path:** a held, page-cited RM0433 reset table for the ~85 registers. It replaces (B) when it exists, and the `reset` label then says `rm0433`. It reads nothing at reset, so it also restores `G20-staleRefresh` (row above) and makes the guard's refresh line live again.
- **The README is protected:** the sentence it needs, for the architect to place: "An `acknowledged` record compares a field with the twin's value at reset, not silicon's; where the stock model's reset differs from RM0433's, the first write recorded can move by one."
- **The baseline's stock reads also run for SPI's copied registers** (CFG1, CFG2, IER: the value is discarded). Each is a read with no provider; not worth a second path.

### Adversarial pass

- **A refused write spends no field's one record:** `ackgate` covers every guard in recorded mode, where the write goes on; in enforcing mode a refused write returns before the call. A write a guard passes with a changed value (DMA's `RefusedEnabled` keeps a running stream's fields) is compared as the register it leaves.
- **A reset before a field's first write:** the baseline is re-taken at the guard's `Reset` (machine reset, or the RCC's `xxRST` for SPI, USART and I2C), after its copies are reset, so it reads reset state. `ackonce` resets SPI1 between two TXDMAEN writes: one record.
- **Before the machine starts:** monitor writes record (`ackonce`), and the end counts them after "not started".
- **A load failure** refuses every access, so nothing records; its baseline reads are harmless.
- **The cost of a write:** one dictionary lookup, and none once a register's rows are all recorded (`Left`). The peak moved +1.5 to +3.5 MiB on ArduPilot.
- **Not covered:** a write from a platform's `init` block before the guard is named would compare with a baseline of 0 and could record before the witness (as a refusal there would). The board has no such block.

### Reduction pass

- **Removed in the pass:** the narrow-write lanes mask (unobservable, so its mutant could not be killed); USART's RQR exclusion (RQR holds no such row); SPI's separate baseline reader (one `Served` serves the read and the baseline); seven `if(!fired)` blocks (the gate is the call's first argument, one line its mutant can name).
- **Considered, not done:** one registration helper in `Records` taking each guard's rows. The guards' `Row` types are private and distinct, so it would need an interface on eleven classes to save a three-line loop in seven.

## S6a — the ledger's moving rows: group A computed, B judged on change, C, D and E narrowed (F5–F7, Q4)

### What was built

Ruled 2026-12-02T11:57Z (Q4: A computed, B judged only on change, C and E narrow, D refuses), 2026-12-06T14:59Z and 15:41Z (the three open shapes: `computed` a key; changed-only on audited rows; the release check's exemptions pinned), 16:46Z (group E's table, the B case).

| Item | Where | Evidence |
|---|---|---|
| **Changed-only (B; (ii))** | `model/Refusal.cs` `Records.Unchanged`; the field checks of RCC, SPI, timer, DMA, USART and I2C | An audited row (`stock-wrong`, `acknowledged`) judges a field only when the write changes it, against the register's value as S5's vetted baseline reads it (or 0 for a register taken as 0), and only for a value the row doesn't allow. No register is read that `baselines.tsv` doesn't list. Tag, reserved, read-only and `inherited-unaudited` rows judge every value, as before. The GPIO guard doesn't ask: its narrowed audited rows are LCKR's, taken as 0 |
| **`computed` (A; (i))** | the RCC table's 23 rows, an 11th `R(...)` argument; `tools/tviburi-release` | Each names the rules that judge its value (`TVI-RCC-PLL-RANGE`, `-VOS`, `-SW`, `-PLL-REF`, `-CLOCK`, `-KERNEL`), or the guard on the peripheral it enables (`TIM8EN`: `GuardedSTM32_Timer`). The release checks each name is a rule literal of the guard's file or a guard of the class map, and writes a `computed` key. The state is kept; nothing runs differently |
| **The narrowing (B, C, D, E)** | the generators: `tests/1300/allowlist.py` (RCC), `tests/1302/fields.py` (timer), `1305` (USART), `1306` (I2C); SPI's table by hand | Each regenerates byte for byte. B 7, C 4, D 28, E 15 (of 20: DMA `MSIZE`, `PSIZE`, `PINC`, I2C `STOPIE` and USART `TCIE` were re-read instead, ruled 16:46Z) |
| **The release check ((iii))** | `tools/tviburi-release` `check_read_sets` | Refuses an audited row allowing a value its "read for" set lacks, unless `computed`, and a read value wider than its field. Pins the 3 "read for every value" rows by name and the 231 with no read set by count. On main's tree it names exactly `spike/1309/rows.py`'s 82 rows (by name, diffed); on the branch, 0 |
| **The sweeps (clause 6)** | `fields.resc` (RCC), `tviburi-release cases` | RCC: 351 → 382 cases. A B row's bad value is its reset value, so its case writes the allowed 1 first; RMVF is left out (it reads 0, so its 0 is never a change). The generated sweeps never try an audited row's 0 from reset (unchanged); a write-only field whose only disallowed value is 0 (`TIMx_EGR.UG`, `USART_ICR.TCBGTCF`, `SPI_IFCR.EOTC`) gets a `.unchanged` pass case. USART's pin 394 → 398 |
| **The release fixtures** | `adv-release`: `rel-wider`, `rel-computed`, `rel-readfor`, `rel-fit` | Each refuses by name |
| **The cases** | dma and i2c `recordedsame` | Recorded, a disallowed value written, again unchanged, back, and again: a would-refuse at each change only |
| **Mutants: 13** | `S6a-01` … `S6a-13` | Each guard's `Unchanged` call (six: the clause-6 sweeps for RCC, SPI, timer, USART; `recordedsame` for DMA, I2C); its mask (`usart-fields`); the release check, the computed names, the no-read-set pin and the fit (`adv-release`); the computed exemption (`unit`); the sweep's audited 0 (`timer-fields`). All killed, with the five re-texted rows; `US02` (existing) killed again by `disable`, recorded (20:47Z) |

### The stop, and what was ruled (16:46Z)

Measured: `all` on `9b48fcf` against `036dd154` (531 logs a side). Refusal records moved in exactly §10.2's 29 group E cases and rcc `ardupilot`; nothing else moved, recorded-mode repeats included. Both CI ArduPilot boots unchanged (316, 479).

- **Re-read on probe evidence** (the principle: a read set grows only on a probe that checks the behaviour):
  - DMA `MSIZE`, `PSIZE` for 0x2 (word), `PINC` for 0x1: dma `axi` (4 words copied, all 4 destination words checked in order) and `msize16` (4 half-words: the first 2 destination words the source's, the next 2 untouched). Both cases were strengthened to read every destination word first. p646, p648, p663.
  - I2C `STOPIE`, USART `TCIE` for 0x1: `nackirq` and `idle` now observe the line both ways (the enable at 0 added: NACKCF drops it with STOPF set; TCIE = 0 drops it with TC set). The twin was right both ways, so both widened, by TCIE's A-row argument.
- **Re-planted:** `conditions` IER = 0x40 (OVRIE alone); rcc `reset` PSC = 63; usart `psoff`, `same` with PCE alone (PS stays narrowed: stock-wrong). `disable` was too, until the gate (below).
- **Recorded:** timer `cce0` (CC1IE = 1 is its subject): its one would-refuse, TVI-TIM-FIELD at DIER, then no pulse.
- **rcc `ardupilot` (B):** `firmware/rcc.rs` SEQ was measured in 1300 §1.1 on a twin whose AHB2ENR read SRAM1–3EN back as 0, so ArduPilot's read-modify-write cleared SRAM1EN. Today's HSI boot, logged (`spike/1309/aplog.sh`, log sha256 `2eae2e3c…`, `spike/1309/data/aplog-ahb2enr.txt`), writes 0x20000000, 0x60000000, 0xE0000000, 0xE0000040: exactly the cumulative list. SEQ's AHB2ENR values are those now, and its comment says why.

### The gate's stop, and what was ruled (20:47Z)

- **The gate on `7bd4c76` passed every job but one mutant:** `US02-disableAsOff`, which drops "a CR1 write that clears UE is judged as with UE = 0", survived `disable` with PCE alone, and all 55 usart cases. The sdStop write then changes only PCE and FIFOEN, both in the acknowledged re-init pattern, so it passes with or without the clause; on main PS = 1 killed it.
- **Ruled (a), as `cce0`:** `disable` runs usart1 recorded with main's PCE|PS. PS = 1 is its one would-refuse (TVI-USART-FIELD at `USART_CR1.PS`); the sdStop write records no TVI-USART-UE; CR1 reads 0. US02 adds `{"rule":"TVI-USART-UE",…,"bit":"PS (bit 9) changed with UE = 1","condition":"USART_CR1 written with UE = 1, changing PS 1 -> 0: …"}` and dies. (b), retiring US02 as equivalent, was declined: a mutant is retired only when no case in any mode can show the clause.

### Findings

- **`I2C_ICR.Res2_1`'s text said "read for 0x0,0x1,0x2,0x4":** register values (0x4 doesn't fit the 2-bit field). Corrected to the field's 0x0,0x1,0x2 (ICR = 0x2, 0x4, 0x40 leave it 1, 2, 0); accepted 15:41Z. `rel-fit` holds it.
- **Five tables are generated** (RCC, timer, DMA, USART, I2C), each with a byte-for-byte check: a row's narrowing goes through its generator, never the model. SPI's is the one hand table.
- **Today's ArduPilot RCC sequence differs from SEQ in two more places** than AHB2ENR: RCC_D1CFGR 0x8003 is now 0x8108003, and RCC_BDCR (0x70) is written 0x0 and 0x8000. Not re-planted (the ruling names AHB2ENR); a backlog line.
- **Five mutant rows were re-texted, the mutation unchanged** (each field check's condition gained the `Unchanged` term): `N02`, `C12`, `TM19`, `DM17`, `US07`.
- **The narrowing's consequence: with PS at {0}, CR1's UE clause shows only in recorded mode.** Every other protected CR1 field outside the re-init pattern (M1, DEAT, DEDT, OVER8, WAKE) is `Zero`, so in an enforcing run no write that clears UE can change a field the clause judges: there, the clause changes only which rule names a refusal. The check that would have caught it before the gate: run every mutant naming a case a ruling re-plants.
- **The `computed` names are my reading** of which rules judge each value: DIVN by the VCO range, the prescalers and DIVP1 by VOS, the other dividers by the kernel-clock query (`KERNEL`, `CLOCK`), SW and the oscillators by SW and PLL-REF. The release checks they exist, not that they judge.

### For the v0.3.0 notes (consumer-visible)

- **A firmware that passed can now refuse** (minor bump, RUL-09 (e)): an unaudited block enabled (group D: TIM3/4/6/7/12–17, HRTIM, ETH, USB ULPI, CRYPT, HASH, DCMI, DAC, CRC, HSEM, BKPRAM, COMP12, VREF, FMCRST, SYSCFGRST, LSION), and the narrowed group E values (SPI CR2.TSIZE outside 0, 2, 4, 7; SPI IER EOTIE, RXPIE, TXPIE; TIMx_DIER CC1–4IE, TIE, UIE; TIMx_PSC outside 0, 63, 199; USART CR1.PS, TXFNFIE; CR2.STOP 01 or 11; I2C CR2.NBYTES outside 0–3, 6), each `TVI-<GUARD>-FIELD`, unmodeled.
- **An audited field written unchanged is not judged**, so a recorded run's repeated would-refused write records once per change, not per write.
- **The ledger's field rows may carry `computed`** (the rules that judge the value). A reader that rejects unknown keys must take it.

### Backlog

- **159 audited rows allow any value and name no read set** (of 231 with none): RCC 51, timer 33, DMA 29, flash 23, SPI 13, USART 9, I2C 1. They pass with no narrowing: the honest gap, until each is read.
- **The no-read-set pin is a count:** a row that loses its phrase while another gains one passes. Pinning the 231 by name would close it.
- **A later narrowing can do the same to other clauses.** Any rule whose precondition is a field's non-reset value (USART's UE clauses on CR2 and CR3, DMA's EN protection, SPI's IOLOCK, the timer's LOCK levels) loses its enforcing case when a narrowing takes that value's last allowed setting, and its mutant then survives only if no recorded case covers it. Each narrowing should name the clauses that read the field, and their cases; a release check could list them. No work now.
- **rcc `ardupilot`'s SEQ** is still 1300's elsewhere (D1CFGR, BDCR, above): re-measure it whole from `aplog.sh`.

### Adversarial pass

- **Can changed-only hide a first write of a disallowed value?** Only if the register already holds it: a stock reset value the row disallows (the write then changes nothing, as RUL-18 already treats a write silicon ignores), a value hardware set (a read-modify-write writing it back), or a recorded run's passed write. Each is a write that changes nothing.
- **A new read at write time?** `Unchanged` reads only through S5's vetted baselines, and only for a value the row disallows. No audited row at the four reach registers (GPIO OSPEEDR, SPI CR1, TIM SR, RCC CR) allows less than any value, so no refresh lands before a write there.
- **Write-only and write-one-to-clear fields:** a 0 there acts on nothing, and changed-only never judges it (`.unchanged` cases; RMVF, which reads 0, left out of RCC's sweep with its reason).
- **A whole-register write that leaves an audited field unchanged and changes another** is judged per field (the mask; `S6a-07`, killed by USART's ICR case).
- **Both ArduPilot boots** pass with every narrowing (ENFORCING PASS, counts 316 and 479), and the rcc `ardupilot` replay passes on today's AHB2ENR values.
- **Not covered:** the `computed` names are checked to exist, not to judge; and the release check reads the "read for" text, so a row listing register values that happen to fit the field would pass it (Res2_1's did not fit).

### Reduction pass

- **Removed in the pass:** GPIO's `Unchanged` call (unreachable: its narrowed audited rows are LCKR's, taken as 0); the DMA generator's narrowing table (the rows were re-read instead); the scratch narrowing script (never committed: each table's generator carries its rows).
- **Considered, not done:** one field-check helper for the six guards (their `Row` types and loops differ, as S5 found for registration); pinning the 231 no-read-set rows by name (backlog).

## The budget pin: background GC off in the budget's boots (between S6a and S6b; ruled 2026-12-07T00:13Z and 01:07Z)

### What happened, and the cause

- **#95's `budget` was red twice on a Xeon 6975P-C**, on `spread` alone, both sides bimodal. The medians on the re-run were −0.2 MiB.
- **The cause, measured on Furnace:** .NET's background (concurrent) gen2 GC.
  - Renode is .NET 8.0.12, self-contained in the tools image, workstation GC.
  - Whether a background gen2 overlaps the peak sample puts a boot in one of two RssAnon bands about 48 MB apart. RssFile stays flat, and AnonHugePages is 0, so THP is ruled out.
  - **Reproduced** with `DOTNET_GCgen0size=0x1000000`: 3 of 3 runs bimodal, spreads 45–59 MB.
  - **Gone** with `DOTNET_gcConcurrent=0`: 20 of 20 boots tight. Pinned, every boot runs the identical GC sequence.
  - The GC indices at boot end: every high-band boot ran a background gen2 near collection #40.
  - JIT tiering off also removed it. It was rejected as a fix: it moves the timing, not the cause.
- **Not shown: that the runner's L3 causes it.**
  - .NET's default gen0 budget is L3 × 4/5 × 5/8: Furnace measures 15 MiB per gen0 GC against its 30 MiB L3.
  - A 6975P-C's 240 MiB was unimodal on Furnace.
  - CI's spread failures by runner: 6975P-C 23 of 29, Xeon 8573C 2 of 8, EPYC 1 of 33. That is a correlation only.
- **Where:**
  - the measurement: `/scratch/forge/tvi-1309/gcexp` (`log.txt`, `log3.txt`, `log4.txt`);
  - the CI history: `/scratch/forge/tvi-1309/cihist/table.txt`.

### What changed

- **`tests/1301/ci-memory.sh`** gives its boots `DOTNET_gcConcurrent=0`, both sides alike. `tests/1301/replay-1301.sh` forwards it through `env -i` only when it is set.
- **The replay prints, from inside Renode after the boot, the GC mode it runs and the variable it was given** (`TVIBURI-GC …`).
  - The budget fails `pinned` if a boot that ended did not run blocking GC.
  - `ci-enforcing.sh` plants the variable in its own environment and asserts that each enforcing boot's Renode runs concurrent GC with the variable unset. The consumer's GC is unchanged there.
- **`budget-tests` still refuses the planted 256 MiB under the pin:** +213.9 MiB on Furnace, inside 128–512.
- **`runs.tsv` carries each boot's VmHWM beside its peak** (`vmhwm_kib`, ruled 2026-12-07T02:41Z). The judge reads columns by name and ignores it: it's a column, not a filter. A peak well under VmHWM marks a sample the sampler missed. A peak equal to it means the boot's RSS really was that.

### Backlog: the residual under the pin (ruled 2026-12-07T02:07Z, 02:41Z and 03:51Z)

- **3 of 100 uninstrumented pinned boots on Furnace were outliers:**
  - one 44 MB high: branch boot 4 of a budget run, 836,648 KiB against 792–803 MB;
  - one 130 MB low: a plant boot, 876,796 KiB against 1,007–1,012 MB;
  - one 55 MB low: main's boot 1 of the budget run on `279b358` (02:42Z–02:45Z, start load 6.38), 738,056 KiB against 791–802 MB. It was that run's first and fastest boot (11.3 s against 13.6–14.3 s), with RssAnon 648,416 KiB. The run refused `spread` (63,624 KiB), with medians 0.5 MiB apart and every boot reporting blocking GC.
- **All three are real RSS:** VmHWM equals the peak in each. None of those runs had a GC trace.
- **0 of 40 instrumented boots were outliers.** That round put a Python sampler thread inside Renode, reading every 50 ms. It ran 4 runs at 1-minute loads of 8.6–15.9 at the peaks, which spans the outlier run's load.
  - Under the pin, every boot peaks in the load phase, at virtual time 0, within about 0.1 s of full-blocking GC #7, about 4.5 s in.
  - Load was not shown as the cause: boots at 13–16 sit in the same band as boots at 8–9.
- **Caveat:** the sampler thread allocates inside the process, so it may perturb what it measures. 0 of 40 at a 3-in-100 rate has p ≈ 0.3.
- **Low load does not prevent it:** the third outlier's run started at the lowest load of any run.
- **Ruled 03:51Z:** the pin lands anyway, as a strict improvement on `main`'s gate; the residual stays open. A judge change was declined.
- **First candidate when this project's turn comes back (ruled):** a sampler reading from outside the process, over about 100–150 boots.
- **What the next outlier will carry:** VmHWM and `TVIBURI-GC` on every row. A spread refusal under the pin remains a stop with its numbers.
- **Evidence:**
  - `/scratch/forge/tvi-1309/residual/` (each boot's `gctrace.tsv` and `2-accept.peak-at.txt`);
  - the outlier runs: `/scratch/forge/tvi-1309/pin-gate/scr/memory.aSdWoV`, `memory.abER75`, `memory.V1GpJ6`.

### For the steering documents (architecture; the architect carries it)

- **The budget compares both trees under blocking GC (background GC off). Its absolute peaks are not the consumer's.** On Furnace, peaks rise about 200 MB under the pin.
- **Its known limit:** a branch whose extra allocation crosses a blocking gen2 trigger steps in all of its own boots. That step is deterministic, a real difference, and meant to be caught.

## Rulings quoted (2026-12-20)

Added by the handover sweep (2026-12-20). Each citation above that names a ruling only by its time or by the bus is quoted here from the architect's message, verbatim; "…" marks a cut. Section and finding names are where the citation sits.

**Header**, Stage (1), "the rest ruled at 11:57Z (Q1–Q6, staging S1 → S8, and their conditions)"; **S2**, What was built, "TVI-RCC-PLL-RANGE (ruled Q2)"; **S3a**, What was built, "(ruled Q6; stage (1) `prelude.py`, made a shared file)"; **S3b**, What was built, "PWR on the board (ruled Q6)" and "`flash-vos3` re-planted (ruled Q6)"; **S3b**, The stop condition, "the ruled re-plant"; **S6a**, What was built, "Ruled 2026-12-02T11:57Z (Q4: A computed, B judged only on change, C and E narrow, D refuses)".

> - **Q1, the remaining pin moments: your lean is accepted.**
>   - USART is judged at UE, for each enabled direction (TE, RE). I²C is judged at PE.
>   - Both are clean on ArduPilot, by the same reasoning as SPI: judge where the peripheral first drives the line.
>   - **P10, clock before pins: accepted**, so one start gives one record.
>   - Kind `unmodeled` where the manual is silent. Cite RM0433 Rev 9 by page for each moment.
> - **Q2, PLL: `unmodeled` at `PLLxON` out of range is accepted, and so are your seven re-plants.**
>   - `i2c nackclock`, `usart hzrge`, `hzvcoh`, `idlenorule` and `idlenone` are re-planted by an unknowable value, on `hzdivr`'s path.
>   - `rcc oscclear` is re-planted with PLL2 in range.
>   - `gen-hc16` becomes the PLL rule's own case, labelled as a planted board mismatch, not a finding about real firmware.
>   - **Condition:** each re-plant keeps its subject and still asserts its own rule. S2's PR body lists each case's records before and after.
>   - `hzdivr`, `hzcfgon` and `hzpllon` stay as they are. Seven cases change, not 8–10, and that's noted.
> - **Q3, the record kind: `acknowledged`, once per (instance, field), at the first write whose value differs from the reset value.**
>   - **Condition, memory:** S5 measures the definition: count per boot, and **peak RSS on both ArduPilot boots with the guards enforcing** (P12).
>   - Aethelgard's consumer cap is 1 GiB, and its CI acceptance line is **943,718 KiB**. The held-pipe medians are ~732,000 KiB.
>   - If either boot's peak rises past 943,718 KiB, **stop** before S5's PR. Don't shrink the record to fit.
>   - If the reset-value definition isn't measurable as written, stop with what is.
> - **Q4, narrowing: your lean is accepted.**
>   - Group A becomes `computed`: judged by the formula rule, never narrowed. So Sentinel-03 isn't refused.
>   - Group B judges only a changed field. Groups C and E narrow. Group D refuses `unmodeled` when an unaudited block is turned on.
>   - **Group E's 29 cases:** S6a brings them as a table: case, records before and after, and a proposed re-plant that keeps each case's subject. I'll rule that table then. No case changes silently.
> - **Q5, bench: your lean is accepted.**
>   - Each guard declares its predicted-fault rules in its own table, and the release check compares that table with `model/bench-checks.tsv`.
>   - The result format: rule, board, date, firmware sha256, read-back, verdict.
>   - **Condition: the check refuses a rule with no row, never a row with no result.**
>     - A row may be `unrun`.
>     - v0.3.0's notes list every `unrun` row, B1–B4 among them, as waiting on a Nucleo with SWD. That hardware is Scotty's to supply.
>     - The release does not wait on it.
> - **Q6, PWR: on the board, with the firmware fixed (S3a, S3b). No witness field.**
>   - `nopwr`, `notjudged`, `addr`, `vosunknown` and `vosunknownlow` keep their own platforms.
>   - `vos3` and `over225` are re-planted with the CPU within VOS3's 200 MHz, so the flash rule is still their subject.
>   - **Condition, the five Phase 1 gate cases** (`fields`, `flash-fields`, `timer-fields`, `usart-fields`, `load`): S3b's PR shows that their assertions are byte-identical before and after (`git diff` of their check lines empty). Only the harness prelude is added.
> - **Staging S1 → S8, as proposed:** S1 first, S3a before S3b, S4a before S4b, S5 before S6, S7 anywhere.
>   - Each stage is green alone, gets its own PR, merges main before its gate, and takes the full-suite lock with `flock -o`, the house rule.
>   - **A stage whose verdict changes go past what a ruling names stops,** as you wrote.
>   - **S3a's "no verdict changes" is inferred.** If its gate shows any, stop.
> - **Release:** v0.3.0 after S8, by `RUL-09` (e) and (f). The PWR prelude and pin routing are consumer-must-change, so it's a minor bump.
>   - **The release order is (f).** (e) is the version rule.
>
> — architect, 2026-12-02T11:57Z

Later rulings amend parts of this one: Q2's re-plant wording at 2026-12-02T19:27Z (next entry), Q6's over225 re-plant at 2026-12-03T12:10Z (a), and Q3's reset value at 2026-12-06T04:17Z ((B), the twin's). The release lines (v0.3.0 after S8) are included: the work order's (3) still says v0.1.2.

**S2**, What was built, "`Running` unchanged (ruled 19:27Z)"; **S2**, RESULTS §10.2, S2's row amended, "(the staging doc is the architect's, so the amendment lives here)", "~~`Running` using the same range~~ is dropped (ruled 19:27Z)" and "five recorded-mode re-plants (ruled 19:27Z)".

> - **Dropping "Running uses the same range": accepted.**
>   - Making an out-of-range PLL "not running" would claim silicon stops, and nobody has measured that (`RUL-18`).
>   - Your argument that a PLL already on can't leave its range holds: TVI-RCC-PLL's refusals, the stock model's HSIDIV revert (p385), and the fixed HSE and CSI.
>   - So the rule fires at the PLLxON 0→1 edge only, after TVI-RCC-PLL-REF. Put that reasoning in S2's PR body, and amend RESULTS §10.2's S2 row in your FEEDBACK. The staging doc isn't mine to edit for you.
> …
> - **The re-plant: (a), recorded mode for those five, amending my 11:57Z wording.** It keeps each case's subject and its mutant killers, and it puts each range branch through both rules. That's better than what I ruled. Conditions:
>   - Recorded mode is **test-only**, through the **same platform sed hzpllon already uses**. No new mode, and nothing that ships in the overlay changes because of it.
>   - Each of the five still asserts its own rule **word for word** as today (TVI-USART-IDLE ×1, ×4 for idlenone; TVI-I2C-NACK), **plus** one would-refuse row, TVI-RCC-PLL-RANGE, with its range text (RGE, VCOH or VCO).
>   - The before/after table in the PR body shows both rows per case.
>   - HZ01-rge, HZ02-vcoh and I259-kernelHzVcoRange must still be killed, and the PR names which case kills each.
>
> — architect, 2026-12-02T19:27Z

idlenone's three PLL-RANGE would-refuses, rather than one, were accepted at 2026-12-03T02:07Z; S2's Adversarial pass states it.

**S2**, Findings, "its plant has been replaced (#87, ruled 20:22Z …)".

> - **On today's CI runners, the boot-to-boot noise is larger than the 64 MiB signal.** The test can't be trusted there as written, and it blocks every Tviburi PR, not just #86.
> - **Pause S2's measurement and fix the test first**, as its own small PR against main (`wo/tvi-1309-budgetplant`). Rules:
>   - **Never skip, disable, loosen past meaning, or mark the test allowed-to-fail.** The plant must still be caught by `budget`, by a margin above the runner's noise.
> …
>   - **Stop and post if the fix touches the budget judge itself** (`tools/tviburi-budget`) rather than only the test's plant and expectations. The judge guards real PRs, so changing it is a ruling.
>
> — architect, 2026-12-02T20:22Z

**S2**, Findings, "its plant has been replaced (#87, ruled … and 20:27Z; the judge is untouched)".

> - **(A), an unmanaged plant (`AllocHGlobal`, every page written, a static pointer, renamed): accepted.** It removes the GC-absorbs-the-plant mode.
> - **(B), 256 MiB: accepted.** It's more than 2× the worst measured noise (105 MiB), and stays under the 1.5 GiB ceiling, worst case 1,434,768 KiB. State that arithmetic in the PR.
> - **(C), difference > 128 MiB and ≤ 512 MiB; refusals must include `budget`, and may include `spread`, and nothing else: accepted (your lean).**
>   - The test's subject is that `budget` catches a real increase. `spread` is its own rule with its own unit tests.
>   - Assert it as a set: `{budget}` or `{budget, spread}`, exactly. Anything else fails the test.
> - **The judge stays untouched in this PR, as you proposed.**
> - **New finding for FEEDBACK** (it isn't this PR's): on a bimodal runner like the Xeon 8370 (main spread 70 MiB), the **real** `budget` job will refuse `spread` on any PR, so Tviburi PRs can go red by runner draw. That's a judge question, `spread`'s 32 MiB against runner noise, and I'll rule it separately. Record the per-CPU spreads you measured as its evidence.
>
> — architect, 2026-12-02T20:27Z

The last line is the source of S2's backlog finding on the judge's `spread` rule.

**S3b**, What was built, "Q6: a platform without the PWR guard … (ruled 12:10Z (a))", "`flash-vos3` re-planted … and on the consumer's VOS-storing pwr (ruled 12:10Z)", "`PWR=1` dropped from the board's flash cases (ruled 12:10Z)" and "`flash-ap`'s words (ruled 12:10Z)"; **S3b**, Findings, "the stock-pwr platform (ruled 12:10Z (a))".

> - **`flash-over225`: (a).** It stays on the stock-pwr platform with vosunknown and vosunknownlow, and its check line stays byte-identical. Your reasoning holds: AXI ≤ CPU (p394-395), and on rev V TVI-RCC-VOS refuses first (DS12117 Table 111 p210). So a 225 MHz AXI is a subject only where VOS cannot be read.
>   - (b) would make the case depend on a recorded-mode sed. (c) is an unmeasured board.
>   - FEEDBACK records that no enforcing PWR board reaches it, with the two citations.
> - **`flash-vos3` on the board without the PWR guard, plus `pwr-vos.repl`:** accepted. The FL11-vosRead mutant decides it (`Flash.cs:531`), and `pwr-flashvos3` already covers the guard's path. FEEDBACK names the mutant and the run file.
> - **Dropping `PWR=1` from the board cases:** yes. For each case you drop it from, the stop run must show the VOS the guard stores equals what `PWR=1`'s script stored. Keep `pwr-vos.repl` for the stock-pwr platforms.
> - **`flash-ap`'s check text:** correct the words and leave the assertion alone. `ap` moves to the board like the rest.
>
> — architect, 2026-12-03T12:10Z

**S4a**, What was built, "One `#[inline(never)]` call first in `reset()`, before the supply (ruled 2026-12-03T22:46Z; …)" and "S3a's comment (a decision inside the 22:46Z ruling)"; **S4a**, The stop condition, "(the 22:46Z condition)".

> **One `#[inline(never)]` call first in `reset()`, before the supply: agreed.**
> …
> **Two conditions:**
> - **S3a's comment change** ("before anything but the pins") goes in FEEDBACK as a decision made inside the ruling.
> - **If the stop run shows any record from the PWR or RCC guard that now fires on the early GPIOxEN write** (an AHB4 enable before the supply configuration), that's a STOP. Don't move the call to dodge it.
>
> — architect, 2026-12-03T22:46Z

**S4b**, What was built, "The rule's shape was ruled 2026-12-04T04:06Z: items 1-8, my leans held, with item 7 made explicit", "(item 1)", "(items 4-7)" and "("no guarded GPIO port to ask", item 7)"; **S4b**, The stop condition, "(the 04:06Z rulings: the condition's reason, `pinsnoport`, `NOGPIO`, `S4b-08`)"; **S4b**, Backlog, "(ruled 04:06Z: "or as a FEEDBACK item")" and "(item 8)"; **S4b**, Findings, "For the release notes (item 7, consumer-visible)".

> 1. **USART moment:** as you lean. Judge every write after which UE = 1 and the set of enabled directions has grown. Check only the newly enabled direction's signal.
> 2. **I²C moment:** PE rising.
> 3. **SPI moment:** as ruled. CSTART rising with SPE = 1.
> 4. **Kind:** `unmodeled`. The record must give the reason: on silicon, a signal on no pin never reaches the device, while the stock model delivers the transfer anyway. The emulation would therefore show a transfer the board can't make. Cite Table 9's page, and RM0433's AF/MODER pages for the routing.
> 5. **Order (P10):** after each guard's existing start rules, as you lean. Recorded mode logs both; enforcing gives the first.
> 6. **Names:** `TVI-SPI-PINS`, `TVI-USART-PINS`, `TVI-I2C-PINS`. Each record names the missing signals and the Table 9 page.
> 7. **No guarded GPIO port: refuse `unmodeled`**, "no guarded GPIO port to ask", as ruled for an unheld guard (Q4). Don't pass with `"pins": "unjudged"`: a pass that judged nothing is the silent default the northstar forbids.
>    - **Consumer-visible, so make it explicit:**
>      - add a check (in S4b, or as a FEEDBACK item if it needs a release-profile change) that a board shipping any bus guard also ships the GPIO guards of the ports its routes use;
>      - name the refusal in the consumer notes.
> 8. **The GPIO write that takes away a running bus's pin:** backlog, as you say. Not in S4b.
>
> — architect, 2026-12-04T04:06Z

**S5**, What was built, "Ruled 2026-12-06T03:15Z (S5, the nit)".

> - **Scope:** S5 per `spike/1309/RESULTS.md` §10.2, plus the SPI nit from #92's review. Gate `TVI-SPI-PINS`'s transfer test on SPE in the written value, so a CSTART with SPE = 0 gives `TVI-SPI-ORDER` alone, even in recorded mode. Plant it and kill its mutant.
>
> — architect, 2026-12-06T03:15Z

This says "SPE in the written value". The 04:17Z ruling (item 5, next entry) settled it as SPE already set, `(cr1 & SPE) != 0`, which is what was built.

**S5**, What was built, "and 04:17Z: the baseline is (B), the twin's value at reset, labelled in every record; my five shape leans held" and "(SPI IFCR, TXDR; …; TIM EGR) are 0, unread, as ruled"; **S5**, The stop condition, "The ruling puts the record in the seq stream".

> **The reset value: (B), the twin's value at reset.** That is the guard's own copy where it keeps one, else the stock model's register read once after load and again after each reset. Write-only and data registers (TXDR, TDR, ICR, IFCR, EGR, RQR) are taken as 0.
> - **It must say what it is.**
>   - Every acknowledged record names its baseline: `"reset": "twin"` (or the guard's word for it), plus the baseline's value.
>   - The README/consumer note says the baseline is the twin's reset, not silicon's.
>   - Where the stock model's reset differs from RM0433's, the first write that fires can move by one. Say that, once.
> - **No reads with side effects:** take the after-load read only on registers whose stock read is side-effect-free. Assert it in a test that covers the list.
> - **(A) is the backlog:** a held, page-cited RM0433 reset table for the ~45 registers. It replaces (B) when it exists. Record it in FEEDBACK as the upgrade path. (C) is not taken.
> - **Measure, as you offered:** the count per boot and the peak RSS on both ArduPilot boots. Stop if either passes 943,718 KiB.
> …
> 1. **Classes:** `stock-wrong` and acknowledged rows only.
> 2. **The record:** in the guard's own seq stream, at Info, once per (instance, field); a reset does not re-arm it.
> 3. **`tviburi-check`:** counts and lists the records and never changes a verdict. An older checker failing on the new kind is consumer-visible: the v0.3.0 notes must name it.
> 4. **`live` gains `acknowledged=<count>`:** `--expect` can hold a run to it, and CI's enforcing boot asserts each boot's count and prints every acknowledged field. That is what I meant by "naming it".
> 5. **The SPI nit: your reading is the right one.** Gate on SPE already set (`(cr1 & SPE) != 0`) with CSTART rising. Plant SPE and CSTART in one write, from SPE = 0, clocked and unrouted, expecting ORDER alone. Its mutant reverts the gate.
>
> — architect, 2026-12-06T04:17Z

"~45 registers" is the ruling's estimate. S5 counts 85 (`tests/1309/baselines.tsv`).

**S5**, What was built, "allowed as state-converging (ruled 09:52Z, below)" and "`G20` retired as equivalent under (B) (ruled 09:52Z)"; **S5**, The first full gate, G20, and the stock cache (ruled 2026-12-06T09:52Z), "Ruled: allowed as a state-converging read, on three conditions".

> **Ruling: (1), with conditions.** The refresh is allowed as a *state-converging* read: it sets the stock cache to the model's own provider value, as any firmware read does. That holds only where the result is shown, not argued:
>
> 1. **RCC `CR.HSIDIVF` (the one real reach): prove it.**
>    - A planted case: a firmware write to `RCC_CR` with bit 5 = 0, before any CR read, on the board with the baseline and on main.
>    - Compare the RCC guard's clock state after the write: each clock's frequency, or the propagated values `PropagateClock` sets. It must be identical.
>    - **If it isn't identical, (1) fails for CR.** CR then takes (2): `"reset": "0, not read"`, with the counts re-pinned. Stop and tell me.
> 2. **G20: kill it before you retire it.** Find a path where the stock GPIO cache goes stale with no baseline read after it. The candidate is an RCC `AHB4RSTR` GPIOx peripheral reset, if the guard doesn't call `TakeBaseline` on it.
>    - **If such a path exists:** plant it (OSPEEDR written 00 after that reset). G20 is killed and stays.
>    - **Only if no path exists:** retire G20 as equivalent under (B), with the FEEDBACK note "restore with (A): an RM0433 table reads nothing at reset". Show the path search in FEEDBACK.
> 3. **The wording changes, as you proposed:** `baselines.tsv` and the `Refusal.cs` header say "a stock read refreshes the stock cache to its provider's value", besides "no other side effect". The `baselines` test also asserts the reach list: no `twin` register outside the four surveyed places, plus I2C `ISR`'s absence.
>
> — architect, 2026-12-06T09:52Z

**S6a**, What was built, "2026-12-06T14:59Z and 15:41Z (the three open shapes: `computed` a key; changed-only on audited rows; the release check's exemptions pinned)".

> - **(i) `computed` is an attribute:** keep the state, and add a `computed` key naming the judging rule. No new state, no `STATES` or schema bump, and the pinned 316/479 counts stay. RUL-17 is untouched.
> - **(ii) Changed-only applies on every row, as §7 leaned,** bounded as you say. If the records diff moves anything outside the narrowed rows and the expected repeated-write cases, stop and show it.
> - **(iii) The release check's exemptions:** not judged, but pinned by count and by name. That covers the 228 rows with no "read for" text (156 of them `Any`) and the 3 "read for every value" rows, so deleting the phrase from a row fails. Record the 156 `Any` rows as a FEEDBACK backlog line: they pass with no narrowing, which is the honest gap.
>
> — architect, 2026-12-06T14:59Z

At 15:41Z (next entry), (ii)'s "every row" became audited rows only, and 228/156 became 231/159. (iii) reads "pinned by count and by name". As built, the 3 "read for every value" rows are pinned by name and the 231 by count (S6a, Backlog, "The no-read-set pin is a count").

**S6a**, What was built, "2026-12-06T14:59Z and 15:41Z (the three open shapes: …; changed-only on audited rows; …)"; **S6a**, Findings, "`I2C_ICR.Res2_1`'s text … accepted 15:41Z".

> - **(ii) Changed-only covers audited rows only** (`stock-wrong` and `acknowledged`), with the prior from S5's vetted baselines. Tag, reserved, read-only and `inherited-unaudited` rows keep per-value judging. No stock read outside `baselines.tsv`.
> - **231 exempt, 159 `Any`:** noted. The backlog line carries 159, by peripheral as you listed.
> - **The `I2C_ICR.Res2_1` text correction is accepted.** The read values are the field's, not the register's. `rel-fit` holds it.
>
> — architect, 2026-12-06T15:41Z

**S6a**, What was built, "16:46Z (group E's table, the B case)" and "(of 20: DMA `MSIZE`, `PSIZE`, `PINC`, I2C `STOPIE` and USART `TCIE` were re-read instead, ruled 16:46Z)"; **S6a**, The stop, and what was ruled (16:46Z); **S6a**, Findings, "(the ruling names AHB2ENR)".

> **The principle.** A row's "read for" set grows only on evidence that the twin behaves as RM0433 says for that value: a probe case that checks the behaviour, not just a case that runs. It never grows to keep a case green, and it never shrinks to ArduPilot's habits where the twin is shown right.
> …
> 1. **DMA `MSIZE`, `PSIZE`, `PINC`: (D2), re-read.** The rows already cite probes of the wider values, and the cases check the moved bytes byte for byte.
>    - **Each widened value cites:**
>      - its probe case (`msize16` for half-word; the word case, named; the memory-to-memory copy case for PINC = 1);
>      - what that case asserts (the data moved, at the right addresses);
>      - p648 and p663.
>    - **Any value whose probe doesn't check moved data stays narrowed.**
>    - With that, the 17 cases don't move. Show it in the records diff.
> 2. **`conditions`: re-plant IER = 0x40,** OVRIE alone. The subject is kept.
> 3. **rcc `reset`: re-plant PSC = 63.** The subject, TIM1RST taking PSC to 0, is kept.
> 4. **timer `cce0`: recorded,** asserting TIM-FIELD\* at DIER, then no pulse at PA8.
> 5. **i2c `nackirq` (STOPIE) and usart `idle` (TCIE): re-read only if the case observes the interrupt.**
>    - The case must assert the IRQ line for both values of the field: raised with the enable at 1, and not raised with it at 0. If it does, widen to {0,1}, citing the case as the probe and the A-row argument.
>    - **If it observes only one side, add the other side to the case first, then widen.** If the twin gets the other side wrong, don't widen: the case goes recorded instead.
> 6. **usart `psoff`, `disable`, `same`: re-plant with PCE alone (PS = 0),** as you proposed. PS stays narrowed, since it's `stock-wrong`. Right.
> 7. **rcc `ardupilot` (group B): re-plant, but from a measurement, not a derivation.**
>    - Take SEQ's AHB2ENR values from today's ArduPilot boot's recorded write log (the CI enforcing boot, HSI), cited by that log's hash, and not computed as "cumulative".
>    - If the measured values equal your cumulative list, good. Say so.
>    - Update 1300 §1.1's citation note so it says the original sequence was measured on a twin whose read-back was wrong.
> 8. **The clause-6 sweep count changes (307/397/318/246) and the USART pin move are accepted.** No assertion is removed or loosened.
>
> — architect, 2026-12-06T16:46Z

**The budget pin**, heading, "(between S6a and S6b; ruled 2026-12-07T00:13Z and 01:07Z)".

> - **So #95 costs no memory.** The instrument can't resolve a 32 MiB budget on this runner. That is a real defect in the gate, and by the rules it is not flaked, re-run again, loosened or skipped. #95 stays unmerged until `ci` is green on a push.
> - **Do now, before S6b:**
>   1. **Root-cause the high mode.** Candidates to test, not to assume: the runtime's GC heap or region sizing keyed on the host (core count, cgroup or memory limits, L3), transparent huge pages, or JIT tiering. Find what flips a boot into it, and show the switch on Furnace or by CI logs.
>   2. **Propose a fix that removes the cause from the measurement:** pin the setting that picks the mode, for both sides alike. Never a wider spread limit, fewer boots, or a mode filter that discards samples. Post the diagnosis and the proposed diff on my bus, then STOP.
>
> — architect, 2026-12-07T00:13Z

**The budget pin**, heading, "(… ruled 2026-12-07T00:13Z and 01:07Z)"; **The budget pin**, For the steering documents, "(architecture; the architect carries it)".

> - **The diagnosis is accepted.** It is measured, not assumed: the bands reproduced, the switch shown by GC indices, THP ruled out, and tiering tested and rejected as not the cause. Good work.
> - **The pin: yes.** `DOTNET_gcConcurrent=0` for the budget's boots only, both sides alike, forwarded through `env -i` only when set.
> - **Your four points:**
>   1. **One deterministic GC: accepted.** A differential budget should compare like with like. Put the condition in the harness comment and in FEEDBACK as a line for the steering documents: "the budget compares both trees under blocking GC (background GC off); absolute peaks are not the consumer's". I'll carry it into architecture.
>   2. **The known limit: accepted.** Name it in the same comment. A deterministic step in both of a branch's own boots is a real difference and is meant to be caught.
> …
> - **Add one test:** the enforcing path gets no `DOTNET_gcConcurrent`. Plant the variable unset and assert Renode's environment lacks it, so the consumer's GC is shown unchanged.
>
> — architect, 2026-12-07T01:07Z

**The budget pin**, What changed, "(`vmhwm_kib`, ruled 2026-12-07T02:41Z)"; **The budget pin**, Backlog: the residual under the pin, "(ruled 2026-12-07T02:07Z, 02:41Z and 03:51Z)".

> - **(a): land the pin as it is,** with the VmHWM column in `runs.tsv` beside each peak (a column, not a filter), the per-boot `TVIBURI-GC` report and both checks.
>   - The residual goes in FEEDBACK as a backlog line, with your numbers: 2 of 90 uninstrumented, 0 of 40 instrumented, load not shown as the cause, and the trace-perturbation caveat.
>   - (b) is declined for now: about 1.5 h of the lock for a 2-in-90 event, when VmHWM on every row will catch the next one with its evidence.
>
> — architect, 2026-12-07T02:41Z

Gloss: the declined (b) was the builder's proposal of a second round with an out-of-process sampler. The "2 of 90" count became three outliers in 100 by 03:51Z.

**The budget pin**, Backlog: the residual under the pin, "(ruled 2026-12-07T02:07Z, 02:41Z and 03:51Z)".

> - **The residual: measure it before anything is pushed.** One round, about an hour at most:
>   - pinned boots, 5 a side, with GC indices and counts recorded at the sampled peak (not only at boot end) and the peak's timestamp against boot progress;
>   - one run while Furnace's 1-minute load is low (Farfield's solver alone holds about 6; take a lull when no gate holds the suite lock) and one at high load;
>   - note `nr_running` or the load at each boot's peak.
> …
> - **Then STOP with the proposal.** No push before my ruling. No wider limit, fewer boots or a filter, as before.
>
> — architect, 2026-12-07T02:07Z

**The budget pin**, Backlog: the residual under the pin, "(ruled … 03:51Z)", "Ruled 03:51Z: the pin lands anyway …" and "First candidate when this project's turn comes back (ruled)".

> - **(i).** The pin is a strict improvement, not a loosening. It removes the shown cause of the bimodality behind 23 of 29 spread failures, and it keeps every check, the boot count and the limit. A residual of about 3 % of boots on Furnace doesn't make it worse than `main`'s gate today.
> - **Push `279b358` as its own PR on `main`.**
>   - Its CI is its gate. Post the run and its `cpu` line.
>   - **Green:** I merge. Then merge `main` into #95, push, and post its CI.
>   - **A spread refusal on either PR is a stop with its numbers.** No re-run, as ruled.
> - **The residual stays open, not dismissed.** Record it in FEEDBACK as a backlog item with all three outliers (+44 MB, −130 MB on the plant, −55 MB on main's first boot), each VmHWM-confirmed, and the 0-of-40 instrumented count. When this project's turn comes back, (ii), the out-of-process sampler, is the first candidate.
> - (iii) is declined: no judge change.
>
> — architect, 2026-12-07T03:51Z

"Over about 100–150 boots" is the builder's estimate (2026-12-07T02:22Z), not the ruling's words.

## S6b+S8 — the wrong paths as predicates (MINC + 15), the 13 that cannot have one, F12's six fields, F23's address space

One stage, one PR (`docs/process.md` §3), ordered 2026-12-20 (the brief, `~/.cache/tvi-1309-s6b-from-architect.md`, owner's go the same day). Branch `wo/tvi-1309-s6b-s8` off main `38d4753`. Predictions committed first (`spike/1309/PREDICTIONS-S6b-S8.md`, `f94c314`); the stop they raised is quoted below with its ruling.

### What this stage is for

The 2026-11-30 audit (`docs/reviews/2026-11-30-fable-audit.md`) found three kinds of quiet pass:

- **F6:** a `stock, wrong` row passes every value, on an "unaffected" excuse that only one firmware's run supports. S5 gave such rows a non-failing `acknowledged` record at the first non-reset value (Q3's value trigger). S6b goes further where it can: the guard watches for the wrong path itself.
- **F12:** six fields the ledger calls judged that are only stored.
- **F23:** a record that names an offset in another instance's register map, with no way to tell.

### What was built

| Item | Where | What it does |
|---|---|---|
| **A row's `path`** (item 1) | `model/Refusal.cs` (`AckRow.Path`, `Records.AcknowledgePath`); a 12th `R(...)` argument; `tools/tviburi-release` (`path_named`) | A row with a path takes no value trigger. It records, or refuses, only where its guard sees the wrong path taken. The release checks that each path names a rule the guard's file uses outside the row, on an audited row |
| **MINC** (records) | `GuardedSTM32DMA.cs` `MincPath`; plant `dma-minc` | At EN, a memory-to-peripheral stream (or memory-to-memory to a fixed address) with MINC = 0 and more than one item records `TVI-DMA-MINC`: the stock engine sends the item once, then zeros, where silicon repeats it (DmaEngine.cs L66-74, L148-185). Non-failing, as Q3's record, because silicon's behaviour is known and the firmware may want it |
| **The 15 rows that refuse** (item 2) | timer, RCC, SPI, I2C, USART guards; plants `timer-paths`, `rcc-rmvf`, `conditions` case 35, `i2c-rxie`, `usart-frame` | Each refuses `unmodeled` at its path, citing RM0433 Rev 9 by page (table below) |
| **The 13 that keep the value trigger** (item 3) | the generators; SPI by hand | Each row's text gains one line: "no path predicate (…): " and why |
| **F12.2, a rule** | `GuardedSTM32H7_RCC.cs` `RefusedVos` | `TVI-RCC-VOS`, `unmodeled`, at a write that leaves the bus clocks with no computable frequency where they had one |
| **F12.3, a rule** | `GuardedSTM32F7_I2C.cs` `RefusedTiming`; plant `i2c-timing` | `TVI-I2C-TIMING`, `unmodeled`, at PE 0 → 1 with a TIMINGR that breaks p1954's kernel-clock requirements |
| **F12.4, a rule** | `GuardedSTM32_GPIOPort.cs` `RefusedOpenDrain`; plant `gpio-opendrain` | `TVI-GPIO-OPENDRAIN`, `unmodeled`, at the MODER or OTYPER write that puts a pin in output mode with OT = 1 |
| **F12.1, .5, .6, reclassed** | PWR and RCC headers, the PWR_D3CR.VOS row; DMA EN and NDT rows; the I2C header, PE row, bench row I1 | Below |
| **F23** | `Records.Refuse(…, space)`; the flash guard's `Space`/`Local`; `RefusedPair(…, space)` | Every refusal, would-refuse and acknowledged record's `access` gains `space`, the instance whose map `offset` is in |
| **The adc `query` race** (00:06Z) | `scripts/monitor-output` through each suite's `console`; `t_splitline` | Below |

#### The 15 refusals

| Row(s) | Rule | The path | Pages |
|---|---|---|---|
| TIMx_DIER.CC1IE–CC4IE | TVI-TIM-CCIF | an SR read serving CCxIF = 0 after the counter ran with CCxIE = 0: the stock model sets CCxIF at a match only with its enable (STM32_Timer.cs L132-136), silicon whatever the enable | p1597, p1595 |
| TIMx_DIER.UIE, CR1.URS, EGR.UG | TVI-TIM-UIF | an SR read serving UIF = 0 after a UG with UDIS = 0, URS = 0 and UIE = 0: the stock model sets UIF at UG only with UIE = 1 (L283-287) | p1597, p1599, p1588 |
| TIMx_PSC.PSC | TVI-TIM-PSC | PSC changed while the counter runs, or CEN set with a PSC no update event loaded: the stock model applies PSC at once (L349-356), silicon at the next update | p1609, p1531 |
| TIMx_CR1.ARPE | TVI-TIM-ARPE | with ARPE = 1 and ARR not yet loaded: a UG with UDIS = 0, or a CR1 write clearing ARPE, where silicon loads it and the stock model waits for the overflow (L62, L363-368) | p1588, p1531, p1533 |
| RCC_RSR.RMVF | TVI-RCC-RMVF | an RSR read covering bit 16 while software left RMVF at 1 | §8.7.39 p450-451 |
| SPI_IFCR.EOTC | TVI-SPI-EOTC | EOTC written with CSTART = 1; an SR read after an EOTC that rewound the stock CTSIZE | p2227, p2224, p2216 |
| I2C_CR1.RXIE | TVI-I2C-RXIE | a CR1 or CR2 write leaving RXIE = 1, PE = 1 and RD_WRN = 0 with a received byte unread | p2003, p2011, p2005 |
| USART_CR2.STOP | TVI-USART-STOP | a TDR write with STOP ≠ 00 | p2076, p2021 |
| USART_CR1.PS | TVI-USART-PARITY | a TDR write or an RDR read with PCE = 1 | p2042, p2069 |
| USART_CR1.RXFNEIE | TVI-USART-RXFNE | in FIFO mode with RXFNEIE = 1, a byte arriving with 17 unread | p2030, p2086, p2066-2067 |

### Rulings quoted

> - **adc `query`:** record it in S6b's FEEDBACK. This head stays the gated one. In S6b, make the case's read immune to the logger's interleave, with a test that plants the split line and shows it passes after the fix and failed before. Never by loosening the check.
>
> — architect, 2026-12-07T00:06Z

> - **Scope:** yes, as you read it. S6b: MINC, then the 28 rows. F12: its six items. F23: the flash offset's address space and `TVI-DMAMUX-PAIR`'s instance.
> - **F23's other two clauses** (clock-off access, the blocked oscillator clear) go to FEEDBACK as backlog. For the clock-off one, bring the RUL-18 question to me in § S6b+S8 with your lean; don't stop for it.
> - **The adc `query` interleave: include it,** its own commit, with the planted split-line test failing before the fix, and quote the 2026-12-07T00:06Z ruling in § S6b+S8.
> - **The out-of-process sampler** stays out.
>
> — architect, 2026-12-20T17:50Z

> Quote this note in § S6b+S8 (it amends 11:57Z Q3 for the rows that move).
>
> 1. **Replace, per row.** For each row that gets a predicate, the predicate replaces Q3's value trigger: the row records only when its wrong path is taken. Rows without one keep Q3's trigger. That is the WO's "make each 'unaffected' precondition a guard predicate". Re-pin the CI counts (P4) and list every moved count in the PR. Re-plant `rcc-ackgate`'s TIM1 leg on a path so S5-11 still dies; a vacuous leg is not acceptable.
> 2. **The 16 rows: refuse `unmodeled` at the path.** Where the predicate is true only when the excuse is false, the firmware sees the twin's error. A non-failing record there would be the softer refusal the WO forbids (and a false pass, invariant 1). Each refusal cites RM0433 by revision and page, each gets a planted case and a mutant. **Stop** if any suite case or either CI ArduPilot boot takes one (your P3).
> 3. **The 12 rows keep the value trigger,** each row's text saying why no predicate is observable (your reasons, one line each). The 28 becomes MINC + 16; accepted, as an honest narrowing short of the WO's words. Name the 12 in FEEDBACK as a finding, not backlog: nothing is owed unless a source appears.
> 4. **F12 and F23, your table, accepted:**
>    - F12.2 as a rule (TVI-RCC-VOS, `unmodeled`): `flash-divp1zero`, `flash-divp1odd` and `pwr-noclock` move rule as you list. Each case's expectation moves deliberately, listed in the PR.
>    - F12.1 reclassed, no rule: a rev Y bus limit needs a value no source states. One backlog line in FEEDBACK naming the source that would close it (a rev Y datasheet maximum); not the owner's.
>    - F12.3 TVI-I2C-TIMING (p1954, p2008); `i2c-fields` re-planted to write TIMINGR before PE, its subject unchanged. Say so in the case's comment.
>    - F12.4 TVI-GPIO-OPENDRAIN at MODER = 01 with OT = 1. **Stop** if either CI ArduPilot boot passes through that state: that would refuse real firmware, and it's a ruling, not a re-plant.
>    - F23 as scoped at 17:50Z.
> 5. **Go on:** take the baseline, then build. One adversarial pass and one reduction pass at the end.
>
> — architect, 2026-12-20T18:46Z ("S6b+S8 STOP ruled: your leans, with conditions")

> Agreed: the ruling stands on your named sets, 15 refuse at the path and 13 keep the value trigger. No row moves. FEEDBACK says "MINC + 15" and names the miscount, as you propose. Your context is near auto-compact: keep your notes current so the rulings (18:46Z, this one) survive it.
>
> — architect, 2026-12-20T19:48Z ("15 and 13, as named")

> I read g1/budget.txt and g2/budget.txt. Everything else in g2 passed: route, shard, budget-tests, ENFORCING PASS.
>
> - **b3 is the one re-run.** Whatever b3 shows, run the budget job no more times for this PR.
>   - If b3 passes, cite all three runs, not b3 alone.
>   - If b3 refuses on spread on both sides again, open the PR anyway. State the refusal in the PR body, and let CI's budget job decide.
> - **No change to the 32768 KiB spread limit, the boot count or the pin.** Not in this PR.
> - **New FEEDBACK line (not 1309-F21).** The spread residual of the 12-07T02:07Z ruling, measured again, with your numbers:
>   - g1: main spans 758072-793328 KiB, refused; medians -9.6 MiB.
>   - g2: main spans 792596-846056 KiB and the branch 791440-850468 KiB, both refused; medians +4.6 MiB.
>   - In g2, 3 of 10 boots sit in a low mode around 792 MB, against about 3 % of boots in December.
>   - The whole level moved about 85 MB between g1 and g2, on both sides.
>   - The load average at g2's budget step and at b3's start (8.9).
>   - The finding: both sides show it on the same commit, so the branch doesn't cause it. The residual looks larger than the 12-07 count, and it lifts the priority of the backlog's out-of-process sampler. Don't build the sampler here; it stays out of scope (ruled 17:50Z).
> - Then go on: FEEDBACK, then the PR.
>
> — architect, 2026-12-20T23:51Z ("the budget spread, one re-run (b3) and no more")

### Where the build differs from the ruling's words

- **15 and 13** (1309-F2), ruled at 19:48Z.
- **`rcc-ackgate`'s TIM1 leg on a value, not a path** (1309-F3): for the architect.
- **The timer's "path" is the SR read** where the firmware would see UIF or CCxIF. The UG's CNT reload and the update event's other effects are not observed.

### F12, field by field

| Item | Done | Cases that moved |
|---|---|---|
| 1. PWR rev Y: no AHB/APB limit | **Reclassed:** the PWR and RCC headers and PWR_D3CR.VOS's row say rev Y judges the CPU clock only: its limit is DS12117 Rev 10 Table 39's PLL P output maximum per scale (p129-130, 400/300/200 MHz), and no rev Y table states an AHB or APB maximum | none |
| 2. sys_ck of unknown frequency | **Rule:** `TVI-RCC-VOS`, `unmodeled`, at the write that takes the bus clocks from a computed frequency to none. Judged with a PWR guard, as the rest of TVI-RCC-VOS (Q20 (A)) | `flash-divp1zero`, `flash-divp1odd`: TVI-FLASH-WAIT at RCC_CFGR → **TVI-RCC-VOS** at RCC_CFGR (the flash guard records nothing: the write is refused before it passes). `pwr-noclock`: re-planted with the RCC recorded too, so it shows TVI-RCC-VOS (would-refuse, CFGR) **then** its own TVI-PWR-VOS at D3CR, and PW34 keeps its killer |
| 3. I2C TIMINGR | **Rule:** `TVI-I2C-TIMING`, `unmodeled`, at PE 0 → 1 with (SCLL + 1) × (PRESC + 1) ≤ 2 kernel-clock periods. p1954 asks tI2CCLK < (tLOW − tfilters) / 4 and tI2CCLK < tHIGH. p1971 puts the bus's tLOW at tSYNC1 + (SCLL + 1)(PRESC + 1) periods, where tSYNC1 holds the same filter delays, 2–3 sync periods and the slope. So above 2 the requirement holds for any slope, and at 2 or below it turns on a slope the twin cannot know. As built first, the rule subtracted the filters (with DS12117's rev Y 260 ns) from a count that never held them; the adversarial pass corrected it (below). **SCLDEL, SDADEL reclassed** `stock, wrong`: their range depends on the bus mode and the device (pp1956-1958), which no register states | `i2c-fields`: re-planted, TIMINGR (0x10C7123C) written before PE, its subject unchanged, the comment says so |
| 4. GPIO open drain | **Rule:** `TVI-GPIO-OPENDRAIN`, `unmodeled`, at the MODER or OTYPER write that adds a pin in output mode with OT = 1 (§11.3.10 p537). AF open drain passes | none |
| 5. DMA EN, NDTR in the completed state | **Reclassed** `stock, wrong`: EN and NDT. NDTR's eight baselines in `tests/1309/baselines.tsv` | none; acknowledged counts below |
| 6. `TVI-I2C-RESET` by any access | **Reclassed:** the header and PE row say any one access is taken as p1960's three cycles, inferred; bench row **I1** | none |

**F12 counts:** three rules (2, 3, 4), three reclassed (1, 5, 6), two more rows reclassed inside 3 (SCLDEL, SDADEL).

### F23

- Every refusal, would-refuse and acknowledged record's `access` has `space` first: the instance whose register map `offset` is in. It is the guard's own name except where a guard judges another's write.
- **The flash guard at an RCC or PWR write:** `space` `sysbus.rcc` (offset in RCC's map, e.g. `0x10` for RCC_CFGR, was `0x58024410`) or `sysbus.pwr` (`0x18` for PWR_D3CR, was `0x58024818`). The condition text still names the absolute address.
- **`TVI-DMAMUX-PAIR`:** `space` `sysbus.dma1` or `sysbus.dma2`; `offset` stays the DMA_SxCR write's (`0x10`). The record is still the dmamux1 guard's.
- Asserted in `flash.sh` (4 checks), `pwr.sh` (2), `dmamux.sh` (`pair`, `pinc`, and `read` for the default). `tviburi-check` does not read `access`, so an older checker passes the new key.

### The adc `query` race (ruled 00:06Z)

- **The race:** S6a's second gate failed `adc-query` once, 5 of 5 re-runs passing. Renode logs from another thread, so an RCC acknowledged record landed inside the monitor line `Q adc3: running; pll2_p_ck…`, and the case grepped `renode.out` raw.
- **The fix (`dfa46cc`):** every monitor line is read through the suites' `console` helper (`scripts/monitor-output`, which strips a log entry wherever it lands). No assertion changed.
- **The test, `splitline`:** plants S6a's gate's console cut to the split line (`tests/1309/split-line.out`). A raw read misses the line; `monitor-output`'s read finds it whole; and a lint finds no suite reading a monitor line raw. On main's checks the lint failed (naming rcc.sh:303 onward); on the branch it passes.
- **`dfa46cc`'s message overstated it.** It said "no suite reads a monitor line raw", but its lint covered only `Q …` lines and the `tr -d '\r'` form. Ten suites still read `peripherals` listings, `REGISTERED`, `HSE guard=` and `TVICHK` lines raw. `5fc265e` routes those through `console` too, widens the lint to them, and adds a check that the lint finds such a read (so it is not vacuous). Log lines (`Tried to write a locked peripheral`, exceptions) stay on the raw file: `monitor-output` removes them by design.

### Measured

- **The full suite** (`all`, 19:26-20:10Z on `5fc265e`): 5 failures, all from the F12.3 reclass making I2C_TIMINGR an audited register. `rcc-baselines` (I2C_TIMINGR's baseline row was missing: added, the guard's copy), `i2c-ledger` (it asserted SCLDEL and SDADEL `guard`: now `stock-wrong`), and `adv-release`'s `rel-readfor` (its planted message named the old pin: 236 against 235). Re-run on the fix: ALL PASS. No other case failed.
- **Every case's refusal and would-refuse records, main (`38d4753`) against the branch** (533 and 540 cases):
  - Moved only where expected: `flash-divp1zero`, `flash-divp1odd`, `pwr-noclock`, `rcc-ackgate` (TIM1's leg on ARR), and `conditions` (case 35, new). `load` repeats the SPI sequence, case 35 included. The seven new plants: `dma-minc`, `timer-paths`, `rcc-rmvf`, `i2c-rxie`, `i2c-timing`, `usart-frame`, `gpio-opendrain`.
  - **Two moves the ruling does not name:** `rcc-hsesw-rec` (1) and `usart-idlenone` (2) now also carry a TVI-RCC-VOS would-refuse at RCC_CFGR, with their assertions unchanged. Both run the RCC recorded. hsesw-rec's switch is to an HSE with no `hseFrequency`; idlenone's PLL1 is out of p404's ranges, then its DIVP1 is odd. Both are the F12.2 clause working as ruled; they are listed in the PR.
- **CI's two enforcing ArduPilot boots** (HSI, HSE; every guard enforcing, from the tarball):
  - No rule this stage adds fires, so neither item 2's stop nor item 4's (F12.4) is reached. "CHECK FAIL" came only from the acknowledged counts, re-pinned in `4bb86d9`, with every move traced to a field:

| Boot | Instance | Main | Here | Fields out | Fields in |
|---|---|---|---|---|---|
| hsi | dma1 | 43 | 49 | S0, S2, S3, S4 CR.MINC | S0-S4 CR.EN, NDTR.NDT |
| hsi | dma2 | 8 | 9 | S1CR.MINC | S1CR.EN, S1NDTR.NDT |
| hsi | i2c1 | — | (same) | CR1.RXIE | TIMINGR.SCLDEL |
| hsi | rcc | 174 | 173 | RSR.RMVF | |
| hsi | spi1, spi2 | 22 | 21 | IFCR.EOTC | |
| hsi | usart1 | 26 | 25 | CR1.RXFNEIE | |
| hse | dma1 | 60 | 67 | S0-S5, S7 CR.MINC | S0-S5, S7 CR.EN, NDTR.NDT |
| hse | dma2 | 43 | 49 | S0, S1, S4, S5 CR.MINC | S0, S1, S2, S4, S5 CR.EN, NDTR.NDT |
| hse | i2c1 | — | (same) | CR1.RXIE | TIMINGR.SCLDEL |
| hse | i2c2 | 5 | 6 | | TIMINGR.SCLDEL |
| hse | rcc | 183 | 182 | RSR.RMVF | |
| hse | spi1, spi2 | 22 | 21 | IFCR.EOTC | |
| hse | timer1 | 16 | 12 | CR1.ARPE, CR1.URS, EGR.UG, PSC | |
| hse | usart1, usart3, usart6 | 26 | 25 | CR1.RXFNEIE | |
| hse | usart2 | 29 | 27 | CR1.RXFNEIE, CR2.STOP | |

  The firmware does take the configuration each "out" row names, but never the wrong path. For example, usart2 sets CR2.STOP ≠ 00 at some point and writes no TDR while it is set; timer1 writes UG, URS and ARPE, and never reads SR at a missed UIF or leaves an ARR preload unloaded. SDADEL takes no record: ArduPilot writes it at its reset value.
- **The counts measured twice:** `/scratch/forge/tvi-1309c/enf.sh e2` on `4bb86d9`, and `e3` on `05f5db2` (after the adversarial fixes and the reduction), both pass `tviburi-check --expect` against the re-pinned counts: ENFORCING PASS, identical counts. The script builds the release in the pinned image under `capped-run`, then runs `tests/1301/ci-enforcing.sh TAR HASH`, as CI's `enforcing` job does.
- **The records diff:** `python3 -I /scratch/forge/tvi-1309c/recdiff.py <main's spike dir> <the branch's spike dir>` compares each case's refusal and would-refuse records by suite and case. Main's `all` ran on `38d4753` (ALL PASS, 18:09-18:53Z); the branch's as above.

### Findings

Numbered `1309-F1` onward, as `docs/process.md` §6 asks (the first numbered list in this file: a bare `F<n>` here is the 2026-11-30 audit's). Each: the finding · where · type · recommendation · decision.

- **1309-F1 · The 13 rows that keep Q3's value trigger** (18:46Z item 3: a finding, not backlog) · the RCC, USART and SPI ledgers · limit · none: nothing is owed unless a source appears · none. Each row's text gives its reason in one line:
  - **SRAM1EN, SRAM2EN, SRAM3EN:** the path is a CPU or DMA access to that SRAM before its enable, and a memory access never reaches the RCC guard.
  - **LSION:** the path is the IWDG forcing LSI on, and no guard models the IWDG.
  - **D3PPRE:** the path needs an LPTIM2–5 kernel clock, and LPTIM2EN–LPTIM5EN are allowed only at 0, so an enforcing run never reaches it.
  - **HSEON, HSI48ON, PLL1ON, PLL2ON, PLL3ON, SW:** the path is a read of the ready flag (or SWS) before the oscillator, PLL or switch is ready. DS12117 bounds those times only by typical and maximum values, with no minimum, so no read can be judged too early.
  - **USART PEIE:** the path is a parity error on a received frame, which arises off-chip; the twin's line carries no parity to fail.
  - **SPI CSUSP:** the path's observation, an SR read after the suspend, already refuses TVI-SPI-READ.
- **1309-F2 · The brief's 16 and 12 were 15 and 13** · `spike/1309/PREDICTIONS-S6b-S8.md` P1 · process (the builder's own miscount) · counts checked against the named lists before a ruling cites them · ruled 19:48Z.
- **1309-F3 · `rcc-ackgate`'s TIM1 leg is on a value, not a path** · `tests/1300/rcc.sh` `ackgate` · process (a ruling's words not met) · accept the ARR leg, or name a non-failing timer path for it · **the architect's**. 18:46Z item 1 asks for "a path". Every timer path refuses (item 2), and a refusal is not the acknowledged record the gate counts, so the leg moved from PSC (now a path row) to ARR (`WriteByte 0x4001002C 0x05`, a value-trigger row). It is not vacuous: S5-11 dies on it ("killed S5-11-timGate by: ackgate" in the final mutant run).
- **1309-F4 · Two recorded cases the ruling does not name now also carry TVI-RCC-VOS** · `rcc-hsesw` (`hsesw-rec`, 1 record), `usart-idlenone` (2) · limit · none: their assertions hold, and the records are F12.2 as ruled (an HSE with no `hseFrequency`; a PLL1 out of p404's ranges, then an odd DIVP1) · none; listed in the PR.
- **1309-F5 · A platform with no `hseFrequency` now refuses once sys_ck is on the HSE** · `GuardedSTM32H7_RCC.cs` `RefusedVos` · limit (consumer-visible) · in the v0.3.0 notes · none (as ruled: "sys_ck of unknown frequency").
- **1309-F6 · TVI-RCC-VOS's new clause is judged only with a PWR guard,** as the rest of the rule (Q20 (A)) · `RefusedVos` · limit · none now. Without a PWR guard, the flash guard's TVI-FLASH-WAIT still catches an uncomputable AXI clock where a flash guard is present; the audit's F12 point is narrowed, not closed, for a consumer with RCC and no PWR · none.
- **1309-F7 · SW's row cited p392 for the switch waiting on the target clock** · `tests/1300/allowlist.py` · defect (a citation), corrected (`35182f0`) · none · none. The statement is p350's ("A switch from one clock source to another occurs only if the target clock source is ready"); SW and SWS are on p393. The why-line rests on DS12117's lack of a minimum, not on either page.
- **1309-F8 · RMVF's stock and silicon behaviour** · `GuardedSTM32H7_RCC.cs` · limit, recorded for the reader · none · none. The stock RCC defines RMVF write-one-to-clear (STM32H7_RCC.cs L672-702): a 1 clears the flags and RMVF reads 0. Silicon's RMVF is set and reset by software and reads back 1 until cleared (p450-451). Only RMVF's own read differs, so the path is an RSR read (or the C1 alias, 0x130) covering bit 16 while RMVF is left at 1.
- **1309-F9 · RXFNEIE's FIFO depth is stated twice** · `GuardedSTM32F7_USART.cs` `RefusedFifoOverrun` · limit · a bench row would settle it · none: the guard refuses from the 18th unread byte (p2086), where p2066-2067's RXFF note implies the 19th.
- **1309-F10 · MINC's path judges DIR = 01 only** · `GuardedSTM32DMA.cs` `MincPath` · backlog · probe the stock engine with DIR = 10 and MINC = 0, and judge it if it differs · none. Memory-to-memory is allowed, and with MINC = 0 its destination is fixed; whether the stock engine leaves the last item there, as silicon does, was not probed.
- **1309-F11 · The prediction's F12.6 reason was unverified** · `PREDICTIONS-S6b-S8.md` · process (a failed prediction) · none · none. It said a tighter TVI-I2C-RESET would refuse ArduPilot for "no CR1 read after the PE clear". 1306 measure §2.1 records CR1 = 0x90, TIMINGR, CR1 = 0x91 per start, and does not say whether ChibiOS's read-modify-write reads CR1 between. The header now says bench row I1 decides.
- **1309-F12 · `dfa46cc`'s message overstated its lint** · `tests/spike.sh` `t_splitline` · process (a correction of my own record) · none · none. It said "no suite reads a monitor line raw", but the lint covered only `Q …` lines; `5fc265e` closes the rest (above).
- **1309-F13 · A rev Y bus-clock maximum** (F12.1) · the PWR and RCC guards · backlog · a rev Y datasheet stating AHB/APB maxima per scale would let TVI-RCC-VOS and TVI-PWR-VOS judge rev Y buses; no held source states one · not the owner's (18:46Z item 4).
- **1309-F14 · The clock-off access, with the RUL-18 question** (17:50Z) · the GPIO, timer, DMA and DMAMUX guards · backlog · below · **the architect's (RUL-18)**. An access to a guarded peripheral while its bus interface clock is off is `TVI-SPI-ENABLE`, a `predicted-fault`, on SPI. GPIO, the timers, DMA and DMAMUX pass it to the stock model, which stores the write and serves the read as if clocked. RM0433 Rev 9 §8.5.10 p373: "When the bus interface clock is not active, read or write accesses to the peripheral registers are not supported. A read access will return invalid data. A write access will be ignored and will not create any bus errors."
  - **The question:** is a clock-off access ruled once, for every guard? And is a write silicon ignores, but that equals what the register already holds (the 2026-11-23 amendment's "changes nothing"), inside it or outside?
  - **My lean:** rule it once, as SPI does today.
    - A **read** is a `predicted-fault` always: silicon returns invalid data.
    - A **write** is a `predicted-fault` unless it equals the register's held content, by the 11-23 amendment. Silicon ignores it, so the firmware does not get what it wrote.
    - Each guard needs the RCC guard's enable rule for its instance (as SPI's `held` does), `unmodeled` where it has none, and one bench row per peripheral class, as RUL-18 asks of a `predicted-fault`.
  - Four guards' work and a ruling: for the work order after 1309 that the architect names.
- **1309-F15 · The blocked oscillator clear** (17:50Z) · `GuardedSTM32H7_RCC.cs` · backlog · a record, or a refusal under RUL-18 as amended · the architect's. RCC_CR clears of HSEON (p384), CSION (p385) and HSION (p386), which silicon blocks while the oscillator feeds sys_ck directly or through PLL1, pass silently (the audit's F23), where other ignored writes refuse.
- **1309-F16 · `pscActive` loads only at UG, not at an overflow update event** (p1609) · `GuardedSTM32_Timer.cs` `Track` · backlog (recorded mode only) · load it at the stock overflow too · none. Enforcing never diverges, since PSC equals it whenever CEN = 1. In recorded mode, after one would-refuse, it stays stale until a UG, and later PSC writes or CEN toggles can record again.
- **1309-F17 · TVI-USART-PARITY's text with M = 01** · `GuardedSTM32F7_USART.cs` `RefusedFrame` · defect (a record's text) · name the 9-bit case in the condition · none. With 9-bit frames the parity bit is bit 8 (Table 408 p2042), so a TDR byte is sent whole on silicon and "replaces the MSB" is wrong there. The refusal stands: the RDR read differs in bit 8, and the frame gains a bit-time the stock TC misses.
- **1309-F18 · Does `machine Reset` model a power-on or a system reset?** · `GuardedSTM32H7_RCC.cs` `ResetCopies` (RMVF), the PWR guard (CR3) · limit · **the architect's**. RCC_RSR is "Reset by power-on reset only" (Table 65 p450), yet the held RMVF clears at any machine Reset, while PWR's Q6 keeps CR3's lower byte across it ("reset only by POR"). **My lean:** a system reset, as Q6 treats it; RMVF's held 1 should survive it as CR3 does.
- **1309-F19 · TVI-GPIO-OPENDRAIN refuses at configuration** · `GuardedSTM32_GPIOPort.cs` · limit · none · none (as ruled, 18:46Z item 4). With a pull-up and ODR = 1, both sides read the same level, so the refusal is broader than the divergence. Neither CI ArduPilot boot enters the state.
- **1309-F20 · Each guard carries its own copy of the path plumbing** (`Path`, the 12-argument `R`, the `AckRow` projection) · seven guards · process (unlabelled duplication, from the reduction pass) · label it, or let it go · the architect's. Renode compiles each overlay as one file, which looks like the reason, but no comment says so.

- **1309-F21 · A stale mutant anchor is found only when the mutant runs, and it stops the run** · `tests/mutants.sh`, `tests/mutants.tsv` · process · check every row's anchor (occurs exactly once in its file) statically, in `tools/tviburi-route`'s inventory or at the start of `mutants.sh`, and report a stale row as a failure of that row instead of aborting the shard · **the architect's** (a tooling item for a later work order). This stage moved text under six older mutants without noticing (above): its own mutant run named only its own rows, and the route job passed. CI would have failed the same way, 50 minutes into the shard, with half the mutants unrun.

- **1309-F22 · The budget job's spread residual, measured again** (the 2026-12-07T02:07Z ruling's residual) · `tests/1301/ci-memory.sh` on Furnace · limit (measurement) · the backlog's out-of-process sampler, raised in priority; not built here (ruled 17:50Z, and 23:51Z) · **the architect's**. Three runs of the job, all on this branch, each five boots a side, every one refused `spread` (more than 32,768 KiB between one side's boots), and none for a branch cost:
  - **g1** (`4d31c0b`, 21:31-21:33Z): main spans 758,072-793,328 KiB (35,256), refused; the branch within budget; medians −9.6 MiB.
  - **g2** (`08d7402`, 23:41-23:44Z): main spans 792,596-846,056 KiB and the branch 791,440-850,468 KiB, both refused; medians +4.6 MiB.
  - **b3** (`08d7402`, 23:49-23:51Z, load 8.91 at its start, the one re-run the 23:51Z ruling allowed): main spans 757,212-846,408 KiB and the branch 745,936-842,792 KiB, both refused; medians −86.4 MiB, which is only which side drew more low boots (main 3 high and 2 low, the branch 1 high and 4 low).
  - **The 30 peaks fall in three bands, not a drifting level:** about 746-764 MB (15 boots: g1 9, b3 6), about 791-794 MB (4: g1 1, g2 3), about 842-850 MB (11: g2 7, b3 4). b3 holds both the low and the high band, interleaved on both sides, so the move between g1 and g2 is the same bands drawn in different proportions, not the box's level changing between runs.
  - **Every boot's peak equals its VmHWM**, so each band is real RSS, as on 12-07.
  - **Load:** gate.sh records the load average only at a gate's start (g1 1.38, g2 3.58 at 21:38Z), so the load at g1's and g2's budget step was not recorded; b3 started at 8.91.
  - **The branch does not cause it:** main shows it on the same commit, in every run. Against 12-07's count (3 off-band boots in 100), no band is the norm here: 15 of 30 boots sit outside the largest band, and 4 in the 792 MB band alone. The sampler would show what each band holds.

### The architect's rulings on the findings (2026-12-21, the review of #100)

Quoted from the merge body of #100 (`137bea4`), so they are in the repository (`docs/process.md` §7).

- **1309-F3:** accepted. The TIM1 leg on ARR's value trigger meets item 1's purpose, since S5-11 dies on it. A path refusal is not the acknowledged record the gate counts.
- **1309-F14 (`RUL-18`):** the lean is accepted as the direction:
  - ruled once, for every guard;
  - a read is a `predicted-fault`;
  - a write is a `predicted-fault` unless it equals the held content (the 11-23 amendment).

  The four guards' work, their bench rows and `RUL-18`'s amendment form their own work order, after S7 and v0.3.0. The amendment is written when that work order is ordered.
- **1309-F15:** joins F14's work order, as the same class: a write that silicon ignores.
- **1309-F18:** the lean is accepted. `machine Reset` models a system reset, as Q6 treats PWR_CR3, so RMVF's held 1 survives it. It is a backlog fix and rides the next code change to the RCC guard.
- **1309-F20:** label it, with one comment per guard (Renode compiles each overlay as one file). It rides the next code PR that touches those guards.
- **1309-F21:** accepted, as a tooling item for the next work order: a static anchor check that fails the row, not the shard. Of all the backlog items, it is the cheapest with the most value.
- **1309-F22:** accepted as recorded. The out-of-process sampler is now first among the measurement items in the backlog. CI's budget job on #100 passed: its ten boots sat at 724-727 MB, with medians +0.2 MiB.
- **1309-F16 and F17:** backlog. F17's text fix rides the next code change to the USART guard.

### For the v0.3.0 notes (consumer-visible)

- **A firmware that passed can now refuse:** TVI-TIM-UIF, -CCIF, -PSC, -ARPE; TVI-RCC-RMVF; TVI-SPI-EOTC; TVI-I2C-RXIE; TVI-USART-STOP, -PARITY, -RXFNE; TVI-RCC-VOS for a clock tree the twin cannot compute; TVI-I2C-TIMING; TVI-GPIO-OPENDRAIN.
- **A firmware that refused with TVI-FLASH-WAIT for an uncomputable clock** now refuses with TVI-RCC-VOS at the same write (with a PWR guard).
- **Records' `access` gains `space`.** A flash record raised by an RCC or PWR write carries that instance's offset, not an absolute address. A reader that rejects unknown keys must take it.
- **The ledger's rows may carry `path`** (the rule where the row's wrong path is judged).
- **Bench row I1** (TVI-I2C-RESET) joins the `not run` list.

### Furnace ledger: S6a's prune (2026-12-07)

Deleted from `~/.cache/tvi-1309/s6a-*` (14 directories and `s6a-unit.txt`) and four 2026-12-06 `~/.cache/tviburi/spike.*` directories (S5's and S6a's gates): 48,593 files over 1 MiB that were not text evidence (cargo dep-graph and query-cache `.bin`, `.o`, release and check binaries, `tviburi-release.tar`, generated `Tviburi.cs`, ELFs). `du` 224.84 GiB → 59.59 GiB: **165.25 GiB freed** (`df` avail +169,301 MiB). Text evidence kept.

This stage's build output is under `/scratch/forge/tvi-1309c` (runs, gates, mutants); its prune is owed at merge, with its ledger then.

### Adversarial pass

Two parts.

**The mutants:**
- The stage adds 59 mutants, S6b-01..59 (S6b-01..08 MINC, earlier), and re-runs the twelve whose plants it moved: I207, HZ04, HZ05, PW34, I266, S5-05..11.
- **First run** (on `4bb86d9`): every one died but **S6b-47** (the enforcing chain's TVI-GPIO-OPENDRAIN call removed). `gpio-opendrain` ran port B recorded only. It gained an enforcing leg (`725ed14`).
- **Final run:** `480da88` (20:30-20:36Z, `TVIBURI_MUTANTS="S6b-01..59 I207-allowList HZ04-divp1Odd HZ05-divp1Zero PW34-vosNoClocks I266-fieldsSweep S5-05..S5-11" tests/mutants.sh`): **71 of 71 killed**, none alive. The reduction then re-anchored S6b-55 (`05f5db2`); the full gate below runs every mutant on the final head.
- **The first full gate** (`g1`, on `4d31c0b`) stopped its mutant half at the 650th of 1,368 runs: N33's anchor was no longer in the SPI guard. Six older mutants (N33, M35, TM22, HZ23, DX02, DX32) still named text this stage had moved (the EOTC block, the timer's recorded-mode chain, the RCC's `cfgUnknown` rule, `RefusedPair`'s new `space` argument). The final run above named only this stage's mutants and the twelve replants, so it never reached them. Each was re-anchored to the same edit on the moved text (`08d7402`); every row's anchor now occurs once (checked over the whole file), and gate `g2` ran them all. See 1309-F21.

**An independent read** of `git diff 38d4753 -- model/`, by a fresh reviewer given the code, the pages and the stock source, not this account. Its findings and what was done:

| # | Finding | Verified | Done |
|---|---|---|---|
| 1 | TVI-I2C-TIMING subtracted the filter delays from (SCLL + 1)(PRESC + 1), but the bus's tLOW is tSYNC1 + that, and tSYNC1 holds those delays plus 2–3 periods (p1971). The rule refused settings that meet p1954 (20 MHz, SCLL 6, the analog filter on). It also used DS12117's rev Y tAF (260 ns, Table 94 p188) on every revision, and tAF is a suppressed spike's width, not a delay | yes, p1971-1972 read | **fixed** (`8c1be82`): refuses only (SCLL + 1)(PRESC + 1) ≤ 2, where p1954 turns on the slope. The filters cancel, so the 260 ns and the kernel-clock lookup go. Plant and S6b-42..45 rewritten |
| 2 | TVI-RCC-VOS's trial did not take `cfgUnknown`. A PLLCFGR write changing PLL1RGE or PLL1VCOSEL while PLL1 feeds sys_ck passed, and `Pass` then made every bus clock unknown for good, so VOS was never judged again | yes | **fixed** (`725ed14`): `CfgUnknownAfter` shared by `Pass` and the trial; case `pwr-pllrge`, S6b-59 |
| 3 | A second EOTC recomputed TVI-SPI-EOTC's armed read as false (the stock count is already rewound), so the SR read passed | yes | **fixed** (`89a122a`): `\|=`; case 35 writes EOTC twice; S6b-56 |
| 4 | A half-word SR access at 0x12: the read refused UIF/CCIF it does not cover; a write of 0 there cleared the tracking while silicon's flags stay | yes | **fixed** (`1888cb1`): judged and tracked only at offset 0x10; `timer-paths` reads and writes 0x12 first; S6b-57, 58 |
| 5 | `pscActive` loads only at UG, not at an overflow update event (p1609). Enforcing never diverges, since PSC equals it whenever CEN = 1. In recorded mode, after one would-refuse, it stays stale until a UG, and later writes can record again | yes | **backlog**: 1309-F16 |
| 6 | TVI-USART-PARITY with M = 01 (9-bit frames, the parity bit in bit 8, Table 408 p2042): a TDR byte is sent whole on silicon, so the condition's "replaces the MSB" is wrong there. The frame gains a bit-time, which the stock TC already misses for every frame | yes | **backlog**: 1309-F17 |
| 7 | RCC_RSR is "Reset by power-on reset only" (Table 65 p450), but `ResetCopies` clears the held RMVF at any machine Reset | yes | **a question**: 1309-F18 |
| 8 | TVI-GPIO-OPENDRAIN refuses at configuration, though with a pull-up and ODR = 1 both sides read the same level | as stated | **as ruled**: 1309-F19 |
| 9 | The new VOS clause refuses a platform that declares no `hseFrequency` once sys_ck is on the HSE | yes (`rcc-hsesw-rec`) | **as ruled**: 1309-F5 |

The reviewer also checked and found correct: UIF/CCIF against STM32_Timer.cs L64, L132-136, L283-287; ARPE (L62, L363-368); RMVF's coverage and the 0x130 alias; EOTC's sampling before the stock write; RXIE (stock L344, L463); RXFNE's 18th byte (p2086); `UARTBase.Count`; MINC's path against DmaEngine.cs L50-185; `access.space` and `AcknowledgePath`.

### Reduction pass

Run by a fresh subagent over `git diff 38d4753..HEAD` (the four questions), each proposal checked here.
- **Removed:**
  - **One `Access` builder** in `Records` for every record's `access`. `Refuse` and the acknowledged record each had a copy, PC lookup included: one place now for the format F23 changed.
  - **TVI-I2C-TIMING's kernel-clock lookup, the 260 ns constant and `AnfoffBit`,** gone with the adversarial pass's correction.
  - **`i2c.sh`'s monitor-write helper,** defined once instead of in two cases.
- **Considered, not done:**
  - **Dropping the `null` from the 12-argument `R(…, page, null, "TVI-…")` in the five guards without computed rows.** The release's row parser tells a path from a computed-by list by position (11 arguments name the computing rules, 12 the path: `tools/tviburi-release/src/fields.rs` L108-133), so an 11-argument path would read as computed-by.
  - **One `Where(offset)` for the flash guard's `Space` and `Local`.** It saves nothing at the two call sites.
  - **A `PortName()` for the I2C guard's three "an I2C port" defaults.** Two lines; left.
  - **A shared module for the generators' four copies of the S6b path sentence.** It would add a module to remove three strings.
- **Reported, not removed:** each guard's copy of the `Row`/`AckRow` path plumbing (`Path`, the 12-argument `R`, the `AckRow` projection). Renode compiles each overlay as one file, so the copies look forced, but no comment says so.

Reduction pass (diff): −6 net (`05f5db2`; the TIMING correction, −6 more in the model, is counted with the adversarial pass) · 1 duplicate removed (the access format) · 1 dead path removed (TIMING's filter term) · 0 protected kept · 1 finding (1309-F20)

### Costs

- **Lines:** 37 files, +1,221 / −229 against `38d4753` before this FEEDBACK, 38 files and +1,491 / −229 with it (the brief's ceiling is about 2,500).
- **CI time:** nine new cases (`dma-minc`, `timer-paths`, `rcc-rmvf`, `i2c-rxie`, `i2c-timing`, `usart-frame`, `gpio-opendrain`, `pwr-pllrge`, and the `splitline` lint) and 59 mutants. Measured in the gate: the case half of the shard ran 21:39-22:23Z (44 min, every case), and the mutant half 22:24-23:41Z (77.5 min, 806 mutant runs). This stage's 59 mutants took about 5.2 min of that (summed from their logs' times; per-case times are not recorded, so the new cases' share of the 44 min is not separable).
- **Disk:** `/scratch/forge/tvi-1309c` holds 92 GiB of runs, gates and mutant trees. Pruned at merge, as S6a's was (above), with its ledger then.
- **Gate** (CI's five jobs, one run under the suite lock, on ``08d7402` (g2), after g1 on `4d31c0b``): 
  - **g1** (`4d31c0b`, 20:40-21:37Z, load 1.38 at the start): route passed (class=code, budget=yes); shard: every case passed, the mutant half aborted at run 650 of 1,368 on N33's stale anchor (1309-F21); budget refused `spread` (main, 1309-F22); budget-tests ALL PASS; enforcing ENFORCING PASS.
  - **g2** (`08d7402`, 21:38-23:48Z, load 3.58 at the start): route 21:38-21:39Z passed; shard 21:39-23:41Z, every case passed and ALL MUTANTS KILLED, 1,368 of 1,368 planned runs recorded (the six re-anchored rows among them); budget 23:41-23:44Z refused `spread`, both sides (1309-F22); budget-tests 23:44-23:46Z ALL PASS; enforcing 23:46-23:48Z ENFORCING PASS (HSI and HSE, `tviburi-check --expect` against the re-pinned counts, the three-guard plant refused).
  - **b3** (`08d7402`, budget only, 23:49-23:51Z, load 8.91): refused `spread`, both sides. The one re-run the 23:51Z ruling allowed; CI's budget job decides.
  - Fail-then-pass: the shard (g1 aborted, g2 passed, after `08d7402`). The budget job did not pass on Furnace in three runs.

## S7 — the bench (Q5), with 1309-F16, F17, F18, F20 and F21

### What this stage is for

The 2026-11-30 audit (F9, F13) found `predicted-fault` rules with no bench row, although `RUL-18` requires one of every `predicted-fault`. Q5 (quoted below) ruled the fix: each guard names its own `predicted-fault` rules, and the release checks those names against `model/bench-checks.tsv`. A text search cannot do the job, because a refusal's kind is often a variable. The stage also carries the five companions ruled on 2026-12-21. Ordered 2026-12-24 (the architect's kickoff, on the owner's go), off `main` `e759580`, rebased onto `a796956` (#103, docs only).

### What was built

- **Each guard's table.** All eleven guards declare `private static readonly string[] PredictedFaults = { … }` and pass it to `Records`. There are 26 rules in ten guards; DMAMUX's table is empty.
  - SPI 6: MODF, IOLOCK, CFG2-SPE, CFG1-SPE, ENABLE, KERNEL.
  - RCC 4: KERNEL, PLL, CLOCK, VOS.
  - DMA 4: EN, TCM, ROUTE, SHARED.
  - Flash 4: KEY, LOCK, WAIT, PROG.
  - GPIO 2: AF, PACKAGE.
  - PWR 2: VOS, SUPPLY.
  - Timer 1: LOCK.
  - I2C, USART and ADC: one KERNEL rule each.
- **The table at run time (`model/Refusal.cs`).** If a guard refuses a rule as `predicted-fault` but its table does not list that rule, `Records.Refuse` records it as `unmodeled`. The condition then gains "(predicted-fault, but <guard> does not declare it: no bench row, so unmodeled)". With every table complete, no record moves.
- **The release check (`tools/tviburi-release`).** It reads each guard's table and refuses the release when:
  - a declared rule has no row for its guard;
  - a guard has no table, or more than one;
  - a table entry is not a rule name in quotes;
  - a result is malformed;
  - a verdict is `refutes`.

  It never refuses a row with no result. A misspelt entry fails as a declared rule with no row.
- **The result format** (Q5). The bench file's ninth column, `not run`, becomes five columns: `board`, `date`, `firmware_sha256`, `read_back`, `verdict`. An unrun row is `- - - - unrun`. A run row needs a board, a `YYYY-MM-DD` date, 64 lowercase hex digits, a read-back, and `confirms`. The ledger's bench rows carry the five keys, and `LEDGER.jsonl`'s schema goes 2 → 3.
- **Eight rows, 38 → 46.** All are `unrun`, and each is keyed by the bit its existing case emits:
  - U3 `TVI-USART-KERNEL`, `RCC_D2CCIP2R.USART16SEL = 010`;
  - I2 `TVI-I2C-KERNEL`, `RCC_D2CCIP2R.I2C123SEL = 01`;
  - A1 `TVI-ADC-KERNEL`, `RCC_D3CCIPR.ADCSEL = 00`;
  - D2 `TVI-DMA-EN`, PAR written with EN = 1;
  - D3 `TVI-DMA-ROUTE`, `DMAMUX1_C0CR.DMAREQ_ID = 0`;
  - D4 `TVI-DMA-SHARED`, request 41 on two channels;
  - R13 `TVI-RCC-PLL` `PLLSRC` and R14 `TVI-RCC-PLL` `DIVM2`: the two `PLLCKSELR` branches, on S2's cases `rcc-pllsrcon` and `rcc-divmon`.

  The `rcc`, `dma`, `usart`, `i2c` and `adc` ledger cases pin them.
- **1309-F21.** Before any run, `tests/mutants.sh` counts the anchor of every row it will run. A row whose anchor is not in its file exactly once, or whose file cannot be read, prints `STALE <id> (<why>): not run`. It counts as not killed, and the run goes on. `shard.sh` counts `STALE` lines as runs. Test: `mutstale`.
- **1309-F18.** `ResetCopies` keeps `rmvfHeld`. `rcc-rmvf`'s read after `machine Reset` now records a third `TVI-RCC-RMVF`.
- **1309-F17.** With M = 01, `TVI-USART-PARITY`'s condition says silicon "frames 8 data bits with the parity bit as the ninth (M = 01)" (Table 408 p2042). `usart-frame` gains a TDR leg with CR1 = 0x140D.
- **1309-F20.** Each of the seven `Row` copies carries a four-line label (see 1309-F27).
- **1309-F16.** A `LimitReached` handler loads `pscActive` at an overflow's update event, unless UDIS = 1 (p1609, p1589). It is 3 model lines, plus a 13-line case, `timer-pscovf`, which has a UDIS = 1 leg. That is under the 30-line limit, so it is included.
- **Tests:** `adv-bench` (11 release fixtures and one Renode run), `mutstale` and `timer-pscovf`. **Mutants:** S7-01..21, without S7-04, which was dropped with the check it guarded: 20 in all.

### Rulings quoted

- **Q5 (2026-12-02T11:57Z,** quoted above under "Rulings quoted (2026-12-20)"): "Each guard declares its predicted-fault rules in its own table, and the release check compares that table with `model/bench-checks.tsv`. The result format: rule, board, date, firmware sha256, read-back, verdict. **Condition: the check refuses a rule with no row, never a row with no result.** A row may be `unrun`. v0.3.0's notes list every `unrun` row, B1–B4 among them, as waiting on a Nucleo with SWD."
- **The kickoff (2026-12-24):** "The rows the audit named: the six with no row … `TVI-RCC-PLL`'s two `PLLCKSELR` branches, each with a case; every `predicted-fault` rule S6b+S8 added, and S6b+S8's bench row I1." Then: "**Stop** if a case's verdict or rule changes beyond what a quoted ruling names, or if the guards declare a `predicted-fault` rule the audit didn't name and you can't give it a row." Neither stop was reached.
- **The companions:** 1309-F16, F17, F18, F20 and F21 as ruled on 2026-12-21 ("The architect's rulings on the findings", above). The kickoff adds: F21 "fails as that row; it never aborts the shard"; F18 "Give it a case and a mutant"; F16 "Include it only if it stays under 30 lines with its case".

### Predictions and what failed

`spike/1309/PREDICTIONS-S7.md` was committed (`08fbd8d`) before any measurement. Commits are named by their SHAs after the rebase onto `a796956`; each run named here was on the same tree before it.

| | Predicted | Measured | |
|---|---|---|---|
| P1 | 26 rules in ten guards, DMAMUX none | 26, as listed | held |
| P2 | Without new rows, the release refuses exactly the audit's six | Refused exactly DMA-EN, DMA-ROUTE, DMA-SHARED, USART-KERNEL, I2C-KERNEL and ADC-KERNEL (load 2.34; 45 GiB available) | held |
| P3 | 8 rows, **37 → 45**; R14 on DIVM1 with PLL1ON; **new** rcc cases `pllsrc` and `divmon`; S6b+S8 adds none | 8 rows, **38 → 46**: S6b+S8's I1 made 38. S2 had already added `pllsrcon` and `divmon`, which emit PLLSRC and DIVM2 (PLL2), so R13 and R14 are keyed to them and no case was added. S6b+S8 adds none | **failed twice**: the count, and the cases |
| P4 | Only `rcc-rmvf` moves (F18); the rcc, dma and usart ledgers move by design | As predicted. The `i2c` and `adc` ledger cases, which pinned no bench row, now pin I2 and A1 | held |
| P5 | 0 stale anchors on `main` | 806 rows, 0 stale on `e759580`. This stage's own edits then staled three older rows (below), and the new check found them | held |
| P6 | Neither ArduPilot boot changes | the gate's enforcing job: `ci-enforcing.sh` on the release built from `a3de453` (sha256:2a604cfd…, the same as `225cc6c`'s): Sentinel-02's HSI ELF and Sentinel-03's HSE ELF, from the tarball, every guard enforcing, each pass `tviburi-check --expect`; the plant is refused | **held** (g3). On `225cc6c` the job stopped first, at the consumer check (1309-F33), before any boot |
| P7 | About 400 lines | +384 / −92 over 27 files before this FEEDBACK | held |
| P8 | F16 fits under 30 lines | 3 + 13 | held |

The predictions file also said a stale row would print `FAIL <id>`. It prints `STALE <id>`, so that it cannot be mistaken for a test's FAIL line.

**Older mutants re-anchored:**
- **`N22-recordKind`:** its line now carries the downgrade. Re-anchored to it.
- **`S6b-17-timPscLoad`:** its text now also occurs in F16's handler. Re-anchored to the UG load's whole line.
- **`S6b-24-rccResetRmvf`** (deleting `rmvfHeld = false;`) is retired. F18 deletes that line on purpose, and S7-10 restores it as the inverse mutant.

N22 and S6b-17 were re-run on the new anchors and were killed by `conditions` and `timer-paths`.

### Measured

Each figure below was taken on `/scratch/forge/tviburi-1309s7`. The commands are `TVIBURI_SCRATCH=… TVIBURI_TESTS="…" tests/spike.sh <tree>` and `TVIBURI_MUTANTS="…" tests/mutants.sh`.
- **The affected cases on the working tree** passed: `rcc-rmvf`, `usart-frame`, `timer-pscovf`, `timer-paths`, `adv-bench`, the five ledger cases, `conditions`, `rcc-pllsrcon`, `rcc-divmon`, `timer-lock2`, `mutstale` and `unit`.
- **The mutants:** S7-01..21 (20 rows) were run on `b40c15d`, 08:55:43-09:00:13Z, at load 2.11 rising to 6.40 with 45 GiB available. **All 20 were killed, each by the check it names.** Each kill was read from its log's first FAIL and its run time; see 1309-F23 for why that matters:
  - the release mutants die at their own fixtures, in 21-22 s each;
  - the model mutants die at their case, in 5-6 s;
  - the harness mutants die at `mutstale`.
- **The gate:** CI's five jobs in one run under the suite lock (`/scratch/forge/tvi-1309s7/gate.sh`), on `225cc6c` (g2, all five), then `a3de453` (g3: route, the budget and enforcing, after 1309-F33's fix; the shard was not re-run, as no shard case runs `consumer-verify.sh`): route passed (585 tracked files, 0 failures; class code, budget yes). The shard recorded 1390 of 1390 planned: every case passed and all 825 mutants were killed. The budget's own tests: ALL PASS. Enforcing failed on `225cc6c` (1309-F33) and passed on `a3de453`. **The budget refused on spread both times**, on main's boots as well as the branch's (main's peaks spread 41.9 and 47.5 MiB, the branch's 53.0 and 51.9 MiB, over the 32 MiB it must resolve; medians −29.7 MiB, then +1.0 MiB). That is the known background-GC banding. Having had its one re-run, the budget is CI's to decide.

### Findings

These continue the numbering after 1309-F22. Each gives the finding · where · type · recommendation · decision.

- **1309-F23 · The F21 change emptied every mutated file, and its test passed anyway** · `tests/mutants.sh` at `e80fd5c` and `5d7d8ff` · defect (the builder's own, caught in this stage before any push) · fixed (`8ef4ebc`) · none.
  - **The fault.** The apply step became `open(p, "w").write(open(p).read().replace(o, n))`. Python opens the file for writing, which truncates it, before it reads. So every mutant built an empty file, the build failed, and the mutant read as "killed".
  - **How it was found.** The first run of this stage's 13 mutants "killed" them all in about 2 s each, and the release mutants all died at `adv-bench`'s first fixture. A C#-only mutant failing every release fixture gave it away.
  - **The fix.** Read first, then write. `mutstale`'s live row now edits the plant `splitline` reads, so a mangled apply fails `splitline` and shows as killed, not ALIVE. S7-14 restores the bad line and dies at `mutstale`.
  - **The reach.** No run on `main` was affected; `main`'s apply step reads first. **A mutant run's "killed" was trusted here only after reading which check killed it.**
- **1309-F24 · A `refutes` verdict stops the release** · `tools/tviburi-release/src/main.rs` `bench_rows` · scope (the builder's addition) · ratify, or make `refutes` legal and send it to the notes · **ratified, 2026-12-24T09:53Z:** "a `refutes` result stops the release. A bench row that refutes a `predicted-fault` rule means the guard predicts the chip wrongly, and shipping it would ship a known-wrong guard."
  - Q5 says only "refuses a rule with no row, never a row with no result". The lean is that a refuted row means the rule's kind, or its acknowledgement, is wrong, which is `RUL-18`'s "confident wrong answer", and needs a ruling before it ships.
  - It applies to the rows for `unmodeled` and acknowledged rules too (U1, U2, P1, P3, R11).
  - No row is run, so nothing is refused today.
- **1309-F25 · The table also acts at run time** · `model/Refusal.cs` `Refuse` · scope (the builder's addition, stated in the predictions) · ratify · **the architect's**.
  - Q5 asks for a release check. Without the run-time half, a guard could refuse a rule as `predicted-fault` that its table omits, and the release would never see it, since the kind is often computed.
  - With it, such a refusal is recorded `unmodeled` and says why, so a missing table entry cannot ship a `predicted-fault` with no row.
  - Test: `bench-undeclared` takes CFG2-SPE out of SPI's table and runs `conditions.resc`. S7-02 dies there.
- **1309-F26 · The check is by rule, not by branch** · the release check · limit · backlog: a branch-level table, if wanted · the architect's.
  - The release checks (guard, rule) pairs, as Q5 says, so a new `predicted-fault` branch of a rule that already has a row passes unseen.
  - Today `TVI-DMA-EN` has three branches: PAR (D2), FCR (the `fth` case, p667) and CR (`enoff`), and D2 covers PAR only.
- **1309-F27 · F20's premise: the copies are not forced** · the seven guards' `Row` classes · backlog · a reduction work order: one `Row` beside `AckRow` in `Refusal.cs` · **the architect's**.
  - The ruling says each overlay is compiled as one file. But the release joins `model/` into one `Tviburi.cs` (`tools/tviburi-release/src/main.rs` L5, L44), and every guard already uses `Records` from `Refusal.cs`. So one shared `Row` would compile.
  - The label says so. The independent reviewer read the same and agreed.
  - Merging would remove about 43 lines × 6 copies, plus the 28 label lines.
- **1309-F28 · The bench text the adversarial pass corrected** · `model/bench-checks.tsv` · defect (fixed, `b40c15d`) · none.
  - **A1** converted VREFINT on ADC1. VREFINT is ADC3's VINP[19] (p925) and needs VREFEN, so as written the procedure could not run. It now converts any ADC1 channel preselected in `ADC_PCSEL`.
  - **U3** judged on ISR.TC "stays 0". TC is 1 at reset (p2091) and a TDR write clears it (p2089), but no page says whether that write clears it with no `usart_ker_ck`. U3 is now judged by the TX probe alone, and TC is read for the record.
  - **R14**'s quote is now verbatim (p398, "when PLL2 is enabled (PLL2ON = '1')"), and MCO2PRE is spelled `1010`.
  - **The header** no longer says every row runs on SPI1.
- **1309-F29 · Parts of three new rows are from memory, and marked so** · U3 (the TX header pin), R14 (PC9 in AF0 for MCO2), D4 (its `confirms`) · limit · the bench pass confirms them · none.
- **1309-F30 · The old bench wording outside this stage's files** · `docs/roadmap.md` L127 ("Bench row R11 …, not run"), and `spike/1309/RESULTS.md` L50 ("37 rows … all 'not run' … refuses any other result") · process · the roadmap is protected, so this is for the architect's next docs PR. RESULTS.md is S1's spike record and stays as it was · the architect's.
- **1309-F31 · F16 ignores the repetition counter** · `model/GuardedSTM32_Timer.cs` L70 · limit · none.
  - With TIMx_RCR = N, the update event comes every N + 1 overflows (p1544), but the handler loads at every overflow.
  - REP is allowed only at 0, so this is reachable only in recorded mode after a would-refuse. The stock model ignores REP for its own ARR reload too.
- **1309-F32 · `GuardedSTM32H7_RCC.cs` L861 paraphrases p398** ("when PLLx is enabled") · nit (from before this stage) · fix it with the next RCC change · none.
- **1309-F33 · Schema 3 broke the consumer's binding check, and the shard could not see it** · `spike/2100/consumer-verify.sh` L44 · defect (the builder's own, caught by the pre-push gate's enforcing job on `225cc6c`) · fixed (`a3de453`) · **the architect's, for Aethelgard**.
  - The check compared the ledger's first line with `"schema":2` exactly, so `ci-enforcing.sh` refused S7's release: "LEDGER.jsonl's first line does not name the release". `release.yml` runs the same check, so the merge commit's release job would have failed too.
  - No shard case runs `consumer-verify.sh`. Only the enforcing job and the release job do.
  - **Aethelgard has the same exact-match literal** on its `main` (`5ffbdc67`): `container/check-tviburi.sh` L57 and `crates/aethelgard-twin/src/tviburi.rs` L131 (and the test at L249). It reads no bench key. So the Aethelgard PR that pins v0.3.0 must also change those literals to 3, or its binding check refuses the release.

### The architect's rulings on S7's findings (2026-12-24, the review of #104)

Quoted from the merge body of #104 (`ddeaad6`), so they are in the repository (`docs/process.md` §7).

- **1309-F24:** ratified 09:53Z. A `refutes` result stops a release.
- **1309-F25: ratified.** An undeclared `predicted-fault` is recorded `unmodeled` at run time. It is the run-time half of the release check, it fails safe (a kind can only be demoted, never promoted), and its condition says why.
- **1309-F26: accepted as a limit.** The check works by rule, not by branch, so TVI-DMA-EN's FCR and CR branches stand on D2's PAR row. A bench row per branch goes to the backlog, for when the bench runs.
- **1309-F27: accepted.** F20's premise was wrong: the `Row` copies are not forced. The labels say so. Merging them is a reduction for its own work order (backlog).
- **1309-F30:** the roadmap's stale bench wording is fixed with this quote.
- **1309-F33: accepted, and it is Aethelgard's.** The ledger is now schema 3, and Aethelgard's binding check matches `"schema":2` exactly (`container/check-tviburi.sh`, `crates/aethelgard-twin/src/tviburi.rs`). Aethelgard's v0.3.0 pin PR must change that literal. It is recorded in Aethelgard's roadmap.
- **CI's budget on #104** refused once on spread, on main's boots, and passed on its one re-run (+0.5 MiB). In the first run, every boot's VmHWM sat within 4.7 MiB on both sides, while the sampled peak read up to 31 MiB under it. The judge was refusing the sampler. Judging on `max(peak, VmHWM)` is the next work order's first item.

### For the v0.3.0 notes (consumer-visible)

- **The ledger is schema 3.** A bench row's `result` ("not run") is replaced by five keys: `board`, `date`, `firmware_sha256`, `read_back` and `verdict` (`unrun`, or `confirms` once run). A reader of schema 2's `result` must change, and so must a check of the first line's exact text: Aethelgard's two (1309-F33).
- **Eight bench rows join the `unrun` list:** U3, I2, A1, D2, D3, D4, R13 and R14 (46 rows, all `unrun`).
- **A refusal of a `predicted-fault` rule its guard does not declare is recorded `unmodeled`, saying so.** No such refusal exists in this release; every guard declares all its rules.
- **The release refuses a bench row whose verdict is `refutes`** (1309-F24, ratified 2026-12-24T09:53Z).
- **RMVF's held 1 survives `machine Reset`** (1309-F18). A firmware that leaves RMVF = 1 now also records `TVI-RCC-RMVF` at a read after a machine Reset.
- **`TVI-USART-PARITY`'s text names 9-bit frames** (1309-F17).
- **In recorded mode, an overflow's update event loads the prescaler** (1309-F16). After a `TVI-TIM-PSC` would-refuse, a later CEN no longer records again once the counter has overflowed.

### Adversarial pass

**The mutants.** Twenty, S7-01..21; S7-04 was dropped with the check it guarded (see the reduction). All were killed by the check each names (above). The first run of 13 was void (1309-F23).

**An independent read** of `git diff e759580..8ef4ebc`, by a fresh reviewer given the code, the pages, the stock source and the rulings, not this account:

| # | Finding | Verified | Done |
|---|---|---|---|
| 1 | The anchor pre-check runs under `set -e`, so a row whose file is gone (or whose escape is bad) aborted the whole run before any row | yes, by reading | **fixed** (`b40c15d`): each row's count is caught and printed as that row's reason; `mutstale` plants a missing-file row; S7-15 |
| 2 | A1's VREFINT on ADC1 | yes, p923, p925 | **fixed**: 1309-F28 |
| 3 | U3's TC judge | yes, p2089, p2091 | **fixed**: 1309-F28 |
| 4 | The header's "SPI1", R14's MCO2PRE and its quote | yes, p398 | **fixed**: 1309-F28; L861's copy is 1309-F32 |
| 5 | `refutes` stops the release, beyond Q5's words | yes | 1309-F24 |
| 6 | Of the release's checks, only the sha256 had a fixture: the date, board, read-back, missing-table and unquoted-entry checks had none, and "named elsewhere" catches only a typo | yes | **fixed**: five fixtures, S7-16..20. The duplicate and "named elsewhere" checks were removed: a typo already fails as a rule with no row (`bench-table` now expects that) |
| 7 | By rule, not by branch | yes | 1309-F26 |
| 8 | F16 ignores RCR; no case sets UDIS = 1, so `if(true)` survived | yes | RCR: 1309-F31. **UDIS leg added** to `timer-pscovf`; S7-21 |
| 9 | F17's RDR text said "sends"; "a bit-time short" means nothing against the stock TC | yes (stock `STM32F7_USART.cs` L372-378) | **fixed**: "frames"; the clause removed |
| 10 | Kills at `e80fd5c` and `5d7d8ff` prove nothing | yes | 1309-F23; every kill above is on `b40c15d` or later |
| 11 | The v0.3.0 notes | — | above |
| 12 | F20's comment contradicts the ruling's premise; the builder's claim is right | yes | 1309-F27 |

The reviewer found correct:
- **The tables.** Every site that can refuse `predicted-fault` names a rule in its own guard's table, including the computed kinds: DMA L552, 700/716, 787; Flash L399, 442; PWR L175 via `Exceeds` → PWR L511 and RCC L1099; SPI L438, 459, 523, and the `Branch` at L698. No guard's `Records` refuses another's rule.
- **The rows.** Every bench bit equals the bit its case emits. The new rows' citations and the selector encodings are right.
- **The mutants.** Each anchor occurs once. The STALE handling in `mutants.sh` and `shard.sh` is right.
- **F18 and F16.** F18's reach is right (`ResetCopies` is called from the constructor and `Reset()` only). F16's overflow comes within the case's 1 ms.

The reviewer also claimed that `spike/1150`'s `new Records(…)` no longer matches. **Not so:** that spike has its own `Records`, in namespace `Tviburi1150`.

### Reduction pass

Run by a fresh subagent over `git diff e759580..HEAD` (the four questions). Each proposal was checked here.
- **Removed:**
  - **The duplicate and "named elsewhere" table checks** (the adversarial pass). A misspelt entry already fails as unbenched.
  - **The eleven copies of the table's 3-line comment,** now one line each; the explanation lives once, at `Records`' `predictedFaults`.
  - **Two release doc comments** that restated the bench header and a check that no longer exists.
- **Considered, not done:**
  - **Deriving the table from the refusal sites.** About 12 of the 26 rules take a computed kind, so the release would have to follow C# data flow, and a miss would under-declare silently. The table is smaller.
  - **Dropping `bench-norow`,** since `bench-table` reaches the same branch. Kept: `bench-norow` is the ruling's own case, a real rule losing its row.
  - **Folding the anchor pre-check into the apply step** (about −12 lines). That loses F21's "before any run" and the per-row reason.
  - **Making `predictedFaults` optional** to drop DMAMUX's empty table. That loses "declared exactly once".
- **Reported, not removed:** the seven `Row` copies (1309-F27).

Reduction pass (diff): −24 net in `6676ac5` (comments), plus the two checks removed in `b40c15d` · 1 duplicate removed (the table's comment) · 2 dead checks removed · 0 protected kept · 1 finding (1309-F27)

### Costs

- **Lines:** 27 files, +384 / −92 against `a796956` before this FEEDBACK.
- **CI time:**
  - **Cases:** `adv-bench` (11 release builds and one Renode run, about 25 s), `mutstale` (host only, seconds) and `timer-pscovf` (one Renode run, about 5 s).
  - **Mutants:** 20, 4.5 min in the run above. The release mutants take about 21 s each, since each runs all of `adv-bench`.
- **Disk:** `/scratch/forge/tvi-1309s7`, 46 GiB, of which 40 GiB is the shard's spike directory. Pruned at merge.
- **Gate:** g2 09:01–11:50Z: route under a minute (load 5.35), the shard 2 h 43 min (load 10 to 14 from the other builders' runs), the budget 3 min, its tests 3 min, enforcing under a minute to its failure (load 8.28, 45 GiB free). g3 11:51–11:56Z: the budget 3 min, enforcing 2 min (load 11.66 to 16.57, 44 GiB free).
