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
  - **Measured and ruled after #109's CI hit it** (2026-12-24T17:21Z, the floor rule): see the last section, and 1310-F7.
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

## After #109's CI: the step, and the floor rule (ruled 2026-12-24T17:21Z)

**What happened.** #109's CI `budget` (run 51616705816, job 159542779679, an EPYC 9V45, on `9376de5`) refused `spread` on both sides.
- Boots 1–4 of each side sat at 718–724 MiB of VmHWM. Boot 5 of each sat one step up: main at 765,884 KiB, the branch at 766,264 KiB.
- The medians differed by +0.6 MiB.
- This time the kernel's own high-water mark spread, not the sampler. The judge refused correctly, as built. The architect ruled no re-run until the cause was known.

**1310-F7 · My premise was too narrow** · `spike/1310/RESULTS.md` · measurement (my error) · ruled.
- I read #104's 4.7 MiB VmHWM span as typical of the 9V45, and 1310-F3 named the step without a rate. So "CI green" was exposed to it.
- The rate, from `spike/1310/STEP.md` (`steps.py`, 23 tables, the plant left out):
  - **Levels.** The judged number sits on levels about 48 MiB apart.
  - **By runner,** boots above their runner's base level:
    - EPYC 9V45: 7 of 70, in 2 of 7 runs;
    - EPYC 7763: 0 of 50;
    - Xeons: 0 of 40;
    - Furnace: 49 of 70, on three levels.
  - **Position.** The step is not the last boot: by position 1 to 10 the counts are 4 3 2 3 3 4 4 3 5 2.
  - **Clustering.** It is weakly clustered by run: 5 of 7 9V45 runs are clean, P = 0.055 if boots were independent.
  - **Kind.** It is RssAnon, with AnonHugePages 0 on every row. Threads, RssFile and wall time are the same in both bands.
  - **Not background GC.** Every boot reported `concurrent=False`.

**The cause, probed on Furnace** (one container, outside the lock, as ruled; `spike/1310/probe.txt`): the step is **not the GC's sequence, nor the managed heap left at the end.**
- **What the probe recorded.** 20 boots of one tree sat on all three levels: 1 at level 0, 9 at level 1, 10 at level 2. Their peak RssAnon was about 640, 690 and 735 MiB.
- **The GC state was the same in every boot.** Each ended with 7 gen2 collections and 285 to 287 gen0. The last GC left 230 to 240 MiB committed, about 215 MiB of heap and 6 to 9 MiB fragmented.
- **What that does not rule out.** The step is either native memory, or a managed commit that the GC returned before the end; a probe read at the end cannot tell the two apart. Its gen1 count (7 or 20) does not follow the level either.
- **The next probe, if ordered,** is per mapping (`/proc/PID/smaps`) at the peak. A 64 MiB-aligned anonymous arena would point at glibc's malloc (`MALLOC_ARENA_MAX`). GC regions would point at the heap (`DOTNET_GCgen0size`, `GCRetainVM`).
- **Caveat.** Furnace runs under capped-run's GC hard limit and CI runs bare, so this is evidence of the mechanism, not proof for CI.
- **First try.** The probe's first try (`Process`, which Renode's Python cannot import) printed nothing. Its 20 boots also sat on Furnace's levels.
- **Not built.** No knob is built in 1310, as ruled.

**The rules, scored offline** (`spike/1310/rules.py` → `rules.txt`, on the judged number):

| rule | null tables pass (23) | plant | null + 31 MiB passes | null + 33 MiB refused as `budget` | F3's 3/2 vs 2/3 |
|---|---|---|---|---|---|
| now: spread ≤ 32 MiB a side, the medians | 14 | refused | 12 | 19 | `budget`, falsely |
| inner: spread over the inner 3 | 17 | refused | 15 | 19 | `budget`, falsely |
| min: minimum against minimum | 23 | refused | 19 | 19 | pass |
| **floor: a majority in the floor band, its medians** | **18** | refused | 16 | 20 | **`spread`, honestly** |

**The ruling (17:21Z):**
- (ii) the floor rule, built inside the fence;
- (i) the probe runs outside the lock, and a knob is not built in 1310;
- (iii) min: no, since "it can never say that it couldn't resolve";
- more boots: no, for now.

**Built:**
- **The floor band.** Each side's floor band is its counted boots within the budget (32 MiB) of its lowest.
  - A side is judged by its floor band's median.
  - `spread` refuses by name when the band is not a majority of the side's counted boots.
  - A boot above the band is named: `NOTE above-floor: main boot 5 at 765884 KiB, 47136 KiB over its side's floor of 718748 KiB, left out of its median`.
