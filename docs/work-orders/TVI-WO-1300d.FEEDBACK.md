# TVI-WO-1300d FEEDBACK

Builder: the TVI-WO-1300d builder, 2026-12-01.
- **Stage (1):** measured and stopped (`spike/1300d/PREDICTIONS.md`, `RESULTS.md`), ruled at 05:16Z.
- **Stage (2):** built as four PRs, since 2a was split at the 600-line flag (accepted 06:06Z):
  - #79, (1) and 2a1, the guards (merged as `7134351f`);
  - #80, 2a2, the restatement shipped and made independent (merged as `88f9d87`);
  - #81, 2b, F11 (merged as `c1f20f7`);
  - #83, 2c, F14 and F8, with this file (merged as `d9e9c1a`).
- **The release v0.2.0** (`RUL-09` (e)) is built on `d9e9c1a` with `ci/release.sh all`: two builds byte-identical, `verify` passed. The release hash is `sha256:1d09237f8d089ce0dcc05ac0ac7ce2c01eae57768fd50c39ead5474d2ee75091`, and the tarball's sha256 is `a85c7f05…f259`.
  - Its notes are `docs/releases/v0.2.0.md`, in its own PR.
  - The release job's dispatch is the architect's; the tag waits on Scotty.

## 1. What was built, against the work order

| Item | Where | Evidence |
|---|---|---|
| **MCO1/MCO2** | #79 | `MCO1` 000–100 and `MCO2` 000–101 by p391, served from the guard's copy. `TVI-GPIO-MCO` at PA8/PC9 AF0. The select alone is silent. Bench row G3 |
| **USART6 and UART4/5/7/8 on the one query; requests 71 and 72** | #79 | `usart-kernelports`, `usart-hzport`, `dma-usart6`; 16 mutants |
| **Sentinel-03's HSE ELF (`ffec68c5`) guarded: no `TVI-RCC-FIELD` on `MCO1` or `USART6EN`** | #79 | `spike/1300d/out/acceptance-r5-full.txt`. The refusals it does raise are all the DShot seam, the next work order's: `DIER.UDE`, `DCR.DBL`, `TIM1_UP`, `DMDIS` |
| **The MAVLink loss** | (1) | The consumer's DMA model breaks RM0433 Rev 9 §15.3.16 p654. Reproduced, traced, and patched on scratch copies (`RESULTS.md` §1). Tviburi changed nothing (ruled) |
| **The ten restate files shipped (MANIFEST format 3), made independent; a one-byte edit fails the binding** | #80 | `manifest`, `verify` G, consumer-verify-test `restate`, planted P5; mutants R34–R37, G28 |
| **The subset contract** | #80, #81 | The MANIFEST's `restatements` line: the core, then any units. Each witness names its live rules, on `end` (F11), and `tviburi-check --expect` holds a run to the set (`dmamux-f11full`, `-f11dma`, `-f11stock`; LV01–LV06) |
| **F14: stdin held on a pipe in every harness** | 2c | `scripts/renode-held`; 20 launch sites; the `held` case and HD01 |
| **F14: the budget re-measured, its self-test re-run, a spread refusal** | 2c | `spike/1300d/out/budget-2c.txt`. Main 586,888 against branch 591,348 KiB; spreads 8.1 and 5.8 MiB. The self-test on the final tree: the planted 64 MiB reads +64.3 MiB (main 585,112, plant 650,948 KiB) and is refused by `budget` alone |
| **F8: an enforcing ArduPilot boot in CI and release.yml, HSI and HSE, from the tarball, judged by tviburi-check** | 2c | `tests/1301/ci-enforcing.sh`; `spike/1300d/out/enforcing-2c.txt`. HSI and HSE each PASS on 34 instances; the plant is REFUSED, naming RCC, DMA and GPIO |
| **Every Phase 1 gate case** | each PR | CI's whole suite on each PR. On Furnace: before #79, 272 tests (its five families and the gate's general cases); before #80, the whole acceptance group (511), then 183 after its fix; before #81, 54 targeted tests; before 2c, the whole acceptance group (514 tests; all pass but `held`, whose first scan matched `tests/mutants.tsv`'s own HD01 row. Since the fix it passes, and so do `witnessed`, both F11 cases, WT01 and HD01 on the final tree) |

## 2. Findings

**F1. The MAVLink loss is the consumer's (for Aethelgard's FEEDBACK).**
- **The defect:** on an unpaced stream, `AethelgardSTM32DMA` sets no TCIF at a software suspension, and keeps its hidden `dataOffset` across it (p654).
- **Why it shows only here:** ArduPilot ends every receive frame that way at the USART's IDLE. Tviburi's USART guard models IDLE (p2090) and stock Renode's doesn't, so only this pair showed it.
- **Measured:** 870 of 934 bytes landed past the 64-byte buffer. Both halves of p654 are needed: TCIF alone gave 347 B, the offset alone 719 B, both 8,238 B and 7,360 DShot transfers.

