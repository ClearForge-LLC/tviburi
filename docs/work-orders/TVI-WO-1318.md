# TVI-WO-1318: what #124 left. A transfer ended mid-burst is refused, the DShot texts say why, and `registrations` prints its cause

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main` (after #124, `8ec04c7d`), named in the kickoff.
**Branch:** `wo/tvi-1318-burst-end`.
**Author:** Claude (architect) · **Builder:** `tvi1311`, strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-25. **Cadence:** predictions first, then build, ending in **one PR** (`docs/process.md` §3). There's no stop unless a flag-and-stop condition hits.

**Why.** `TVI-WO-1315` (#124) merged with one gap recorded as not built, and four wording or coverage findings from its re-review. A roadmap row also waits for the next work order that holds `tests/1302/`. All of them are in files `tvi1311` just wrote.

**Grounds:**
- `TVI-WO-1315.md`, and its FEEDBACK F6 and **F21**. F21 says: "a transfer can still end mid-burst. If DBL changes between bursts while a stream runs, its NDT, a whole number of the old bursts, may not be one of the new. The transfer then ends part-served with no refusal; `partial` takes this route."
- The architect's review of #124 (its merge body, "Follow-ups").
- Roadmap Phase 2's row for `tests/1302/timer.sh`'s `registrations` check.
- RM0433 Rev 9: p1585-1586 and p1615-1616 (DCR/DMAR bursts), p644 and p667 (FIFO, DMDIS). Cite each page only where its text says what the code claims; `TVI-WO-1316`'s citation index is checking pages.
- `RUL-04`, `RUL-08`, `RUL-11`, `RUL-17`.

## The items (one commit each)

1. **F21, built:** a DBL change while a timer-paced stream is enabled and its remaining NDT isn't a whole number of the new bursts (DBL + 1) refuses, by name, at the DCR write that makes it so. A transfer must not end part-served with no refusal.
   - Under that rule, `partial` becomes the refusal's own case. Its existing `partial-dcr` and `partial-en` checks stay, or are re-pointed with a reason.
   - A mutant on the new refusal must die.
   - If the rule as stated would refuse a write ArduPilot's DShot makes on the held replay, that's a stop. Say what it writes.
2. **The DMDIS `unaffected:` clause** (`model/GuardedSTM32DMA.cs`, the DMDIS row, and its mirror in `tests/1303/fields.py`): say *why* the memory-to-memory read-back leaves the flight path unaffected (no consumer path reads DMDIS back on an M2M stream), or narrow the clause until it's true.
3. **`RefusedDmar`'s text** (`model/GuardedSTM32_Timer.cs`, about :557): it says "by the CPU with UDE = 1" for every non-guard DMAR write, including an unpaced stream's and a write with no request held. Make the text name what is refused in each case; the refusal itself doesn't change.
4. **`fifo-m2p`'s DMDIS = 0 control** (`tests/1315/dshot.sh`): check that the stream moved its data (the destination's bytes), not only that nothing was refused.
5. **`tests/1302/timer.sh`'s `registrations` check, on failure,** prints the console's `timer1` and `timer8` lines from `peripherals` and its `OUT0`/`STOCK0` line, or says that none was printed. That's diagnostics only, and the check's condition doesn't change (the roadmap row). Then move the row to done.

## Exit gate

- **Item 1:** refused by name; mutant killed; Sentinel-03's HSE replay (the corrected kit, DMAMUX first) shows no new refusal. If it does, stop.
- **Items 2–4:** each with the check that would fail without it.
- **Item 5:** a planted failure (one expected line removed) prints the diagnostics.
- **Route, enforcing and the bench self-test** pass. Every row of `tests/mutants.tsv` occurs once (`tviburi-route stale`). Main's rows are byte-identical except where a re-pointing is named with its reason.
- **One PR** with FEEDBACK `docs/work-orders/TVI-WO-1318.FEEDBACK.md`, under about 2,500 changed lines of code and tests.

## Fences

- **Allowed files:** `model/GuardedSTM32DMA.cs`, `model/GuardedSTM32_Timer.cs`, `tests/1315/`, `tests/1303/fields.py`, `tests/1302/timer.sh`, `tests/mutants.tsv`, and this work order's FEEDBACK and spike.
- Any other file is a stop that names the line first.
- No steering doc (README, northstar, architecture, roadmap, process), and nothing under `docs/reviews/`.

## Flag-and-stop conditions

- A measured value the predictions didn't state.
- Item 1 refusing a write the held DShot replay makes.
- A rule loosened to make a case pass.

## Hot files

`TVI-WO-1317` (`tvi1309`) edits the refusal path and may touch the same guards after its step 0. **Before pushing:** merge live `main`, rerun the touched suites, and re-check `stale`. If 1317's guard edits have landed and conflict, resolve them toward both rulings. If a resolution changes behaviour, stop and name it.

## Working conditions

As `TVI-WO-1315`: the lock queue for heavy runs, nice 10, the corrected replay kit, mint → `gh-write prep` → push → revoke, and no merging.
