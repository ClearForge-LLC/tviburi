# TVI-WO-1310 FEEDBACK: the memory budget judged on the kernel's high-water mark

**Branch:** `wo/tvi-1310-budget-vmhwm`. It was measured on `main` `feab70a`, then rebased onto `1f6dfd4` (#108, docs only). **Builder:** Claude (tvi1309's session), 2026-12-24 from 12:55Z.

## What was built

- **The judge** (`tools/tviburi-budget/src/main.rs`) weighs each boot at `max(peak_kib, vmhwm_kib)`: candidate (a), the lean, which the measurement supports.
  - This applies to the medians, `spread` and the ceiling.
  - Whether a boot counts is unchanged: it still needs a sampled peak, so a boot with no sample is not rescued by its VmHWM.
  - **A counted boot with no VmHWM** is judged at its sampled peak, and the report names it: `NOTE no-vmhwm: main boot 3 has no VmHWM, judged at its sampled peak`.
  - **The header is the contract.** It says which number is judged and why (the sampler's miss, #104), why the larger and not VmHWM alone (a summed sample over several processes may exceed one process's VmHWM), and that this reverses the 2026-12-07T02:41Z ruling.
- **Tests** (the judge's own, 18 → 23):
  - #104's ten boots, verbatim: they now pass;
  - VmHWM over the sample counts toward `budget` and the ceiling;
  - a sampled sum over VmHWM is judged at the sum;
  - a counted boot with no VmHWM (None or 0) is judged at its peak and named, and a boot that does not count is not named;
  - a planted spread that only VmHWM shows is still refused.
- **Mutants T10-01..05**, each killed in the harness (`tests/mutants.sh`, `unit`). Each kill was also applied by hand and cargo's failures read:

  | id | mutation | killed by |
  |---|---|---|
  | T10-01 | peak only | the #104 test, the spread VmHWM confirms, VmHWM over the sample, the parse test |
  | T10-02 | no boot named | the no-VmHWM test |
  | T10-03 | `min` for `max` | 8 tests, among them all five new ones |
  | T10-04 | VmHWM alone, falling back to the peak | the sum over VmHWM, the spread test, the ceiling test |
  | T10-05 | uncounted boots named | the no-VmHWM test |
- **`tests/spike.sh` `unit`** also runs `tools/tviburi-budget`'s `cargo test` (+2 lines). Without it no spike case reaches the judge, and no mutant of it can be killed (1310-F1, ruled inside the fence).
- **`tests/1301/ci-memory.sh`'s comment** at the VmHWM read now says it is judged, and why (1310-F2, the fence widened for it).
- **`spike/1310/`:**
  - the predictions (committed first, `9cebd1b`) and the measurement (`RESULTS.md`);
  - the 22 tables rebuilt from CI logs and Furnace runs (`rows/`, `rows.py`);
  - the candidates' model (`candidates.py`), checked against main's Rust judge (`judge.sh`);
  - this branch's judge re-run on every table (`rejudge.txt`).
- `tests/1301/ci-memory.sh`'s judge call is unchanged. It already hands the judge `runs.tsv` with `vmhwm_kib`.

## Predictions and what failed

Scored in full in `spike/1310/RESULTS.md`: **P1-P3 and P5-P9 held, and P4 failed.**
- **P4 failed:** I predicted only #104's two runs would miss by more than 5 MiB. In fact the AMD EPYC 9V45 misses by 12.1 to 30.7 MiB in all 6 of its runs, since 2026-12-20. Every other CI runner misses by at most 4.3 MiB, and Furnace by at most 2.7 MiB. I had taken the 9V45 to be new on #104.
- **P9, the stop condition, held:** the one verdict any candidate changes (#104's first run) is a pass that VmHWM supports (a 4 MB spread). Every boot has one process, so the two measures cover the same process.
- **The build's predictions held:**
  - re-run offline, #104's two runs both pass (+0.2 and +0.3 MiB);
  - every Furnace table refuses where VmHWM spreads, and only there;
  - F22's three runs refuse exactly as before.

## The acceptance

- Unit tests, each with a mutant: see the tables above.
- **The three logs:** see `spike/1310/rejudge.txt`. It was run on the judge at `95520af` and again at `fac12a5`, after the adversarial pass, and all 22 rows are the same both times.
  - #104's first run (job 159421010373): PASS, +0.2 MiB. It was refused `spread` before.
  - Its re-run (job 159436616124): PASS, +0.3 MiB.
  - F22's g1, g2 and b3: refused `spread` exactly where VmHWM spreads (g1 main; g2 and b3 both sides).
- This file, every prediction scored.
- CI: on the PR. On Furnace the full gate passed, and its `budget` step refused as the work order predicts (below).

## Findings


- **1310-F1 · The judge's mutants need `tests/spike.sh`** · `tests/spike.sh` `t_unit` · scope (a reading of the fence) · asked 12:57Z · **ruled 2026-12-24T13:20Z:** "one cargo test line for tools/tviburi-budget in tests/spike.sh t_unit is inside 'their tests'. The mutants must die in the harness, not by hand." Done (`90316f9`).
- **1310-F2 · `ci-memory.sh`'s comment was false** · `tests/1301/ci-memory.sh` L119-121 · process · **fence widened 13:20Z:** "rewrite it to say what is now judged and why (cite TVI-WO-1310)". Rewritten. `docs/handoff.md` L28 (protected) still names the draft branch `wo/tvi-budget-vmhwm`, now `wo/tvi-1310-budget-vmhwm`: for the architect's docs pass.
- **1310-F3 · The bands are on CI too, and they refuse `budget`** · CI job 159299291520 (`e759580`, a docs-only push to `main`, EPYC 9V45) · limit (measurement) · beside 1309-F22, for a later work order · **the architect's**.
  - Both sides carry the same release. Their boots fall in two bands, about 718 MB and 767 MB: the 48 MB step of 2026-12-07, here in VmHWM, so real RSS.
  - Main drew 3 low and 2 high, the branch 2 low and 3 high. The medians differ by +46.9 MiB, and `budget` refused a change that costs nothing.
  - No candidate cures it. Its cure would touch the boot count or the GC, which this work order fences out.
- **1310-F4 · The EPYC 9V45 is where the sampler misses** · `tests/1301/replay-1301.sh`'s 0.1 s poll · limit · none (VmHWM now bounds it).
  - On the 4-core 9V45, 6 of 6 runs miss by 12 to 31 MiB. On the EPYC 7763 and the Xeons the miss is at most 4.3 MiB.
  - The out-of-process sampler (1309-F22) would not change the judged number now. It stays in the backlog only for the breakdown at the peak.
- **1310-F5 · VmHWM is read only while Renode lives** · the same loop · limit · none.
  - A rise in the last 0.1 s before exit is missed by the sample and by the VmHWM read alike. Every gap measured is ≥ 0, so it has not shown.
- **1310-F6 · PREDICTIONS.md carried a wrong time** · `spike/1310/PREDICTIONS.md` L3 · process (my error) · none. It said "written at about 13:05Z", which is after the measurement's 12:58Z. Its commit (`9cebd1b`, authored 12:56:18Z) precedes the measurement's (`913ace7`, 12:59:07Z), so the order the work order asks for held. Only the stamp was wrong. It is corrected in its own commit, and the predictions are untouched.

## Adversarial pass

A fresh reviewer read the diff and the work order, without my conclusions. It found no defect that turns a refusal into a pass.

| # | Finding | Verified | Outcome |
|---|---|---|---|
| 1 | "VmHWM alone, falling back to the peak" survived every test, yet "the larger, not VmHWM alone" is the reason for (a) | yes | **fixed**: a sum over VmHWM is judged at the sum; T10-04 |
| 2 | The `no-vmhwm` NOTE named boots that do not count ("judged at its sampled peak" for a boot not judged at all) | yes | **fixed**: counted boots only, tested on main; T10-05 |
| 3 | A NOTE restricted to the branch would survive | yes | **fixed**: the test names a main boot |
| 4 | The header: "the high-water mark of the largest one" is loose; "every boot measured" rests on the peak snapshot's `processes` | yes | **fixed**: the wording names the largest VmHWM read, and spike/1310's 220 boots |
| 5 | The ceiling loop runs `peak()` over uncounted branch boots too; `candidates.py` skips a boot with no peak | yes | unchanged: the ceiling covered uncounted boots before too, and such a boot is `failed-boot` either way |
| 6 | `candidates.py` cited `run.sh`; RESULTS said "46.9 MiB" where the VmHWM medians give 46.8; (a)'s check against Rust is `rejudge.txt` | yes | **fixed** in the spike notes |
| 7 | The fence: `tests/spike.sh` and `tests/mutants.tsv` are "their tests" only by a reading; `ci-memory.sh`'s comment is false | yes | ruled inside (1310-F1); the comment rewritten (1310-F2) |

## Reduction pass

A fresh reviewer ran the four questions over the diff.
- **Taken:** the sum test's comment restated the header (−2), and `judge.sh`'s grep had a dead `fall` alternative (0 lines).
- **Declined:** dropping T10-01 because T10-03 subsumes it. T10-01 is the exact pre-work-order judge, and the acceptance pairs the peak-under-VmHWM test with it.
- **Kept as the measurement's method:** `candidates.py`'s model of the judge, which is checked against the Rust judge both ways.
- **Copies outside the fence, reported:**
  - `ci-memory.sh`'s comment (1310-F2, since rewritten);
  - `docs/handoff.md` L28, which still says the draft is on `wo/tvi-budget-vmhwm` (1310-F2).
  - The v0.3.0 notes' "next work order" line is a record of that day, so it stays.

Reduction pass (diff): −2 net · 1 duplicate removed · 1 dead alternative removed · 1 protected kept · 2 findings (1310-F2)

## Costs

- **Gate,** run on Furnace under the suite lock.
  - **g1** ran on `bb99cf1`: before the rebase, the form of `90316f9`, the head before the adversarial and reduction passes.
    - Route exit 0. The shard: cases and mutants, 1393 of 1393, exit 0 (13:01-15:19Z, load 9.13 → 3.00, MemAvailable 45-46 GiB). `test-budget.sh` exit 0, and enforcing PASS (15:26Z, load 17.30).
    - **`ci-memory.sh` refused `spread` on both sides, as predicted:** this box's bands are in VmHWM too. Every boot's VmHWM equals its sampled peak. Main spans 747,364-848,376 KiB, the branch 749,928-851,448 KiB, and the medians differ by −86.0 MiB. This is 1309-F22's bimodality, which this work order does not touch.
  - **On `fac12a5`** (rebased, the judge's last change; 15:26Z, load 18.24): `unit` ALL PASS, and T10-01..05 ALL MUTANTS KILLED. Each kill was also read by hand. The offline re-judge was unchanged on all 22 tables.
    - The commits after `90316f9` touch only the judge, its tests, `mutants.tsv`, `spike/1310/` and `ci-memory.sh`'s comment. The shard's other cases do not reach them. The commits after `fac12a5` are text only: `rejudge.txt`'s header, PREDICTIONS' stamp, and this file.
  - **g2, on the final head:** the budget, its tests and enforcing again, since `test-budget.sh` drives the judge directly. **It did not run.** It was queued at 15:29Z behind TVI-WO-1311's spike and 1312's full gate on the suite lock. It was withdrawn unstarted at 15:38Z on the architect's ruling (15:37Z): "CI is the authority, so don't wait for g2 on Furnace." CI runs the same steps on the PR.
- **Disk:** `/scratch/forge/tvi-1310` holds 42 GiB, mostly the gate's boot outputs. It is pruned to text at merge (the CI logs and `runs.tsv` that this file cites are kept).
