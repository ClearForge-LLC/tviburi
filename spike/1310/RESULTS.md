# TVI-WO-1310 (1): the measurement, scored against PREDICTIONS.md

Measured 2026-12-24 from 12:58Z, on `main` `feab70a`.

**The data** (`rows/`, one judge table per run):
- **CI's budget jobs from the last 20 `ci` runs**, every attempt: 12 jobs. The other 8 runs were skipped (docs-only pull requests) or still running. Each table is rebuilt from the job's log by `rows.py`.
- **Three earlier CI jobs** from 2026-12-07, the first with the VmHWM column.
- **Furnace's tables:**
  - 1309-F22's 30 boots (`f22-g1`, `f22-g2`, `f22-b3`);
  - TVI-WO-1309 S7's two (`s7-g2`, `s7-g3`);
  - this work order's draft run (`1310-b1`), and its planted 256 MiB run (`1310-b1-plant`).

**How it was checked:**
- `candidates.py` models the judge's rules for main's judge (`now`) and for candidates (a), (b) and (c).
- `judge.sh` builds main's own judge (`feab70a`) in the pinned image and runs it on every table. **Its verdicts and medians equal the model's `now` on all 22 tables.**
- On the CI tables, its medians also equal the medians each job's own log printed. So the rebuilt tables are faithful, and the model is the judge's rules.
- (a) is checked against the Rust judge separately: this branch's judge, run on the same tables, gives the model's (a) verdicts and medians on all 22 (`rejudge.txt`).

## The table

`gap` is VmHWM − the sampled peak, per boot. The spreads are in KiB, main / branch.