- **The known limit,** in the judge's header and here: **a main that draws only high boots against a real +33 MiB branch passes under every rule, this one included; the step (48 MiB) is larger than the budget (32 MiB).**
- **Tests,** from 23 to 26:
  - #109's ten boots, verbatim: they pass on their floor medians, with both high boots named.
  - 159299291520's ten boots, verbatim: refused `spread` by name, because the branch's floor holds 2 of 5.
  - A step that every branch boot takes is refused `budget`.
- **Two tests re-planted under the new rule, not weakened.** One high boot of five now passes, by the ruling. So `a_spread_wider_than_the_budget_refuses` and `a_spread_that_vmhwm_confirms_is_still_refused` each plant three of five over the floor. Each still refuses `spread` at 1 KiB over the band, and passes at its edge.
- **Mutants:**
  - T10-06 judges all counted boots' median instead of the floor's;
  - T10-07 drops the majority check.

**Re-judged offline** (`spike/1310/rejudge.txt`, this judge, every table): equal to `rules.py`'s floor column on all 24 tables.
- #109's job (159542779679) passes, with both boot 5s named above the floor.
- 159299291520 is refused `spread` (the branch's floor holds 2 of 5).
- The plant is refused `budget` alone, at +201.9 MiB, inside test-budget's 128 to 512 MiB window.
- On Furnace, 4 of 7 tables are refused `spread`, because their majority is off the floor.

**Gate for this push**, per the 17:21Z lock note:
- **Outside the lock, one container at a time** (g3, on `975b7cf`, 17:36–17:44Z, load 8.97 → 17.28, MemAvailable 43–45 GiB):
  - route: pass.
  - `test-budget.sh`: ALL PASS. The plant is refused by 'budget spread', the medians 259,320 KiB apart.
  - Enforcing: PASS.
  - `ci-memory.sh`, for the record: refused `spread` by name, as predicted for Furnace. Main's floor band held 2 of 5 boots, the branch's 1 of 5, and the other boots were named above it, 37–51 MiB up. The floor medians differ by +9.2 MiB.
- **On the final judge** (`unit`, `ALL PASS`, 26 tests): T10-01..07 are all killed in the harness, and each kill was read by hand.
  - The reviewer's `<` for `<=` now fails the spread test.
- **CI's shards are the full gate.** Per the lock note, the shard sweep ran only in CI.

**A vacuous kill, caught.** The first harness run on the floor rule (`c0fe794`) reported all seven T10 mutants killed. It also reported `unit` FAILED, because the code did not compile (an untyped `partition`), so every "kill" was a build failure, not a test catching a mutant. I typed the partition (`ed5b806`), and `unit` passed before I trusted any kill. I then re-ran all seven and read each one's failing tests by hand. The rule I carry: a mutant run means nothing until the clean tree's `unit` passes in the same run. The architect asked for this to be kept here (18:10Z).

**Adversarial pass on the floor rule.** A fresh reviewer read the diff and `rules.py`'s floor, without my conclusions.
- **It found no defect.** The band's edge, the majority, failed boots and the ceiling all match the ruling and the model. T10-06 and T10-07 are each killed for their stated reason. The two re-planted tests still pin their edges.
- **Taken:** the majority edge had no even-count case, and `<` for `<=` survived. One assertion now pins it: 3 of 6 in the band refuses.
- **Left, as minor:**
  - `NOTE above-floor` also prints on a side refused `spread`, where the medians are advisory.
  - One anomalously low boot anchors the floor and refuses `spread`, as the old rule and the model also do.

**Reduction pass (diff):** the #104 test's own (peak, VmHWM) builder became the shared `pairs` helper, used by three tests. −1 duplicate · nothing else to remove.

## TVI-WO-1310b: the majority window replaces the floor band (ruled 2026-12-24T19:19Z)

**The defect** (the architect's, from tvi1311 and tvi1312's CI). The floor band anchored at a side's lowest boot, so one low boot became the side's whole median. On `budget-tests`' 256 MiB plant:
- CI job 159627704233 (tvi1311, an EPYC 9V74): the branch had one boot at 839,416 KiB and four at 954,328–957,276. The floor read the plant at +95,700 KiB.
- CI job 159652231833 (#112, a Xeon 6975P-C): main had one boot at 799,452 KiB and four at 861,944–866,968. The floor read +123,156 KiB.
- Both fall under `test-budget.sh`'s 131,072 KiB lower bound, so `planted-256-MiB` failed on every code PR.
- 1310's adversarial pass had seen the low anchor ("one anomalously low boot anchors the floor and refuses `spread`") and I rated it minor, because it refused. It refused the wrong thing: `spread` plus a `budget` read from the wrong median.

**Built** (`089c787`):
- **The window.** It is the 32 MiB (the budget, inclusive) that holds the most counted boots, and a tie goes to the lower window. A fullest window can always slide up to its lowest boot, so only windows starting at a boot are tried, in ascending order. A side is judged by its window's median, and each boot outside it is named (`NOTE outside-window`).
- **`spread`** refuses when the window holds no strict majority.
- **No `budget` claim while `spread` refuses.** The MEDIANS line is kept in its shape and tagged `(advisory: \`spread\` refused, so no budget is claimed)`.
- **Tests,** from 26 to 30:
  - #109's 159542779679 passes, with both boot 5s named;
  - both plant tables, verbatim, refuse `budget` alone;
  - 159299291520;
  - 3 low/2 high;
  - overlapping majority windows, where the lower wins;
  - the even-count tie, which refuses `spread`, claims no `budget`, and judges the lower window. Row order does not choose it.
- **Re-planted, not weakened:** `a_spread_wider_than_the_budget_refuses` and `a_spread_that_vmhwm_confirms_is_still_refused` planted 3 high of 5, which is now a majority window. Each now plants three levels (2/2/1), and the first keeps its 3-of-6 case.
- **Mutants:**
  - T10-06 and T10-07 re-anchored;
  - T10-08 (the lowest window, i.e. the floor band) added;
  - T10-09 (ties to the higher window) added;
  - T10-10 (`budget` claimed under `spread`) added.

**1310b-F1 · 159299291520 refuses `budget`, not `spread`** · ruling's expectation vs the rule · pinned as the rule gives it, flagged 19:24Z.
- Main's three low boots (718,292 / 718,388 / 718,904) are a strict majority, and so are the branch's three high (766,876 / 767,084 / 767,512).
- The medians differ by +48,696 KiB.
- With 5 boots on two levels some window always holds 3, so `spread` fires only on three levels or an even split.
- This is the window rule's one null-table refusal of 23 (`rules.txt`).
- **It is a regression on the criterion that chose the floor at 17:21Z.** That table marked `now` and `inner` "`budget`, falsely" on this split, and the window does the same. So does `rules.txt`'s "main 0, branch 3 high", a true +0 MiB.
- The window turns the floor's honest `spread` into a false `budget` whenever the two sides' majorities sit on different levels of the step.
- **Ruled 20:07Z: yes, it is the window's known limit.** "It's a false red, never a false green: fail-closed, which is the side I'll accept." It is named with 159299291520 in the judge's header, and the test pins it as the rule gives it.

**1310b-F2 · #112's plant reads +59,212 KiB under the window rule** · `test-budget.sh`'s bound · flagged, test untouched.
- `budget` refuses it, but `planted-256-MiB` still fails its 131,072 KiB lower bound on that runner.
- No rule can reach the bound there: the branch's highest boot minus main's lowest is 126,624 KiB.
- On the Xeon 6975P-C the 256 MiB plant measured about 58 MiB over main's majority, against about 212 MiB on the EPYC 9V74 and on Furnace. That gap is the plant's or the runner's, not the judge's.
- **Ruled 20:07Z: a question about the plant.** Is its memory all resident? Does it touch every page, and can the GC or the allocator hand it back? If the plant is the cause, make it deterministic in this PR; if not, report and don't widen.
- **Measured: the plant is not the cause, so it is unchanged** (`spike/1310/plant.py` → `plant.txt`; Furnace, main `ac68070` against the plant, 5 rounds, smaps at each sampled peak, one container outside the lock, 20:10–20:13Z, load 7.1 → 20.3).
  - **By construction** (`PlantedUnmanaged256MiB.cs`): it writes one byte in every 4 KiB page (AnonHugePages is 0 on every runner row, so these are 4 KiB pages). It is unmanaged, so the GC never sees it. `Marshal.AllocHGlobal` of 256 MiB is above glibc's mmap threshold, so it gets its own mmap, and it is never freed: a static field holds it. The kernel could take it back only by swap, and the CI runner has 14.8 GiB available of 16.
  - **At the peak, in all 5 branch boots,** there is a mapping of 262,148–299,148 KiB with 262,144–262,224 KiB resident: the plant, whole. In 4 boots the kernel merged it with an adjacent anonymous mapping. TVIBURI-PLANTED was printed in 5 of 5 boots.
  - **What falls short is the rest of the process.** Its anonymous Rss without the plant: main 681–728 MiB (median 683), the branch 581–729 (median 641).
    - The moving parts are glibc's 64 MiB-aligned arenas and one anonymous mapping of 50–74 MiB that is not aligned. That mapping is in 4 of 5 main boots and in 1 of 5 branch boots.
    - So the judged difference here is +223,140 KiB (the medians of every boot), the plant less about 33 MiB.
  - **On #112's runner the same holds in its own numbers.** RssAnon at the peak was main 775 MiB against 657 on the EPYC 9V74, while the branch's was 829 against 862. Main's non-plant memory sat about 118 MiB higher on that Xeon, and the branch's lower. The judged difference moved with the rest, not with the plant.
  - **Not reached, and not widened:** whether the plant itself moves the rest. Over 5 boots, the branch's rest sits about 42 MiB lower on Furnace, inside the levels' own spread. The Xeon cannot be probed from here.

**1310b-F3 · `test-budget.sh`'s {budget, spread} can no longer occur** · ruled 20:07Z (b).
- With no `budget` claimed under `spread`, a plant run with no majority window fails as `spread` alone. It is still red, under a different name.
- **Ruled (b):** keep the clause; `test-budget.sh`'s planted case also accepts {spread} alone when the MEDIANS line is tagged advisory and its difference is in the same window (over 131,072 KiB, at most 524,288), beside {budget} and {budget, spread}. "A `spread` refusal fails CI either way, so the plant still proves a real growth can't pass." The test is in the fence by that ruling.
- Built: the case reads the advisory tag from the judge's MEDIANS line; the difference is parsed as before.

**Scored** (`spike/1310/rules.py` → `rules.txt`, with a `window` column and the two plant tables in `steps/`):

| rule | null pass (23) | null refused by `budget` | null + 31 MiB passes | null + 33 MiB as `budget` | plants | F3's 3/2 vs 2/3 |
|---|---|---|---|---|---|---|
| floor (1310) | 18 | 0 | 16 | 20 | 1 `budget`, 2 `spread` with `budget` | `spread`, honestly |
| **window** | **22** | **1** | 19 | 19 | all 3 `budget` alone | **`budget`, falsely** |

**Re-judged** (`spike/1310/rejudge-window.txt`): this judge, on all 26 tables, gives `rules.py`'s window column on every one. The plants differ by +206,706 (Furnace), +212,140 and +59,212 KiB.

**Mutants, by hand** (separate cargo target dirs, the clean tree in the same run: 30 passed): T10-01..10 all killed by test failures, not by build errors.
- T10-08 fails three tests: the plants, 159299291520 and the three-level spread.
- T10-09 fails the two tie tests.
- T10-10 fails the even-count tie.

**Adversarial pass on the window.** A fresh reviewer read the diff and `rules.py`'s `window` without my conclusions. It traced every new test and every mutant by hand.
- **No defect found:**
  - The fold keeps the lowest of the fullest windows.
  - The edge is inclusive, and the `&&` short-circuit prevents a u64 underflow.
  - An empty or all-failed side gives `too-few-boots` without panicking.
  - Row order does not choose the window.
  - `spread` on one side alone drops the `budget` claim, through the same predicate as the advisory tag.
  - `rules.py` matches the Rust, tie rule included.
- **Minor:**
  - T10-08 leaves the `size` closure unused. That is a warning, not an error, and it compiled and failed tests in the hand run.
  - `rejudge.txt` and the floor section above keep the old `above-floor` text, as history.

**Gate, outside the lock, one container at a time** (on `48ebeb1`, 19:27–19:35Z, Furnace's Core Ultra 7 265K, load 28.5 → 33.9 → 27.3, MemAvailable 40–42 GiB):
- route: pass.
- `ci-memory.sh`, for the record: it refused `spread` on both sides (each side's fullest window holds 2 of 5; Furnace's levels). The MEDIANS line read −12.4 MiB, tagged advisory. No `budget` was claimed.
- `test-budget.sh`: **FAIL** `planted-256-MiB`.
  - The judge's 30 unit tests passed.
  - Main's boots sat on four levels (756,484–897,164 KiB), with its fullest window holding 2 of 5, so `spread` refused. The plant's +145,738 KiB was printed as advisory and not claimed as `budget`.
  - So the refusal set was `spread` alone. This is 1310b-F3 on a real run. Under the floor rule, g3 passed the same step as 'budget spread' (17:36Z).
  - On Furnace this step is now red whenever main's boots spread across three levels or more. Whether CI's runners hit that is for CI to show.
- **Again on `b953731`**, after the 20:07Z test change (20:14–20:17Z, load 10.4 → 9.9, MemAvailable 42–43 GiB):
  - route: pass.
  - `test-budget.sh`: ALL PASS. The plant was refused by 'budget' alone, +262,318 KiB (+256.2 MiB).
  - That run did not exercise the new `spread`-alone path. Its two greps were checked by hand on the real MEDIANS line from `48ebeb1`'s failure: the advisory tag matches, and the difference is read as 145,738.
- CI's shards are the full gate.

**Reduction pass (diff):** nothing to remove.
- The "`spread` refused" predicate is read twice, in `judge` and `report`. Both read the one `refusals` list, and a helper would add lines.
- `STEP` is shared by the two re-planted tests.

## TVI-WO-1310c: the plant on the Xeon 6975P-C (ruled 2026-12-24T22:53Z and 2026-12-25T00:00Z)

**1310c-F1: the budget on main today can't see about 200 MiB of late growth on the Xeon 6975P-C.** This is a fact about main's `budget` job, not just its test.

**What happens on that runner** (#116's probe, job 159775790686; spike/1310/gen0/ci-159775790686.txt):
- Every boot, main's and the branch's alike, rises to about 768–800 MiB by 4.5 s. RssAnon then falls about 215 MiB by 5–6 s.
- Main's judged peak, `max(peak, VmHWM)`, is that early spike: 796–800 MiB.
- Main's highest VmRSS after 6 s is 585–601 MiB.
- So any growth that arrives after the spike and stays under the spike's height doesn't move main's judged peak or the branch's. The gap is about 200 MiB here.
- A branch that adds 150 MiB of steady memory after start-up would pass the 32 MiB budget on this runner.

**The 256 MiB plant shows it.** The plant is made at about 5–6 s, by the first guard's module initializer. It is fully resident: its mapping holds 262,256–262,400 KiB of Rss in 5 of 5 branch boots, VmSwap is 0, and AnonHugePages is 0. The rest doesn't shrink: the branch's later level is the plant plus about 6 MiB over main's. The plant still reads only +77 MiB in this draw, and +53 and +58 MiB in #112's (jobs 159735320208, 159652231833).

**Other runners:**
- On an AMD EPYC 9V45 (job 159771849813) the spike masks about 62 MiB, and the plant reads +213 MiB.
- On Furnace (Core Ultra 7 265K) the high phase lasts past the plant, so nothing is masked (+259 MiB).
- In general: judged difference ≈ growth − (main's judged peak − main's later level), whenever the growth arrives after the spike.

**The cause: gen0's budget is ruled out, and the cause is still open.**

Forcing `DOTNET_GCgen0size` to 200 MiB on Furnace reproduces the mechanism (spike/1310/gen0/gen0.txt): main's peak becomes an 800 MiB spike at 2.6 s, gen0 collections fall from about 291 to 29 a boot, and the plant reads +158 MiB.

But the 6975P-C doesn't pick a large gen0 budget at start-up. The plant prints `TVIBURI-PLANTED-GC` (GC.CollectionCount(0/1/2), GC.GetTotalAllocatedBytes()) when it plants, and every runner had about the same GC history by then (spike/1310/gen0/ci-*.txt, furnace-d540803-planted-gc.txt):

| runner | collections gen0/gen1/gen2 | allocated |
|---|---|---|
| Xeon 6975P-C, jobs 159786834738 and 159787301674, 10 boots | 8/6/5 in every boot | 686–691 MB |
| EPYC 7763, job 159786976770 | 9/6/5 (one boot 13/6/5) | 688–698 MB |
| Furnace (265K) | 6–7/4–5/4–5 | 697–710 MB |

A 200 MB budget against about 26 MB would show up as about 3 gen0 collections against 25 or more over 690 MB. Instead the counts match, and most start-up collections are full ones (gen2) everywhere.

So, per the ruling (2026-12-25T00:00Z), the gen0 cap (option 1) isn't built. The spike's height, and when its fall comes relative to the plant, still differ by runner for a reason not yet found.

Those two draws read the plant at +78,702 and +58,826 KiB; main's spike was about 768–828 MiB there and its later level about 595–644 MiB.

**The GCINFO diagnostic (ruled 2026-12-25T00:45Z; draws by real pushes only, ruled 01:25Z).** The plant prints `TVIBURI-PLANTED-GCINFO` from GC.GetGCMemoryInfo() when it plants. Each push below records the draw before it. All figures are MB, one line per branch boot, in spike/1310/gen0/.

It is meant to tell two readings apart:
- (a) the early spike is freed start-up heap the GC still holds committed, and the fall is the GC returning it. On the 6975P-C that return comes before the plant; on the others, after.
- (b) the spike is outside the GC heap.

On the 6975P-C, (a) predicts committed ≈ heap at plant time.

| draw | runner | heap | committed | committed − heap | fragmented | last GC (index, gen) | the plant |
|---|---|---|---|---|---|---|---|
| Furnace, c6ab4dd, 00:46–00:49Z, load 5.5→9.0 | Core Ultra 7 265K | 207 (one boot 234) | 444 (401) | 238 (168) | 6.3 (1.0) | 7, gen2 (6, gen0) | +213.4 MiB, pass |
| run 51696891740, job 159809169853, c6ab4dd | EPYC 7763 | 224–231 | 361–366 | 130–141 | 0.5 | 9–11, gen0–1 | +221.0 MiB, pass |
| run of 2160d1c (push 1), job 159824007111 | EPYC 9V45 | 209 | 330–371 | 121–162 | 5.8–6.2 | 8–13, gen0–1 | +207.7 MiB, pass |
| run of 826bc34 (push 2), job 159831012899 | EPYC 9V74 | 208–231 | 334–366 | 125–157 | 0.8–6.1 | 8–12, gen0–1 | +237.9 MiB, pass |
| run of d0697f8 (push 3), job 159835436070 | EPYC 9V45 | 209 | 366–371 | 157–162 | 6.0–6.1 | 8–11, gen0–1 | +212.8 MiB, pass |

On all four the plant comes before the fall: about 8 s on Furnace (~200 MiB), about 12–16 s on the EPYC 7763, about 10–11 s on the EPYC 9V45 (~100 MiB) and about 12 s on the EPYC 9V74.

Before the diagnostic, run 51692285435 (job 159794260774, 2ae5d8c) drew a 6975P-C: FAIL, +119.7 MiB (main 799,864 KiB, branch 922,404 KiB), with collections at plant 8/6/5 in every boot over ~692 MB.
- That makes six 6975P-C draws, all failing: +52.9 and +57.8 MiB (#112, jobs 159735320208 and 159652231833), and +76.9, +76.9, +57.4 and +119.7 MiB (#116, jobs 159775790686, 159786834738, 159787301674 and 159794260774).

**The time box closed (02:00Z) without a 6975P-C draw of the diagnostic.** All three pushes allowed (2160d1c, 826bc34, d0697f8) drew EPYCs (9V45, 9V74, 9V45).
- The diagnostic doesn't separate (a) from (b) on the runner that matters.
- Everywhere it did run, the GC held 120–240 MB committed over a 207–231 MB heap when the plant was made. That is free space, not fragmentation (under 7 MB). On each of those runners the fall comes after the plant.
- That fits (a), but it doesn't prove it: (a)'s prediction is about the 6975P-C, and that runner was never measured.
- No fix is proposed. The bound the plant is held to, per runner class, is the architect's to rule on, as this test's known limit (ruled 2026-12-25T00:45Z).


### The 02:15Z ruling: on the 6975P-C the budget says NOT JUDGED

There is no per-runner bound on the plant. A loosened bound would turn the test green while the budget stays blind there, so it was refused, as option 2 was. The rule is that a gate that judged nothing counts for nothing. The real fix is TVI-WO-1310d (a judge that sees growth after the start-up spike), and the list empties when it lands.

**Built (107e00e, then the trim below):**
- **The list:** `tools/tviburi-budget/not-judged.txt` is its only home. It holds one CPU model per line, now `Intel(R) Xeon(R) 6975P-C`, citing 1310c-F1 and the six draws. The judge takes it in by `include_str!`, and test-budget.sh reads the file.
- **The judge:** usage is now `tviburi-budget RUNS.tsv MODEL`. A missing or empty MODEL is exit 2. `verdict(boots, model)` decides:
  - on a listed model it gives only `NOT JUDGED: runner class MODEL, where main's early spike masks about 200 MiB of later growth (1310c-F1)` and exit 3, never PASS, REFUSE or MEDIANS;
  - on any other model it gives today's report, with exit 0 or 1.
  - So 3 is distinct from 1 (refused) and 2 (unreadable).
- **ci-memory.sh:** it reads the model once, from the host's `/proc/cpuinfo`, and passes it to the judge.
  - The boots still run on a listed runner. The table stays printed, and a 6975P-C draw still records the probe and GCINFO numbers 1310d needs.
  - A failed `pinned` or `witnessed` check still overrides the exit to 1, which is still red.
- **test-budget.sh**, the planted case, has two exclusive paths:
  - Listed host: it wants exit 3, exactly that line for this host's own model, and no other verdict line, with every boot planted.
  - Any other host: the unchanged 128 MiB check, which wants exit 1, so a NOT JUDGED there fails.
- **Unit tests (33):**
  - `the_list_is_the_measured_one` pins the list;
  - `a_listed_runner_is_not_judged` covers a passing table, the plant's, and one with a failed boot;
  - `an_unlisted_runner_is_judged_as_today` covers the EPYC 9V74, 9V45 and 7763, the Xeon 6973P-C, the 265K, a longer name, a shorter name, the empty model and a comment line.
- **Mutants:**
  - T10-11-judgesListed is killed by `a_listed_runner_is_not_judged`;
  - T10-12-notJudgedEverywhere is killed by `an_unlisted_runner_is_judged_as_today`;
  - T10-13-notJudgedExitsZero is killed by `a_listed_runner_is_not_judged`.
  - Each was killed by hand in its own target dir, by test failures, not build errors. Through `tests/mutants.sh` (TVIBURI_MUTANTS, 02:15Z, load 18.5) the result was ALL MUTANTS KILLED.

**Proved on Furnace, one container at a time, outside the lock** (02:15–02:25Z, load 13.9–18.5, MemAvailable 42–44 GiB):
- **The real tree** (Furnace is not listed): judged; the plant refused at +282.0 MiB (by `spread`, advisory medians, the 20:07Z clause); ALL PASS.
- **Spike A**, a copy listing Furnace's model with its unit tests made to follow: `NOT JUDGED: runner class Intel(R) Core(TM) Ultra 7 265K, …`, exit 3; test-budget's case says "not judged … (exit 3)"; ALL PASS.
- **Spike B**, a copy whose judge takes in the Xeon-only list while the file test-budget reads lists Furnace: the judge judged (`budget`, exit 1), and test-budget FAILED the listed path, as it must.
- The spike copies were made from `git archive` in /scratch/forge/tvi-1310c/nj; nothing in the tree has a hook for them.

**Adversarial pass** (a fresh reviewer, read-only, on 107e00e): no serious defect in the gate. No path turns a 3 into a 0 or a PASS, and there is no environment override.
- **Findings and what was done:**
  - The model was trimmed by the judge but not by the two scripts. Both scripts now trim trailing whitespace. Real cpuinfo has none, and the failure would have been red, not a false pass.
  - `spike/1310/judge.sh`, the 1310 rejudge tool, calls the judge with one argument. Its trees predate the new argument, and passing one would break them, so it is left as is and retired for trees from 107e00e on.
  - A listed runner can never go green. That is what the ruling asks for: CI is red with the NOT JUDGED reason, and then one rerun-failed-jobs is legitimate.
- **Mutation gaps it named:**
  - test-budget.sh's listed-path conditions have no mutant. They are exercised only on a listed host, and spike B shows that path fails a judged run.
  - The judge's `trim`/`is_empty` guard has none either.

**Reduction pass (diff):** nothing to remove; 2 kept and stated.
- The model read (`sed` on /proc/cpuinfo) appeared in ci-memory.sh and test-budget.sh. test-budget reads the host itself, so its check doesn't rest on the step's own report. (Since #116's review both read it through tests/1201/runner-class.sh's `runner_cpu`, below.)
- The NOT JUDGED text is in the judge, its unit test and test-budget's `want`. The two tests pin what the gate prints.
- The probe (the sampler and the fixture's address, GC and GCINFO lines) stays until 1310d. The 6975P-C's GCINFO is still unmeasured, and the boots run on a listed runner, so the next draw there records it.

### #116's review (04:20Z): the architect's correction, and four fixes

An independent reviewer read `a25eac1` and found no defect in the build. The correction is to the 02:15Z ruling itself, and the architect recorded the error as theirs. That ruling had `budget-tests` pass on a listed runner once it saw NOT JUDGED. A draw with `budget-tests` on a 6975P-C and `budget` on an EPYC would then go green with no plant judged. A PR that broke ci-memory.sh's sampler could merge on that draw. Before #116 the same draw was red. That breaks the rule that a gate which judged nothing counts for nothing.

**Ruled and built (91223ff, then the adversarial pass's f459c17):**
- **`budget-tests` on a listed class** still checks the step: exit 3, exactly this class's NOT JUDGED line and no other verdict line, the plant in every one of at least 5 boots.
  - Then it ends `NOT JUDGED: budget-tests ran no plant judgement on runner class <model> (1310c-F1)`, exit 3. It is never green.
  - Any failure still exits 1, on a listed class too. So a broken run is never NOT JUDGED and never earns the rerun.
  - The one rerun-failed-jobs applies to it, as to `budget`.
  - The class is read before any case, so `--no-boots` on a listed class ends NOT JUDGED as well.
- **One home for the shell side.** `tests/1201/runner-class.sh` is sourced by both scripts and holds four functions:
  - `runner_cpu`, the model read;
  - `listed_class`, the lookup in not-judged.txt;
  - `listed_planted`, the step check;
  - `budget_tests_end`, the last line and the exit.
  ci-memory.sh and test-budget.sh now read the model one way, the judge's: both ends trimmed, and only then are empty lines and `#` comments dropped. Before, the scripts trimmed the trailing end only and filtered comments before trimming.
  - A known gap: the shell's `[[:space:]]` is ASCII, while Rust's `trim` also strips Unicode blanks such as U+00A0. No `/proc/cpuinfo` holds those.
- **A new case, `tests/spike.sh` `budgetlisted`.** It drives the four functions from a planted cpuinfo and a planted list: indented and trailing blanks, an indented comment, an empty model, part of a name, another class's line, a second REFUSE, MEDIANS or PASS line, too few boots, an unplanted boot, and the end on listed and unlisted classes with and without a failure.
- **The judge:**
  - `model_arg` takes the argument count, the trim and the empty check out of `main`, so a test and a mutant can reach them.
  - `not_judged(list, model)` and `verdict(boots, list, model)` take the list as an argument. `a_listed_runner_is_not_judged`, `an_unlisted_runner_is_judged_as_today` and the new `a_list_is_read_trimmed_then_filtered` use a list of their own, so they keep running when 1310d empties not-judged.txt.
  - Only `the_list_is_the_measured_one` reads the compiled-in list. 35 unit tests.
- **Mutants:**
  - T10-11 and T10-12 are re-anchored.
  - T10-14..T10-19 (`unit`) cover the argument count, trim and empty check, and the list's trim, empty-line filter and comment filter.
  - T10-20..T10-37 (`budgetlisted`) cover every condition of the four shell functions. T10-33, `budget-tests` exits 0 on a listed class, is the architect's.
  - Through `tests/mutants.sh`: T10-11..T10-34 were all killed at 91223ff (04:19-04:20Z, load 5.05). The 18 `budgetlisted` rows were all killed again at f459c17 (04:22Z, load 6.07). Each was killed by its intended check: for example T10-33 by `budgetlisted-end`, T10-29 by `budgetlisted-step-other`, T10-37 by `budgetlisted-step-verdicts`.
- **The date:** the 00:00Z ruling was 2026-12-25, not 2026-12-24 (two places above).

**Proved on Furnace with real boots** (f459c17 copies, one container at a time under the suite lock, 04:22-04:28Z, load 6.07-7.32, MemAvailable 45 GiB). Main is e110180, and each copy lists Furnace's model with its unit test made to follow:
- **Spike A:** the step printed `NOT JUDGED: runner class Intel(R) Core(TM) Ultra 7 265K, …`. `budget-tests` printed its own NOT JUDGED line and exited 3, with no `ALL PASS`.
- **Spike A with T10-33 applied:** the same output, but exit 0, green. That is the hole the correction closes. `budgetlisted` kills that mutant.
- **The real tree** (Furnace is not listed; `test-budget.sh origin/main`): ALL PASS, the plant refused by `budget`, at a25eac1 by +212.5 MiB and at the pushed head's tree (2fb4539, 04:29-04:32Z, load 6.19) by +213.4 MiB (218546 KiB). Route on it: exit 0, 0 inventory failures.
- The wiring that `budgetlisted` can't reach (the class read, the `if`, the final call in test-budget.sh) is held by these two runs and, in CI, by a listed draw.

**Adversarial pass** (a fresh read-only reviewer, on 91223ff): no serious defect. It traced each mutant to its intended assertion and found none equivalent or vacuous.
- **Fixed in f459c17:**
  - `--no-boots` on a listed class exited 0.
  - The end's listed guard, its failure guard and the verdict-line alternation had no mutant (now T10-35..T10-37, with REFUSE and MEDIANS plants).
- **Stated in runner-class.sh:** the Unicode trim gap. Also, an unreadable not-judged.txt reads as unlisted in the shell. That fails the step regardless, because the judge takes the file in when it is built.
- **Kept:** the NOT JUDGED text appears in the judge and in `listed_planted`'s `want`. A drift fails closed (exit 1).

**Reduction pass (diff):** −1 duplicate, −1 dead guard, 2 kept and stated.
- **The duplicate:** the cpuinfo read, once a `sed` pipeline in each script, is now `runner_cpu`.
- **The dead guard:** `[ -n "$cpu" ]` in the lookup. The empty-line filter after the trim already keeps an empty model unlisted (T10-26).
- **Kept:**
  - The lookup in Rust (`listed`) and in shell (`listed_class`): budget-tests reads the list itself, so its check does not rest on the judge it tests.
  - The NOT JUDGED text pinned in the tests, as before.
