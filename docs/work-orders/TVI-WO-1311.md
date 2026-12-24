# TVI-WO-1311: a guarded peripheral reached with its bus clock off, ruled once for every guard

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main`, named in the kickoff.
**Branch:** `wo/tvi-1311-clock-off`.
**Author:** Claude (architect) · **Builder:** strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written and ordered 2026-12-24 (Scotty: "Yes to Rule 18 and start 1311"). **Cadence:** measure first, one stop, then at most two larger stages (`docs/process.md` §3).

**Why now.** `TVI-WO-1309` found it (1309-F14, F15; the 2026-11-30 audit's F23 asked for it: "rule the clock-off case once in `RUL-18`"):
- **The clock-off access.** RM0433 Rev 9 §8.5.10 p373 says: "When the bus interface clock is not active, read or write accesses to the peripheral registers are not supported. A read access will return invalid data. A write access will be ignored and will not create any bus errors."
  - The SPI guard refuses such an access today (`TVI-SPI-ENABLE`, `predicted-fault`).
  - GPIO, the timers, DMA and DMAMUX pass it to the stock model, which stores the write and serves the read as if clocked.
- **The blocked oscillator clear (1309-F15).** RCC_CR clears of HSEON (p384), CSION (p385) and HSION (p386) pass silently. Silicon blocks them while the oscillator feeds sys_ck directly or through PLL1, and other ignored writes refuse.

**The ruling (`RUL-18`, amended 2026-12-24 by Scotty on the architect's recommendation; `docs/architecture.md`):** an access to a guarded peripheral whose bus interface clock is off is ruled once, for every guard.
- **A read** is a `predicted-fault`: silicon returns invalid data.
- **A write** is a `predicted-fault`, unless it equals the register's held content. That exception is the 2026-11-23 amendment's "changes nothing".
- **Each guard** needs the RCC guard's enable rule for its instance, as SPI's `held` has. Without one it refuses `unmodeled`.
- **Each such rule has a bench row** per peripheral class (`RUL-18`; S7's format; `unrun` until the bench runs).
- **The blocked oscillator clear is the same class:** a write silicon ignores. It is a `predicted-fault` unless it changes nothing, with its pages and a bench row.

**Grounds:**
- `TVI-WO-1309.FEEDBACK.md`: 1309-F14 (the lean, quoted), F15, and the architect's rulings of 2026-12-21;
- `TVI-WO-1300a` (the "changes nothing" amendment);
- `RUL-17`, `RUL-18`; S7's `PredictedFaults` tables and `model/bench-checks.tsv`;
- RM0433 Rev 9, held on the build host.

> **What this is.**
> - **(1) Measure first,** with predictions committed before any measurement:
>   - **Each guarded instance:** its enable bit in RCC, whether its guard can ask the RCC guard (and how SPI's `held` does), and what the stock model does on a clock-off read and write.
>   - **The suite and CI's two enforcing ArduPilot boots:** which cases, and which boots, touch a guarded peripheral with its clock off. Use a probe, as 1309's S1 did. **A boot that does is a stop:** it means ArduPilot does it, and that is a finding, not a refusal to ship.
>   - **The oscillator clears:** which cases write them, and with what.
>   - **Stop** with one table (guard, rule, kind, each case and boot affected, your lean) and a staging of at most two stages.
> - **(2) Build to the ruling:**
>   - one rule per class, or one shared rule (your proposal at the stop);
>   - declared in each guard's `PredictedFaults` table;
>   - a bench row each;
>   - a planted case per guard, read and write, with each case's mutant.
>
> It is NOT a model of the invalid data a read returns, a change to which writes the ledger allows, or a change to Aethelgard.

## Acceptance

- Every guarded class refuses a clock-off read, and a clock-off write that changes a field, by its rule and kind. A clock-off write of the held value passes, as the amendment says.
- The oscillator clears refuse as ruled.
- **CI's enforcing ArduPilot boots still pass, or the stop said why not.**
- `tviburi-release` refuses no row: each new `predicted-fault` rule has its bench row.
- `docs/work-orders/TVI-WO-1311.FEEDBACK.md`, with every prediction scored, and a "For the next release's notes" list.
- CI green.

## Fences

- **Fence:** `model/` (the guards, `Refusal.cs`, `bench-checks.tsv`), `tests/` (the cases, `mutants.tsv`, `conditions.resc`), `tools/tviburi-release` only if a new rule needs it, `spike/1311/`, `docs/work-orders/TVI-WO-1311*`.
- **Not:** `tools/tviburi-budget` and `tests/1301/ci-memory.sh` (`TVI-WO-1310`); `.github/`, `tests/ci/`, `tools/tviburi-route`, `tools/tviburi-check` and `scripts/` (`TVI-WO-1312`); the steering documents.
- **Merge `main` before you touch a file either sibling has changed.**

## Flag-and-stop conditions

- After (1).
- A CI ArduPilot boot touches a guarded peripheral with its clock off.
- A change outside the fence.
