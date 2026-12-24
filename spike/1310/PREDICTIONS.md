# TVI-WO-1310 (1): predictions, committed before the measurement

Written 2026-12-24 by 12:56Z (its commit, `9cebd1b`, is authored 12:56:18Z, before the measurement's at 12:59:07Z; "about 13:05Z" here was a wrong stamp, corrected 2026-12-24 after the rebase), on `main` `feab70a`.

**What I had already seen before the work order.** These were in my 12:3xZ bus post for the architect (TVI-WO-1309 S7):
- six CI budget logs (jobs 159421010373, 156500907808, 156438676991, 146438315850, 146413204387 and 146386088189);
- Furnace's F22 runs and S7's runs, compared boot by boot on peak against VmHWM.

So P3 and P4 below are partly seen already. The rest are not:
- the coverage question (P1);
- every other reachable log, including #104's re-run;
- the three candidates' verdicts (P5 to P8).

## What the code says (read, not measured)

The sampler is `tests/1301/replay-1301.sh` L187-205. Every 0.1 s, while Renode lives, it lists `pgrep -f 'enode'` and:
- **`peak_tree_vmrss_kib`** is the largest **sum** of VmRSS over the matched processes in one sample;
- **`vmhwm_kib`** is the largest **single** process's VmHWM seen in any sample. VmHWM is per process, and the kernel's high-water of that process's RSS.

So the two cover the same processes only when one process matches. With k > 1, the sum can rightly exceed every single VmHWM. `max(peak, vmhwm)` then keeps the sum, while `vmhwm` alone would undercount. `ci-memory.sh` records `processes` (k at the peak's snapshot) for each boot.

## Predictions

| # | Prediction | How it is scored |
|---|---|---|
| P1 | Every boot in every reachable table has `processes` = 1 at its peak snapshot: one Renode process, so peak and VmHWM cover the same process. | the `processes` column of every CI log and Furnace table |
| P2 | Of the last 20 `ci` runs, those with a budget job whose log carries VmHWM (since #96, 2026-12-07) number 6 to 12. The rest are docs-only, or older than the column. | `gh api` |
| P3 | No boot's peak exceeds its VmHWM (with k = 1, VmHWM bounds every sample). | gap = VmHWM − peak ≥ 0 in every boot |
| P4 | Only #104's two runs (the EPYC 9V45) miss by more than 5 MiB in a boot. Every other CI runner and every Furnace boot misses by 5 MiB or less. | the largest gap per run |
| P5 | Candidates (a) `max(peak, vmhwm)` and (b) `vmhwm` alone give the same verdict and the same medians on every run, because P1 and P3 make max = VmHWM. | the judge, offline, on each table |
| P6 | (c) "keep peak; refuse `spread` only when VmHWM spreads too" gives the same `spread` verdicts as (a), but its medians are peak medians, so they differ slightly. No run's `budget` verdict changes under any candidate. | the same |
| P7 | #104's first run: the current judge refuses `spread`, and (a), (b) and (c) all pass it. #104's re-run passes under all four. | the same |
| P8 | 1309-F22's 30 Furnace boots (g1, g2, b3): every candidate refuses exactly where the current judge does (g1 main; g2 and b3 both sides), because their VmHWM spreads equal their peak spreads within 2.5 MiB. | the same |
| P9 | **No stop:** no candidate turns a refusal into a pass that VmHWM itself does not support, and P1 holds, so the coverage question needs no handling beyond (a). | P5-P8 |

## The build (after the measurement), predicted

- **(a), as leaned.** For each boot the judge weighs `max(peak, vmhwm)`. A boot with no VmHWM is judged at its peak, with a report line naming it. The header states which number is judged and why.
- **Tests, each with a mutant:**
  - peak under VmHWM, judged at VmHWM;
  - no VmHWM, judged at peak, named;
  - a planted spread that VmHWM confirms, still refused.
- **Re-judged offline,** #104's two runs both pass, and F22's rows refuse exactly where VmHWM spreads.