**F2. Renode's `TryGetByName<T>` throws `InvalidCastException`, not false, when the name holds another type.**
- **Found by** `dmamux-f11dma`, where a stock `dma1` sits under the name.
- **Fixed on the `live` path** (#81, after the architect's review): every lookup by name goes through `Records.Named<T>`, which looks up by `IPeripheral` and casts. Its places are the DMAMUX's `DmaItem`, the USART/I²C `RccItems`, and the ADC's and SPI's `rcc`.
  - A stock rcc with a guarded usart1 and adc3 starts and reports `rcc=none` (`dmamux-f11stock`). LV06 restores the typed lookup and is killed.
- **Pre-existing, the same shape, in the guards' runtime paths:** the USART, I²C, SPI and ADC guards' `TryGetByName<GuardedSTM32H7_RCC>("sysbus.rcc")` at an access. It would crash Renode on a platform whose `rcc` is stock. That fails closed (no end record), and `rcc` is core. Ruled `TVI-WO-1309`'s backlog.

**F3. A second source on one pin, even a cancelled one, puts Renode's OR combiner between a timer and the port.**
- The GPIO guard's source lookup then misses the timer.
- **Found by** the full suite (`gpio-afenter`, `-afenterhigh`, `-afout`, `-afentern`) after a probe had read the routes as identical: my probe's dump followed combiners through.
- **The fix:** TIM1's and TIM8's outputs into the ports are the timer unit's alone. A platform without that unit routes its own.

**F4. An APB enable at reset is refused on a PWR-guarded platform (`TVI-RCC-VOS`).**
- The PWR guard holds VOS3, and the APB's clock is judged against that scale's limit (DS12117 p210).
- **Found by** F8's first plant: a monitor write of `USART1EN` before any firmware ran.
- ArduPilot raises VOS before it clocks the buses, so its boots pass. The plant now clocks only AHB peripherals. Worth a line in the consumer's notes.

**F5. The budget measured a harness artifact, as the audit said.**
- With stdin held on a pipe, the budget's boot peaked at 584–591 MiB, against 997–1,078 at `/dev/null` (`RESULTS.md` §6).
- The 64 MiB plant now stands well outside a spread of 6–8 MiB (the self-test read it as +64.3 MiB).
- **The cap question** (1.5 GiB back toward 1 GiB) is the architect's, with Scotty and Aethelgard's `RUL-13`.

## 3. For Aethelgard

- **F1 above:** model p654's suspension on every stream.
- **Format 3:** `container/check-tviburi.sh` (its port of `consumer-verify.sh`) must accept 14 members and bind each `file` line.
- **The restatements:**
  - Load the core (`rcc`, `gpio`, `dmamux`) first, then any units.
  - A platform's own cancel of a stock instance goes after the core. Before it, the rcc core's registration re-declares the instance: E39, measured.
  - Leave a unit out rather than edit a file. 4417's RCC-skip awk and GPIO `sed` are no longer needed.
  - Without the timer unit, route your own TIM1/TIM8 outputs (F3).
- **`end` gains `live` (additive):** `records::judge` must accept the field. `--expect` is how a subset run is told from the full set.
- **The HSE ELF:** Tviburi's F8 pins `fc09d3d6` (the committed hwdef at `3ac0c729`), not `ffec68c5` (the generator at `294e1071`).
- **The consumer's memory cap** can return toward 1 GiB with stdin held on a pipe (F5).

## 4. For TVI-WO-1309

- Request 72 is acknowledged unpaced, as 42 and 46 are (ruled Q2). It is a path 1309's non-failing record must cover.
- Bench row G3: whether `MCOxPRE` = 0000 stops the output. Until it is run, `TVI-GPIO-MCO` refuses whatever the prescaler holds.
- Our board's live set says `pwr=none` for `rcc` and `flashController` (F4 of the audit), and `kernel=none` for `i2c3` (the query does not cover I²C3).
- F2's `TryGetByName<T>` pattern in the guards' runtime paths (the `live` path is fixed).
- **`scripts/renode-held` needs a trap** (the architect's review of #83): kill the writer and remove the `held.*` directory on exit.
  - As built, a run outside a container leaves both behind. The writer dies with the container, but the directory stays in `$TMPDIR`. One was found in Furnace's `/tmp` from my host test and removed.

## 5. Outside the named fence

These were needed, and are named here so the architect sees each:
- **`spike/2100/consumer-verify.sh`, `-test.sh` and `planted.sh`** (#80): the binding check of the ten new members. The release ships the check's contract; these are its plants.
- **`tests/ci/citations.tsv`** (#79, #80): a citation added for the predictions, and a stale one removed.
- **`.gitignore`** (#79, the architect's fix): bytecode untracked.

## 5a. Backlog rows (ruled)

- **F14's reach** (ruled (b), 2026-12-01): `spike/` launch sites that still give Renode `/dev/null` stay as backlog rows:
  - `spike/2100/consumer-boot.sh` (`</dev/null`, line 37);
  - `spike/1150/harness`: `replay-ap.sh`, `run-reset.sh` and `run-cases.sh` (`< /dev/null`), and `run-retype.sh` and `run-console.sh` (no redirect: the container's stdin);
  - `spike/1100/harness/replay.sh` (no redirect).
  - None runs in CI or the release.
- **The armed run** (`spike/1205/harness/replay-armed.sh`, which runs `spike/1100a/harness/inner.sh`) is not among them. Measured after the ruling, it boots the tree's own `tests/1301/replay-1301.sh`, which 2c holds.
  - Its peaks fell from 4,250,748–4,414,288 KiB on main to 645,500–646,564 KiB on 2c, with 0 records on both sides (`spike/1300d/out/armed-2c.txt`).
  - **Any re-measure of the guarded boot's memory,** which is Scotty's open question on the 1.5 GiB cap, must use the held stdin. On it, the guarded armed run peaks at about 0.62 GiB.
- **The release version.** The work order's "(or the version `RUL-14`'s release rule gives)" named no rule: `RUL-14` is about languages. The architect has since written one, `RUL-09` (e) (#82). It makes format 3 v0.2.0, and the release notes cite it.
- **The armed run's rows** (`spike/1205/harness`, `spike/1100a/harness/inner.sh`) were ruled backlog and are dropped, by the architect's acceptance (2026-12-01T10:42Z) of the measurement above.

## 6. Adversarial pass (the work order's §5)

- **MCO1 allowed by widening without a page for each value:** each allowed value is named with its source on p391, and the reserved values refuse (`rcc-fields`, C40, C41).
- **USART6 by a special case:** it is one row in the same `Clocked` table every USART uses (US64–US68, each killed by its port's record).
- **The MAVLink loss blamed on the consumer without a reproduction:** the trace shows the address the consumer's model writes against p654's, and the patches show which change restores the link.
- **A restate file in the tarball that doesn't match its `source` line, and a check that still passes:**
  - the `file` line and the `source` line hash the same bytes (R34);
  - one edited byte fails `verify` (G, R36), `consumer-verify` (`restate`) and `ci/release.sh verify` (P5);
  - an eleventh file the release does not name is refused (R37).
- **Beyond the list, also tried:**
  - a subset (the DMA unit left out) checked against the full set (fails, by name: `f11dma`);
  - a Renode launch on `/dev/null` (the `held` case, HD01);
  - a planted refusal in three guards in the enforcing boot (refused, by name);
  - an `end` with no `live` under `--expect` (fails: the unit test).

## 7. Reduction pass

- **Cut:** the live-item table copied in `ci-enforcing.sh` and in `dmamux.sh`'s F11 case, now one home, `tests/1301/live-items.sh` (−18 lines).
- **Gone with the core/unit split:** the DMA restatement's dead `dmamux1:` block (the audit's subtraction row) and the DMAMUX restatement's fixed `tviburiDma1/2` lines.
- **Proposed, not done (outside the fence):** `spike/2100/consumer-boot.sh`, `consumer-platform.py` and `consumer-argv.py` (the audit's 576 lines). `ci-enforcing.sh` now does what `consumer-boot.sh` rehearsed, in CI.
- **Kept, with reasons:**
  - The budget's GPIO-only would-refuse count still rejects a boot from the memory median. F8 no longer leans on it as the claim, but removing it changes the budget's acceptance, which is the budget's own work order's to decide.
  - The inline held pipe in the two replays duplicates `scripts/renode-held` on purpose: those harnesses run on main's tree too, which may lack the script.

## 8. Process notes (mine)

- **2a1's first push left three mutant rows anchored on text 2a1 had changed** (G21, DM25, HZ14). It's caught and fixed. The anchor sweep now runs before every push.
- **The first HSI ELF build ran at the image's `nproc`** (20 jobs). It's `--cpus 6` since.
- **A queued test run would have wiped a running run's snapshot** (one shared directory). It was stopped before it did; each run now has its own.
- **Three wait loops used `pgrep -f` on a string in their own command line** and never ended (the self-match CLAUDE.md warns of). They were stopped.
- **`scripts/renode-held`'s first form deadlocked.** Its writer opened the FIFO write-only, which blocks until a reader comes, while still holding the caller's `$(…)` pipe. So Renode never started, and the suite hung at its first runner case.
  - My earlier green runs hadn't exercised it: the probe made its pipe inline, and the replays make their own.
  - Now the writer drops stdout first and opens the pipe read-write, which never blocks.
