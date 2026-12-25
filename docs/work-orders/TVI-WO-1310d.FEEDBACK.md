# TVI-WO-1310d FEEDBACK

Predictions: spike/1310d/PREDICTIONS.md, committed (c86b928) before any instrumented boot. They are scored at the stop after (1), once the 6975P-C and a second EPYC class are drawn. Stage 1 scored none of them; stage 2 scores all eleven, below.

## Stage 1: the instrument (#122)

**The ruling it merges on** (the architect, 2026-12-25T11:15Z, #122's independent review): "**Ruled: stage 1 may merge before the stop.** The harness is the instrument. On main, every code PR's CI draw (8573C, 9V45, and in time a 6975P-C) prints the marks, so the stop's table can draw on CI as well as Furnace."

**What it is:**
- `tests/1301/replay-1301.sh`: four marks in Renode's monitor sequence. P comes before `sysbus LoadELF`, R before `emulation RunFor`, E before the boot-begin echo, and Z at the end.
  - Each mark reads `/proc/self/status` (VmHWM, VmRSS) and the GC's counts. P, R and E then reset VmHWM (`clear_refs` 5), so each window's VmHWM is that window's own.
  - The whole-boot VmHWM, which the judge still weighs, is the largest of the marks' reads and the final one.
  - The sampler also writes its series, one line per 0.1 s sample.
- `tests/1301/ci-memory.sh`: 11 columns the judge ignores (each mark's time, each window's VmHWM, the sampled highest after P, R and E), one line of marks per boot, and the table printed as `RUNS` rows.
  - Since the review, the row is `boot_row`, its header is `header`, and `--row` prints one boot's row with no container.
- `spike/1310d/judge-as.sh JUDGE LOG` judges a log's `RUNS` rows as recorded and under each candidate.
- Unchanged: the judge's numbers (32 MiB budget, 1,572,864 KiB ceiling, 5 boots a side, the GC pin) and `not-judged.txt`.
- The three items held from #116 (TVI-WO-1316.md:23-30) are in 2a382c8: the load guard, `verdict_shipped` with its test, and the 1310 FEEDBACK line.

**Checks** (2026-12-25, after the review's fixes, f8e6af3):
- `TVIBURI_TESTS="budgetlisted budgetrow" tests/spike.sh`: every check ok (budgetlisted 17, budgetrow 2).
- `TVIBURI_MUTANTS="T10-39-noConsoleRow T10-40-loadGuard" tests/mutants.sh`: both killed, each by its expected check.
- Load 16.86 at the start and at the end (11:10Z), under the suite lock. Log: `/scratch/forge/tvi-1310d/review/short.log`.
- CI run 51749632734 (734473e): 17 of 17 jobs green on the first attempt, 16,428 job-seconds. The `budget` job took 433 s and `budget-tests` 380 s.

**Mutants:** three added, three killed.
- T10-38 (`verdict_shipped`'s list) is killed by `unit`.
- T10-39 (the console guard) is killed by `budgetrow:budgetrow-whole`.
- T10-40 (test-budget.sh's load guard) is killed by `budgetlisted:budgetlisted-load-missing`.

**Adversarial pass:** a fresh reviewer (Opus) on `git diff 9f18fee f8e6af3`, read-only. It found no blocking defect.
- **Checked against a real instrumented boot** (`/scratch/forge/tvi-1310d/runs/f1/scr/memory.ayYZyU/out-main-2`):
  - each mark lands once, where intended, and no substitution double-matches;
  - the console's echoed monitor line is not taken for a mark;
  - `--row` gives 27 fields on that boot and on an empty directory;
  - the judge's numbers are unchanged and its 36 unit tests pass;
  - T10-38 to T10-40 are each killed by the check they name.
- **The clear_refs resets:** the whole-boot VmHWM is the truth except for the microseconds between a mark's status read and its reset. The emulation is stopped or paused there.
- Its three minor points are F7.

**Reduction pass:** a fresh reviewer, by the reduction-pass skill, on the same diff. Reduction pass (diff): −3 net · 2 duplicates removed · 1 dead path removed · 0 protected kept · 2 findings in F8.
- **Duplicates removed:**
  - the per-boot marks line no longer reprints the windows' VmHWM and the highest after each mark, which its `RUNS` row carries;
  - the awk names the marks once, not twice.
- **Dead path removed:** `budgetrow`'s unread stderr file.
- **Checked:** a boot's row is byte-identical before and after (`ci-memory.sh --row` on a planted boot with a P mark).
- **Declined:** dropping Z's no-reset flag. Z leaves VmHWM untouched on purpose, so the final read still holds the E-Z window.

**Cost:**
- About 260 lines across 10 files.
- Two new spike cases' worth of checks (`budgetrow` builds the judge once in the tools image).
- Disk: `/scratch/forge/tvi-1310d`, 730M.

### Stage 1 findings

**F1. The early spike masks the plant on the 265K (Furnace), a class not-judged.txt doesn't list.** Type: limit. Owner: stage 2, whose late judge is meant to remove the class. No decision needed now.
- tvi1312's gate on main, 67c8d4d, Core Ultra 7 265K, load 18-20 (relayed by the architect, 07:55Z).
- `budget-tests`' planted-256-MiB failed with `spread` only:
  - "MEDIANS main 796184 KiB, branch 867310 KiB, difference 71126 KiB (+69.5 MiB) (advisory: `spread` refused, so no budget is claimed)".
  - "FAIL planted-256-MiB: exit 1, refusals 'spread', difference '71126' KiB, the plant in 5 of 5 boots".
- Main's boots peak early (4.3-4.9 s, 787-833 MiB) and settle to 485-555 MiB.
- This is 1310c-F1's mechanism off the list, so whether the spike masks the plant depends on load as well as class.
- Record: `/scratch/forge/tvi1312-work/gate2/budget-tests-67c8d4d.txt`. That tree is tvi1312's and may be pruned, so the lines are quoted here.

**F2. ci-memory.sh aborted the step on a boot with no console.** Type: defect, mine (c86b928), found by #122's review. Fixed in f8e6af3.
- Where: tests/1301/ci-memory.sh, the marks' read.
- Cause: `marks=$(tr -d '\r' <"$con" 2>/dev/null | ...)` ran under `set -euo pipefail`. The redirect fails before `2>/dev/null` applies, so a boot that exited before Renode (e.g. "release build failed", exit 3) ended the step with exit 1, no table and no named refusal.
- Reproduced: `ci-memory.sh --row` on an empty boot directory gave exit 1 in the old form.
- Fix: the console is read only if it exists. The row is whole (27 fields, `boot_end` 0), and the judge refuses it as `failed-boot`.
- Planted: spike `budgetrow`. Its mutant is T10-39.

**F3. test-budget.sh's load guard had no test.** Type: defect (untested guard), found by #122's review. Fixed in f8e6af3.
- `budgetlisted-load-missing` and `budgetlisted-load-syntax` run a copy of test-budget.sh beside a missing runner-class.sh and beside one that does not parse.
- Each must end at once with exit 1 and only `FAIL runner-class.sh did not load`. Its mutant is T10-40.

**F4. main()'s call is pinned only while the list holds a model.** Type: backlog. Owner: stage 2. Decision: the architect, at stage 2's review.
- Where: tools/tviburi-budget/src/main.rs, main's `verdict_shipped(&boots, model)`.
- T10-38 mutates `verdict_shipped`'s body, and `main_judges_on_the_shipped_list` kills it. But writing main's call back as `verdict(&boots, "", model)` passes every unit test, because no test runs `main`.
- Once stage 2 empties `not-judged.txt`, both mutations are equivalent: an empty list judges every class either way.
- **Recommendation for stage 2:**
  - Move main's body into `run(args) -> (Vec<String>, u8)`: the usage check, the read, `parse` and `verdict_shipped`. `main` only prints and exits.
  - Unit-test `run` on a table in a temp file with the model `Intel(R) Xeon(R) 6975P-C`. It must judge (a `REFUSE` or `PASS` line, never `NOT JUDGED`), which pins "the shipped path judges the class just removed".
  - Retire T10-38 as equivalent in the same PR, with a mutant on `run`'s call in its place. `a_listed_runner_is_not_judged` and `a_list_is_read_trimmed_then_filtered` stay as the tests of the list mechanism, on their own `LIST`.

**F5. judge-as.sh judged each candidate's late number against the ceiling.** Type: defect (measurement tool), found by #122's review. Fixed here, in spike/1310d/judge-as.sh.
- It writes the late number into both `peak_kib` and `vmhwm_kib`, so a candidate's own `ceiling` ran on the late number. The WO keeps the ceiling on the whole-boot VmHWM.
- The script now ends with `== ceiling, whole-boot (the old judge): …`, the old judge's ceiling lines on the table as recorded. A late number is never more than the whole boot's, so that line holds for every candidate.
- On the 9V45 plant draw (job 159980807485): "every branch boot at or under it".
- Stage 2's judge takes both numbers, so this goes away there.

**F6. tests/ci/times.tsv has no weight for #116's T10-11 to T10-37, `budgetlisted`, or this PR's T10-38 to T10-40 and `budgetrow`.** Type: backlog, outside this WO's fence. Owner: the next times.tsv change (the architect, 07:55Z).
- Those tests run at their kind's median weight.
- `budgetrow` builds the judge in a container, so it weighs more than a host-only case.


**F7. The adversarial pass's three minor points.** Type: limit. Owner: stage 2, if it keeps the marks. No decision needed.
- (a) `mark()` resets VmHWM before it prints. If the print ever raised, that window's VmHWM would be lost unseen. It hasn't on Furnace or CI. Resetting after the print, or reading the status after the GC call, closes it.
- (b) `main_judges_on_the_shipped_list` loops over the shipped list, so it empties with it. This is F4.
- (c) A log line from another Renode thread could land inside a mark's line. That could only spoil the unjudged mark columns. Not seen.

**F8. The two derivations of "after mark X".** Type: backlog. Owner: stage 2.
- ci-memory.sh's per-boot awk derives the highest sample after each mark, and judge-as.sh re-derives each candidate from the table.
- They are not the same logic. Stage 2's judge takes the ruled number from one column, and judge-as.sh retires with the stop.

**F9. timer.sh's `registrations` check prints only its label when it fails, so a failure leaves no cause.** Type: backlog, outside this WO's fence. Owner: the next work order on tests/1302/timer.sh. Accepted by the architect at 16:50Z. Not fixed in #122.
- Where: tests/1302/timer.sh:227-228. The check passes only if four things hold: `passed registrations`, the console lists `timer1 (GuardedSTM32_Timer)`, it lists `timer8 (GuardedSTM32_Timer)`, and it has the exact line `OUT0 7 STOCK0 1`.
- Seen: #122's ci run 51779657523, shard 7 (job 160078028270), on an `Intel(R) Xeon(R) 6975P-C; nproc 4` at 11:57:32Z.
  - The log has only `FAIL registrations: …`.
  - The case took 7.9 s after timer-fields, about the same as its neighbours, so it did not hang.
- Draws: one failure in at least six.
  - The architect's rerun of that run passed.
  - It passed on the 6975P-C in runs 51757363782 and 51752729221.
  - It passed on the 8573C, the EPYC 7763 and the 9V45.
  - It passed three times on Furnace, on ca25a28 under the lock, ending 15:41:15Z, 15:43:19Z and 15:51:19Z, at loads 12-19.
- The merge to ca25a28 changed nothing under tests/1302 or model/. The cause is unknown, and it is not called a flake.
- Fix: when the check fails, print the console's timer1 and timer8 `peripherals` lines and its `OUT0 … STOCK0 …` line (or say that line is missing), so the next failure arrives with its cause.

**F10. #122's `budget` on dbb0c5a refused a false `budget`, +44.6 MiB: the two-level step split 3/2 against 2/3, not growth.** Type: limit of the old judge (TVI-WO-1310b's window, its documented false `budget`), seen on a null draw. Owner: the architect's ruling (18:50Z: a spread fix goes in this PR).
- Draw: ci run 51827781432, job `budget` 160229932816, an `AMD EPYC 9V74 80-Core Processor; nproc 4`.
  - `REFUSE budget: the branch's median is 45676 KiB over main's`
  - `MEDIANS main 668728 KiB, branch 714404 KiB`
- **What gave 714404:** it is branch boot 3's judged number, max(`peak_kib` 714404, `vmhwm_kib` 714140). It is the median of the branch's fullest 32 MiB window (699856-732624 KiB: boots 2, 3 and 5).
  - Main's window is 650940-683708 KiB (boots 3, 4 and 5), and its median is 668728.
  - The per-second series is a 1 s print. `peak_kib` is the 0.1 s sampler's, and VmHWM is the kernel's. Stage 1 judges no mark.
- **Spread, not growth.** Each boot's judged number sits on one of two groups about 48 MiB apart, on both sides:
  - low: main 650940, 668728, 669656; branch 651248, 667184;
  - high: main 700340, 716008; branch 699856, 714404, 715724.
  - At the high level, the boots match pairwise within 0.5 MiB (700340 against 699856; 716008 against 715724). Main drew 3 low and 2 high, and the branch 2 low and 3 high, so each side's window took its own majority's level.
  - This is the limit the judge's header names, "when the two sides' majorities sit on different levels of the step, it claims a false `budget`", and the unit test `a_split_two_levels_is_judged_by_each_sides_majority` pins it (CI job 159299291520, 1310-F3).
  - **Nothing either side's boot loads differs but its release's sources list.**
    - Against main, the branch changes no file under `model/`, `tools/tviburi-release` or `tools/tviburi-check`, so the two overlays come from the same sources.
    - The two release hashes differ (main `sha256:99f4abc8…`, branch `sha256:50ba2ff1…`) because the release hashes `tests/1301/replay-1301.sh` among its sources (`tools/tviburi-release/src/main.rs:64`, `:746`), and this PR adds the marks there.
    - Both sides boot with the same harness: main's boots print the marks too.
    - dbb0c5a adds to 247773a (green) only #125's pin (the same image on both sides), #126's docs and F9's.
  - **What the rows show of the groups:** four rungs, about 651, 668, 700 and 715 MiB. The top three track `committed` at P:
    - 668 MiB at 326508-327020;
    - 700 MiB at 341996;
    - 715 MiB at 357420-357484, steps of 15,488 each.
    - The 651 MiB rung reads 329644. The level is set before P. This is a reading, not a mechanism.
- **More boots: a calculation, not a measurement.** Here 5 of 10 boots are high, estimated from this one draw on one class. If p is about 0.5, the window takes opposite groups on the two sides in about a quarter of draws at any boot count. Where p is small, as on the 9V45 (7 of 70, the judge's header), more boots would help.
- **The late candidates on the same rows (spike/1310d/judge-as.sh):**
  - a-P and a-R: +6.8 MiB, PASS. b-P and b-R: +7.1 MiB, PASS.
  - a-E: -11.6 MiB, PASS. b-E: -11.4 MiB, PASS.
  - After R the step leaves an echo of about 17-27 MiB (high boots 672900-675300, low 648256-658772), under the budget.

## Measured draws

Each row is one draw, judged by the old judge as recorded and by every candidate on the same rows (spike/1310d/judge-as.sh).
- a-X: the kernel's VmHWM after mark X.
- b-X: the sampled tree VmRSS's highest after mark X.
- Marks: P (platform loaded), R (before RunFor), E (after RunFor).

| draw | runner, load | kind | old judge | a-P | a-R | a-E | b-P | b-R | b-E |
|---|---|---|---|---|---|---|---|---|---|
| Furnace f1, 734473e's tree, 07:27-07:42Z | Core Ultra 7 265K, load 15-37 | null | false `budget` +45.7 MiB | `spread` (+114.8) | `spread` (+114.1) | false `budget` +132.6 | `spread` (+114.3) | `spread` (+114.3) | false `budget` +132.8 |
| Furnace f1 | the same | plant | `spread` (+252.9), test pass | `budget` +253.7 | `budget` +254.9 | `budget` +262.4 | `budget` +252.7 | `budget` +252.7 | `budget` +264.5 |
| CI run 51749632734 (734473e), `budget` job 159980807467 | Xeon Platinum 8573C | null | PASS -0.1 MiB | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS +0.4 |
| the same run, `budget-tests` job 159980807485 | EPYC 9V45 | plant | `budget` +217.1 MiB | `budget` +256.4 | `budget` +256.4 | `budget` +256.7 | `budget` +257.1 | `budget` +257.1 | `budget` +256.3 |
| tvi1312's gate on main, 67c8d4d (no marks; `/scratch/forge/tvi1312-work/gate2/*-67c8d4d.txt`) | Core Ultra 7 265K, load 18-20 (the architect, 07:55Z) | plant | `spread` (+69.5), test FAIL | - | - | - | - | - | - |
| the same gate | the same | null | PASS +10.3 MiB | - | - | - | - | - | - |
| CI run 51779657523 (ca25a28), `budget-tests` job 160078027879 (NOT JUDGED in CI: the class is listed; judged here as unlisted) | Xeon 6975P-C | plant | `budget` +78.7 MiB (the masking, 1310c-F1) | `budget` +257.1 | `budget` +257.1 | `budget` +256.4 | `budget` +257.4 | `budget` +257.4 | `budget` +256.7 |
| the same run, `budget` job 160078027872 | Xeon Platinum 8370C | null | PASS +1.4 MiB | PASS +1.2 | PASS +1.2 | PASS +0.8 | PASS +1.4 | PASS +1.4 | PASS +1.1 |
| the same run, attempt 2, `budget-tests` job 160102621339 | EPYC 7763 | plant | `budget` +222.1 MiB | `budget` +255.2 | `budget` +255.5 | `budget` +255.7 | `budget` +255.0 | `budget` +255.0 | `budget` +255.9 |
| CI run 51827781432 (dbb0c5a), `budget` job 160229932816 | EPYC 9V74 | null | false `budget` +44.6 MiB (F10) | PASS +6.8 | PASS +6.8 | PASS -11.6 | PASS +7.1 | PASS +7.1 | PASS -11.4 |
| the same run, `budget-tests` job 160229932875 | Xeon 6973P-C | plant | `budget` +157.2 MiB | `budget` +245.9 | `budget` +245.9 | `budget` +245.8 | `budget` +245.8 | `budget` +245.8 | `budget` +246.0 |

**On tvi1312's plant draw:** main's boots peak early (4.3-4.9 s, 787-833 MiB) and settle to 485-555 MiB. The branch's peak at 8-9 s with the plant resident. That is 1310c-F1's mechanism on a class not-judged.txt doesn't list. So whether the spike masks the plant depends on load as well as CPU class, and a class list can't hold it. This is the case 1310d exists for.

**On Furnace f1 (noisy, at load 15-37):** every boot falls from its spike (750-800 MiB, at 4-7 s) to about 600-670 MiB. Most fall again during RunFor, to about 490-510 MiB. Three of the null's branch boots never made the second drop and ended at about 630 MiB.

At E the GC state is the same in all ten boots: committed about 240 MB, heap about 220 MB, gen0 about 295 collections. So that 130 MiB step is outside the GC heap, and an end-of-boot number has a bimodal null on Furnace.

**On CI run 51749632734:** both runners are near-deterministic (main's boots within about 5 MiB at each mark).
- **Xeon 8573C:** the spike (about 709 MiB) tops out at 3 s and falls before P (6.7 s). The RSS then plateaus at 600-623 MiB through RunFor and steps down to about 572 MiB just before E (18.8 s).
- **EPYC 9V45:** main's spike top (about 717 MiB) also comes before P (5.6 s). The RSS is still high at P (652 MiB) and falls at about 9 s, mid-RunFor, to about 550.
- On the 9V45 the old judge's +217.1 against every late candidate's +256-257 is the masking (about 40 MiB) the spike's top caused.
- gen0 collections by E: 64 on the 8573C, 278 on the 9V45. At E, committed is about 315 MB on the 8573C and about 245 MB on the 9V45.

## Stage 2: the judge on a-R (#122, ruled 2026-12-25T19:25Z (a))

The ruling: "**Build (a):** the judge on a-R, the kernel's VmHWM after R. The ceiling stays on the whole-boot VmHWM. `not-judged.txt` is emptied. The budget, the boot count and the GC pin don't change." It came after F10 (a false `budget` on the 9V74 null) and the table above (the old judge masking a 256 MiB plant on two Xeon classes).

**Stage 1's judge is replaced.** Its number was each boot's whole-boot max(peak, VmHWM). That number holds main's start-up spike. On the 6975P-C and 6973P-C the spike masked +178 and +89 MiB of the plant, and on the 9V74 its two-level step split the sides into a false `budget` (F10). The number after R is past the spike on every class drawn: it reads every plant at +245.9 to +257.1 MiB and every CI null within ±6.8 MiB.

### What was built
- `tools/tviburi-budget/src/main.rs`:
  - The budget weighs `late()`, the larger of `hwm_re` and `hwm_ez`: the kernel's VmHWM from mark R to E (RunFor) and from E to Z.
  - A boot without both does not count (`failed-boot`, "no VmHWM after R").
  - The window, its median, `spread`, the 32 MiB budget and the 5-boot minimum are unchanged. They now act on that number.
  - The ceiling stays on the whole boot's max(peak, VmHWM). `NOTE no-vmhwm` now says the boot is held to the ceiling at its sampled peak.
- `tools/tviburi-budget/not-judged.txt`: emptied, its reason given. The mechanism and its tests stay.
- `tools/tviburi-budget/draws/`: the eight draws of the table above, each a job's `RUNS` rows as printed. The unit test `the_committed_draws_are_judged_after_r` judges them and pins each verdict and both medians:
  - the 9V74 split passes at +6.8 MiB;
  - every plant refuses `budget`.
  - `the_9v74_split_was_a_false_budget_on_the_whole_boot` keeps F10: the same rows on the old number give +45,676 KiB.
- `tests/spike.sh` `budgetrow`: its consoles carry the four marks, and boot 6's line names "no VmHWM after R".
- `tests/1301/ci-memory.sh`: comments only.
- `tests/1201/test-budget.sh`: unchanged. The plant's bound (over 128 MiB, at most 512 MiB) is the same.

### P1-P11, scored (the eight committed draws, and their logs)

| # | prediction | measured | score |
|---|---|---|---|
| P1 | The marks print in every boot, and `clear_refs` works in CI | All four marks and their VmHWMs in all 80 boots of the eight draws (six classes and Furnace). In every boot the E-Z window's VmHWM reads under R-E's, which an unreset high-water mark cannot do, so the resets took. | ✔ |
| P2 | The marks cost under 1% of wall; old-judge numbers stay within main's spread of an uninstrumented Furnace control | Back to back on Furnace (20:07-20:13Z, load 10.9-12.0), main's five boots: instrumented wall median 14.18 s (12.92-17.88), uninstrumented control 14.34 s (13.73-16.57). The old number's median is 796,440 KiB instrumented, inside the control's 793,148-796,568 | ✔ numbers / wall unresolved: the boots' own wall spread (about 4 s) is far wider than 1% |
| P3 | P and R within 1 s; a-P and a-R within 2 MiB | R comes 1.01 to 1.79 s after P (the 7763 1.79, Furnace 1.62, the 8370C 1.42). a-P equals a-R within 0.5 MiB on every CI class, and within 2.5 MiB on Furnace | ✘ time / ✔ CI, ✘ Furnace (2.5) |
| P4 | On the 6975P-C the spike falls before P; a-P reads the plant at +230 MiB or more | Main's spike (768-781 MiB) tops out at 3-4 s and falls by 5 s, and P is at 5.9-6.0 s. a-P reads +257.1 | ✔ |
| P5 | On Furnace and EPYC, P lands before the fall, and a-P keeps the masking (about 62 MiB on the 9V45) | P lands after the fall: the 9V45 spike is at 4 s with P at 5.6-5.8 s, the 7763's is at 6-7 s with P at 10.5-10.6 s, and Furnace's at 4 s with P at 6.0 s (one boot at 9.3 s, mid-plateau). a-P reads +256.4 (9V45) and +255.2 (7763) against the old judge's +217.1 and +222.1: no masking | ✘ |
| P6 | E after the fall on every class; a-E reads the plant at +240 MiB or more | E at 14.7-29.3 s, after the fall on every class. a-E reads +245.8 to +262.4 | ✔ |
| P7 | Under a-E, main's spread is smaller than under the old judge on every class, and under 16 MiB | Main's span, old against a-E (MiB): 7763 0.9/12.0, 9V45 2.5/7.3, 6973P-C 2.4/10.3, 8573C 3.2/10.4, 6975P-C 4.6/0.8, 9V74 63.5/14.2, 8370C 74.3/31.3, Furnace 152.8/64.6 | ✘ |
| P8 | No candidate gives a false `budget` on a null draw that the old judge doesn't | The CI nulls (8573C, 8370C, 9V74): no candidate refuses, while the old judge refuses the 9V74. Furnace f1's null: the old judge and a-E/b-E both claim a false `budget`, and a-P/a-R/b-P/b-R refuse `spread` | ✔ |
| P9 | b-X reads 0 to 31 MiB under a-X, the sampler's miss | a-R minus b-R reads -2.6 to +4.2 MiB, and a-P minus b-P -2.2 to +0.9: the sampler misses little after P, and can read up to 2.6 MiB over VmHWM | ✘ |
| P10 | On the 6975P-C at P the GC holds committed within 40 MB of its heap; elsewhere 120-240 MB | Committed minus heap at P (MB): 6975P-C 113-121, 8370C 94-126, 7763 123-132, 9V74 113-146, 9V45 145-154, 6973P-C 150-156, 8573C 152-156, Furnace 119-242. The 6975P-C has not returned the start-up heap at P, so 1310c's reading (a) is not borne out | ✘ |
| P11 | The start-up growth a late number lets through (the ceiling minus main's judged spike) is about 740 MiB on the 6975P-C and 700-790 elsewhere | 754 MiB on the 6975P-C, 765 on Furnace, and 824-882 on the other CI classes (9V74 882, 9V45 835) | ✔ 6975P-C / ✘ elsewhere |

### Stage 2 findings

**F11. On the 8370C the number after R is the whole boot's.** Type: limit. Owner: none now. No decision needed.
- That class's high water falls in RunFor: `hwm_re` equals the whole boot's within 0.6 MiB in every boot of job 160078027872.
- So a-R keeps the old judge's spread there. Main's span is 74.5 MiB under a-R and 74.3 under the old judge (681, 723-725 and 757 MiB). The window took the three boots at 723-725 MiB, and the draw passed at +1.2 MiB.
- A 3/2 against 2/3 split on that class's levels would be a false `budget` under a-R as it was under the old judge. The judge's header names the window's limit.

**F12. Furnace's nulls stay noisy after R.** Type: limit. Owner: none (Furnace is not CI).
- On f1's null (load 15-37), a-R refused `spread` (+114.1 MiB) where the old judge claimed a false `budget`.
- Main's span on f1's plant draw is 48.4 MiB under a-R.

**F13. T10-38 is retired as equivalent.** With the shipped list empty, `verdict(boots, NOT_JUDGED, model)` and `verdict(boots, "", model)` are the same program. F4's stage-2 plan was retire it; the `run(args)` refactor F4 also proposed is not built, because no call main makes can now differ by list.
- `main_judges_every_class_on_the_shipped_list` holds the empty list: T10-46 writes the 6975P-C back into not-judged.txt, and that test then fails.

**F14. What the number after R does not see.** Type: limit, from the ruled definition. Owner: none. Found by the adversarial pass.
- **Growth in a second process.** `late()` reads Renode's own VmHWM. The sampled tree sum, `peak_kib`, which the old number took, now reaches only the ceiling. `processes` is 1 in all 80 committed rows.
- **Growth after mark Z, during `quit`.** It is folded into `vmhwm_kib`, so the ceiling holds it, but the budget does not. `a_vmhwm_over_the_sample_counts_against_the_ceiling_not_the_budget` pins this.

**F15. Stale prose outside this stage's diff.** Type: backlog. Owner: the next work order on these files.
- **The NOT JUDGED line** (`main.rs` `not_judged`, `tests/1201/runner-class.sh:19`) still gives "main's early spike masks about 200 MiB of later growth (1310c-F1)" as its reason. A class listed again would print a reason a-R has removed. runner-class.sh is outside this fence, and the line is the tests' pinned text.
- **`tests/1201/test-budget.sh`'s header (lines 14-19) and its probe comment** describe a listed class in the present tense.
- **`spike/1310/judge.sh`** feeds 8-column tables with no MODEL, so it now exits 2. It is a measurement script, not in CI.

**F16. The `NOTE no-vmhwm` mechanism could go (reduction finding, not taken).** It existed because a missing VmHWM changed the judged number. Now it only says that the ceiling was held at the sampled peak. Removing it is a feature removal, about −24 lines with T10-02 and T10-05. That is the architect's call.

### Gates (stage 2)
- **Adversarial pass** (a fresh Opus subagent, read only, on the diff):
  - It recomputed every committed draw's medians from `hwm_re`/`hwm_ez` with the window rule, and all eight match the pinned ones.
  - No blocking defect. Taken:
    - a window VmHWM of 0 is no reading (T10-47);
    - `a_failed_boot_with_a_low_peak_…` had gone vacuous, and now lowers the boots' number after R;
    - nothing pinned the marks to their columns, so `budgetrow-marks` now does (T10-48);
    - two comments said more than the tests hold, and are corrected.
  - Kept as limits: F14. Reported: F15.
- **Reduction pass (diff):** −5 net in code and tests together with the review fixes (+24 −29) · 4 duplicates removed · 0 dead paths removed · 3 protected kept · 1 finding (F16).
  - The cuts: `the_shipped_list_is_empty` (`main_judges_every_class_on_the_shipped_list` holds it), the draws test's derived asserts (its pinned medians hold them), not-judged.txt's repeated figures, one duplicated figure, `budgetrow`'s comment, ci-memory.sh's restated constants, and a no-op struct update.
- **The gate** (bf3c126, under the suite lock, 20:03-20:16Z, load 9.6-12.5, 39-43G free):
  - route: 0 failures;
  - `unit budgetrow budgetlisted mutstale mutverdict`: ALL PASS;
  - every T10 mutant killed by its named check: 47 of 47;
  - Furnace null, main against this head: PASS at -3.6 MiB (752,980 against 749,296 KiB);
  - test-budget.sh's plant: refused `budget`, the medians 262,004 KiB apart (+255.9 MiB).
- **Mutants:** T10-38 retired (F13). T10-41 to T10-48 added: T10-41 to T10-47 on the judge, killed by `unit`, and T10-48 on ci-memory.sh's marks, killed by `budgetrow:budgetrow-marks`.
