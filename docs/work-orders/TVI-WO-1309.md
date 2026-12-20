# TVI-WO-1309 — a guarded pass that means what it says: pins checked at every bus start, PLLs in range, PWR on our own board, a record wherever the twin knows it differs, and a bench row for every predicted fault

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main`, named in the kickoff, after `TVI-WO-1300d` merges.
**Branch:** `wo/tvi-1309-coverage`.
**Author:** Claude (co-architect) · **Builder:** strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-11-30 from the independent audit, ruled by Scotty the same day. **Cadence:** a measurement and a stop, then stages, then a release.

**Why now.**
- The 2026-11-30 audit (`docs/reviews/2026-11-30-fable-audit.md`, its response beside it) found four ways a guarded pass overstates what was judged. Each becomes a false pass the day a consumer gates on Tviburi.
- **Aethelgard's guarded opt-in (`AET-WO-4417` stage e) waits for this work order.** Until it lands, a guarded verdict on Sentinel-02 would claim more than the guards checked.

**The findings.**
- **F2:** no SPI, I²C or USART start asks which signal its pins carry. `WhichSignal` (`GuardedSTM32_GPIOPort.cs:143`) has no caller outside tests. SPI1 enabled with PA5–7 left analog transfers with zero records.
- **F3:** a PLL configured outside RM0433's ranges counts as running (`GuardedSTM32H7_RCC.cs:1079-1085`). The planted input is HSI, `DIVM2` = 32, `DIVN2` = 3 (VCO 8 MHz), `PLL2ON`, `DIVP2EN`, `SPI123SEL` = 001, then SPI1 start: no record.
- **F4:** with no PWR guard, `TVI-RCC-VOS` and `TVI-RCC-DBP` don't run, and the flash guard judges at VOS1. Tviburi's own board has no PWR guard, because its planted firmware breaks DS12117 p210 (`docs/roadmap.md:170`). Fix the firmware, don't leave the guard off.
- **F5–F7:**
  - 1,583 of 1,982 fields above the cut pass with no record;
  - 143 rows are `stock-wrong`, and 129 of them accept any value;
  - "acknowledged by name" is keyed by value, so any firmware gets it.
  - The worst case: DMA memory-to-peripheral with `MINC` = 0 and `NDT` > 1 sends the item once and then zeros, where silicon repeats it.
- **F9:** eight `predicted-fault` rules have no bench row, all 36 rows that exist read "not run", and the release tool refuses any other result.
- **With them:** F12 (fields the ledger calls judged that are only stored), F13 (untested `TVI-RCC-PLL` branches; no `machine Reset` case for the I²C or ADC guard), F23 (record offsets).

**Grounds.** Northstar invariants 1, 5 and 6; §3.1 (no firmware passes "because of who wrote it"); `RUL-18` (a wrong predicted fault is "a confident wrong answer"). Every modelled behaviour cites RM0433 by revision and page.

> **What this is.**
> - **(1) Measure first,** predictions in `spike/1309/PREDICTIONS.md`.
>   - Reproduce F2, F3 and F4 with the audit's planted inputs.
>   - **The pin query (F2):** for each SPI, I²C and USART start, which signals it needs, by DS12117 Table 9. Refuse a start with a required signal on no pin (`unmodeled` where the manual is silent).
>   - **PLL ranges (F3):** RM0433's VCO and reference ranges by page. Refuse at `PLLxON` when they fail.
>   - **PWR on the board (F4):** what in `firmware/flash.rs` breaks p210, the fix, and the board with `pwr` restated and named in `scripts/guards`. Alternatively, rule a `pwr: guarded|none` witness field that a consumer can demand.
>   - **A third record kind, non-failing** (the auditor's addition 1; F5–F7). Name it, for example `acknowledged`. It is emitted once per field the first time a `stock-wrong` or acknowledged path is taken, with the value, the rule and the row. Measure how many a real ArduPilot boot emits.
>   - **Narrow each acknowledged row** to the values `1206` read, and make each "unaffected" precondition a guard predicate, starting with `MINC`. Count how many rows move.
>   - **Bench rows (F9):** a result format, and a release check that refuses a `predicted-fault` rule with no row. Which rows can be run on the Nucleo now (B1–B4)?
>   - **Stop** with the table, the staging (each stage green alone, under about 600 lines) and your leans.
> - **(2) Build to the ruling.** Each rule comes with a planted firmware, and each test with a mutant it kills.
> - **(3) The release** (v0.3.0, as ruled 2026-12-02; written "v0.1.2, or as `RUL-14` gives" before the rulings) by `TVI-WO-2100`'s path. Aethelgard re-pins in its own work order.
>
> It is NOT:
> - the timer's DShot semantics (the next DShot work order) or the period convention (F27, coordinated with Aethelgard);
> - CI provenance and the verifier merge (F15, F16, F18, F24–F26: their own work order);
> - a softer refusal. The new record kind never turns a refusal into a pass.

## 2. Acceptance

- **The audit's planted inputs** for F2, F3 and F4 each fail by name.
- **Every `stock-wrong` and acknowledged path** taken in a run emits the non-failing record, and a consumer can count them.
- **No `Any` row is wider than the values its evidence read,** checked by the release tool.
- **Every `predicted-fault` rule has a bench row,** or the release refuses.
- **Every Phase 1 gate case still passes** (`TVI-WO-1205`'s clauses 1–7). A case that changes verdict is a stop.
- **CI's enforcing ArduPilot boot** (`1300d`'s F8) passes, or names each new record it emits.
- **The release:** two byte-identical builds, `verify` passes, and the notes name every consumer-visible change.

## 3. Fences

- **Fence:** `model/`, `firmware/` (the board's planted firmware), `scripts/guards`, `tools/`, `tests/`, `spike/1309/`, `docs/releases/`, `docs/work-orders/TVI-WO-1309*`, and `scripts/renode-held` (added by the kickoff ruling of 2026-12-02T02:02Z).
- **Not:** the timer guard's DShot semantics; Aethelgard; the steering documents.

## 7. Flag-and-stop conditions

- After (1).
- **Real ArduPilot refuses under a new rule.** That's either a finding about ArduPilot or a wrong rule. Stop with the PC and the page.
- **A fix needs a field the manual is silent on.** Name it with a bench row.
- **A stage exceeds about 600 lines.**