| table | runner | peak < VmHWM | largest gap | peak spread | VmHWM spread | now | (a) | (b) | (c) |
|---|---|---|---|---|---|---|---|---|---|
| ci-146386088189 (12-07) | EPYC 7763 | 3 | 232 | 2,008 / 1,976 | 2,008 / 1,976 | PASS | PASS | PASS | PASS |
| ci-146413204387 (12-07) | Xeon 6975P-C | 5 | 4,304 | 3,956 / 3,228 | 1,412 / 1,452 | PASS | PASS | PASS | PASS |
| ci-146438315850 (12-07) | Xeon 6975P-C | 4 | 4,204 | 17,304 / 10,868 | 18,356 / 6,664 | PASS | PASS | PASS | PASS |
| ci-156305325017 (8a8a4fd) | EPYC 9V45 | 6 | **12,364** | 13,360 / 14,204 | 6,680 / 2,076 | PASS | PASS | PASS | PASS |
| ci-156315672828 (6611420) | EPYC 9V45 | 3 | **23,456** | 26,868 / 7,404 | 4,180 / 4,120 | PASS | PASS | PASS | PASS |
| ci-156317119601 (38d4753) | EPYC 7763 | 3 | 1,020 | 1,012 / 1,584 | 788 / 920 | PASS | PASS | PASS | PASS |
| ci-156438676991 (#100) | EPYC 7763 | 1 | 196 | 1,500 / 1,892 | 1,500 / 1,696 | PASS | PASS | PASS | PASS |
| ci-156500907808 (137bea4) | EPYC 7763 | 2 | 240 | 1,212 / 1,852 | 1,212 / 1,652 | PASS | PASS | PASS | PASS |
| ci-156502119235 (f66671e) | EPYC 9V45 | 5 | **29,884** | 30,480 / 7,932 | 4,484 / 512 | PASS | PASS | PASS | PASS |
| ci-159299291520 (e759580) | EPYC 9V45 | 5 | **24,192** | 71,996 / 48,268 | **52,012 / 48,268** | spread, budget | spread, budget | spread, budget | spread, budget |
| ci-159302816985 (a796956) | Xeon 6973P-C | 3 | 1,408 | 1,208 / 752 | 1,308 / 1,404 | PASS | PASS | PASS | PASS |
| **ci-159421010373 (#104, first)** | EPYC 9V45 | 6 | **31,452** | 35,412 / 28,872 | 3,960 / 4,032 | **spread** | **PASS** | **PASS** | **PASS** |
| ci-159436616124 (#104, re-run) | EPYC 9V45 | 3 | **18,132** | 18,028 / 20,004 | 2,432 / 3,220 | PASS | PASS | PASS | PASS |
| ci-159441480422 (ddeaad6) | EPYC 7763 | 4 | 636 | 2,124 / 1,940 | 1,940 / 1,308 | PASS | PASS | PASS | PASS |
| ci-159443420512 (2ec98a5) | Xeon 6975P-C | 5 | 2,912 | 4,636 / 9,368 | 5,340 / 6,456 | PASS | PASS | PASS | PASS |
| furnace-f22-g1 | Core Ultra 7 265K | 1 | 8 | 35,256 / 16,704 | 35,256 / 16,704 | spread (main) | same | same | same |
| furnace-f22-g2 | 265K | 1 | 8 | 53,460 / 59,028 | 53,460 / 59,028 | spread | same | same | same |
| furnace-f22-b3 | 265K | 5 | 2,440 | 89,196 / 96,856 | 89,196 / 96,824 | spread | same | same | same |
| furnace-s7-g2 | 265K | 4 | 2,236 | 42,872 / 54,316 | 45,108 / 54,036 | spread | same | same | same |
| furnace-s7-g3 | 265K | 1 | 2,724 | 48,592 / 53,112 | 51,316 / 53,112 | spread | same | same | same |
| furnace-1310-b1 | 265K | 3 | 2,556 | 50,400 / 50,932 | 52,088 / 52,504 | spread | same | same | same |
| furnace-1310-b1-plant | 265K | 5 | 1,772 | 50,256 / 56,216 | 52,028 / 56,196 | spread, budget | same | same | same |

## The predictions, scored

| # | Result | |
|---|---|---|
| P1 | **held** | All 220 boots in the 22 tables have `processes` = 1 at the peak's snapshot, so the sum and the single process's VmHWM cover the same process. |
| P2 | **held, at the edge** | 12 budget jobs in the last 20 runs, every one with VmHWM. The budget job also runs on each push to `main`, which I had not counted on. |
| P3 | **held** | No boot's peak exceeds its VmHWM; every gap is ≥ 0. |
| P4 | **failed** | The EPYC 9V45 misses by more than 5 MiB in **all 6 of its runs** (12.1 to 30.7 MiB), since 2026-12-20, not only on #104. Every other runner misses by at most 4.3 MiB, and Furnace by at most 2.7 MiB. The 9V45 is a 4-core runner where the 0.1 s sampler misses, not a one-off. |
| P5 | **held** | (a) and (b) give the same verdict on every table, and the same medians, since max(peak, VmHWM) = VmHWM wherever P1 and P3 hold. |
| P6 | **held** | (c) gives (a)'s `spread` verdicts everywhere, and no `budget` verdict changes under any candidate. But (c)'s medians are the sampled ones, and the miss moves them. On f66671e main's median is 711,028 KiB sampled against 718,500 by VmHWM: +7.7 MiB under `now` and (c), +0.4 MiB under (a). |
| P7 | **held** | #104's first run: `now` refuses `spread`, and (a), (b) and (c) pass it, because VmHWM spans 3,960 and 4,032 KiB. The re-run passes under all four. |
| P8 | **held** | F22's three runs refuse under every candidate exactly where `now` does (g1 main; g2 and b3 both sides). VmHWM spreads equal the sampled ones within 32 KiB. |
| P9 | **held: no stop** | The one verdict any candidate changes, #104's first run, is a pass VmHWM itself supports (4 MB spread). The coverage is the same process in every boot. |

## What the measurement supports: (a)

- **(a) and (b) agree on every table here.** (a) is the one that stays right if a boot ever matches more than one process. The sampled sum can then rightly exceed every single process's VmHWM; (a) keeps the sum, and (b) would undercount.
- **(c) leaves the sampled medians in the `budget` verdict.** There the miss biases one side; on f66671e by 7.3 MiB.
- **A boot with no VmHWM** (none in these 220) is judged at its sampled peak, and the report names it. That is the work order's (2).

## Findings for the work order's FEEDBACK

- **The bands are on CI too, and they refuse `budget`, not only `spread`.**
  - Job 159299291520 ran on `e759580`, a docs-only push, so both sides had the same release.
  - Its boots fall in two bands, about 718 MB and 767 MB: the 48 MB RssAnon step of 12-07, in VmHWM, so real RSS.
  - Main drew 3 low and 2 high, the branch 2 low and 3 high. The medians came out 46.9 MiB apart (46.8 MiB judged by VmHWM), and `budget` refused a change that costs nothing.
  - No candidate cures this, since the bands are in VmHWM. It is outside this work order's fence (the budget, the boot count and the GC pin are not to change). It is for the architect, beside 1309-F22.
- **P4's premise was wrong.** I took the 9V45 for new on #104; it has served this job since 2026-12-20.
