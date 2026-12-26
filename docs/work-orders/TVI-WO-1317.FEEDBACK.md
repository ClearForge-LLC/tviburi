# TVI-WO-1317 FEEDBACK (in progress: this PR carries F16, step 0 and (b); (a) is next)

**What this PR is** (architect, 2026-12-26 16:00Z: "If (a) isn't built yet, push (b)'s record and F16 as the PR, say (a) is next, and park"):
- F16, fail closed (c947e11), with its gate;
- step 0's predictions, probes and four measured blocks, which name the cause;
- (b)'s guard-free repro script, whose time box was spent without naming Renode's mechanism.

It does not carry R3-R6: the storm firmware, `tests/1317/storm.sh`, the floor, or their mutants and `times.tsv` rows. **(a) is next**, on this branch. The adversarial and reduction passes, P6 and P7 scored, and the "For the next release's notes" list come with it.

## Where it stands

Branch `wo/tvi-1317-refusal-wall`, at `/scratch/forge/tviburi-1317`, with main `004066d5` merged.

**Commits:**
- **c947e11, F16 (TVI-WO-1310d), ruled fail closed.**
  - A boot with no whole-boot VmHWM is a failed boot. The ceiling reads the largest of `peak_kib`, `vmhwm_kib`, `hwm_re` and `hwm_ez`. `NOTE no-vmhwm` and its test are deleted.
  - The reviewer's probe is rebuilt as `f16_the_reviewers_probe_refuses`.
  - T10-01 to T10-05 are deleted, because F16 removes their anchors, as #122 retired T10-38. 1317-01 to 1317-07 guard the new fault and the ceiling max; 1317-02 (`[self.peak_kib]`) is subsumed by 03, 05 and 06, and kept knowingly.
  - `tests/spike.sh:265`'s pinned `budgetrow` text lists the new fault.
  - Both are named fence widenings for this commit only (architect, 2026-12-25T21:30Z).
  - Gate, 21:47-21:50Z:
    - route 0 failures;
    - `unit budgetrow budgetlisted mutstale mutverdict` ALL PASS;
    - 1317-01 to 07 killed by `unit`;
    - the 21 surviving judge rows (T10-06 to 19, 41 to 47) still killed.
- **09a3425:** `spike/1317/PREDICTIONS.md`, P1-P7, and `spike/1317/probe.sh`, written before any run.
- **2a6976a, 38d1e1c, d70ba5e:** the probe's fixes.
  - 7c3399c and 570e848 verify with the bisect's own kit script.
  - `psc-29`, the inverse diagnostic that builds on 570e848.
  - The sampler moved to `spike/1317/sample.sh`, with Renode's CPU ticks.
- **df4e54a:** main 269365b merged (#128 pin, #129). `tests/mutants.tsv` holds main's 1318-01, then 1317-01 to 07. Route and the stale scan are clean.

**Step 0, block a** (back to back, 23:16-23:32Z, load 9.3-12.8, cut at 300 wall s):

| probe | refusals by 300 s | wall per refusal in the stretch | refusals per virtual s | first refusal |
|---|---|---|---|---|
| 7c3399c | 13,222 | 19.9 ms | 2,938 | DIER.UDE |
| 570e848 | 269 | 985 ms | 2,685 | PSC = 0x29 |
| 7c3399c + `psc-narrow` | 398 | 669 ms | 2,176 | PSC = 0x29 |

- **P1: the ratio holds (49x), but the ranges missed.** I predicted 9,000-10,700 refusals for 7c3399c and 280-350 for 570e848, at 10-15 ms and 0.3-0.5 s per refusal. The runs gave 13,222 and 269, at 19.9 ms and 985 ms. The miss was posted on the bus at 04:3xZ on 12-26.
- **P4's main half holds:** the PSC row alone puts the cost back on 7c3399c.
- **The stretch's refusals are identical on both sides.** Over virtual 5.90-5.99 s there are 89 each of `TIMx_DCR.DBL`, `DMA_SxFCR.DMDIS` and `DMAREQ_ID`, one triplet per DShot frame. The guest's console lines match to within 0.03 µs of virtual time.
- **The bad side spends about 45x the wall per virtual second:** about 3 s per frame, against about 60 ms.
- **Not yet separable:** with equal refusal density, wall per refusal and wall per virtual second move together (P2 open).
- **Checked and rejected as the mechanism:** the stock timer with ARR under its count. Renode v1.17.0, infrastructure 066a7f13, `BaseClockSource.cs:315-319`, resets the count once. The good side's TIM1 also counts 4.8x faster.

**Step 0, block b** (back to back, 04:04-04:30Z on 12-26, load 9.7-13.9, cut at 300 wall s):

| probe | refusals (or would-refuse) by 300 s | virtual s reached |
|---|---|---|
| 570e848 + `psc-29` | 12,751 | 10.25 |
| b3b452e, enforcing | 296 | 6.00 |
| 7c3399c recorded | 355,343 would-refuse | 9.65 |
| 570e848 recorded | 329,163 would-refuse | 9.50 |
| 7c3399c + `ug-narrow` | 10,912 | 9.65 |

- **R2 holds:** pre-#124 main is bad.
- **P3 holds.**
- **P4 holds:** the PSC row's value alone carries the cost. `psc-29` stands in for `psc-any`, which cannot be built on 570e848.
- **P2 leans true.** On `bl-b3b`, the busiest thread runs at about 78% of a core, so the bad side is busy, not waiting. The good side is not comparable yet: `sample.sh` sums live threads only, so whole-process `stat` is next. (The 0s at each series end are after Renode exited.)
- **Posted on the bus as a pending flag-and-stop,** with options (a)-(c). The next step is the mechanism search, which is measurement only.

**Step 0, block c** (05:21-05:41Z on 12-26, load 6.9-14.5): 570e848 against 570e848 + `psc-29`, one value apart, with every peripheral access logged (`PEXTRA="sysbus LogAllPeripheralsAccess true"`, WALLCAP 600).
- **P5's guess is refuted.** It guessed more guarded accesses per virtual second on the bad side, from a poll that waits longer. Over virtual 5.95-6.10 s the logs have 157,119 lines against 156,631, with the same top entries: `timer5.Counter` reads 15,566 against 15,459, and the `spi2`, `nvic` and `adcM1S2` counts all within 1%. The guest makes the same accesses on both sides. Posted on the bus.
- **The only difference in state:** after the refused write, timer1 keeps PSC = 0xC7 with ARR = 7, CCER = 0x1111 and CR1 = 0x85. The good side runs PSC = 0x29 with the same ARR, at about 4.8x the tick rate.
- **P2 holds.** On every bad run (`bl-570`, `acc-570`, `bl-b3b`) the 2 s samples gain 0 or 3 refusals, with one 2. Each frame's triplet lands within 0.2 us of virtual time, and frames are 1 ms apart. So the wall goes between frames, not into each pause.
- **The bad side's CPU is one long-lived thread** at about a full core (`acc-570`: about 104 ticks/s, process-wide). The good side's CPU runs in threads that exit.
- **Next:** block d, which is `psc-pass` (the refused PSC word still reaches the stock timer) and `bl2-570` with the busiest thread named. If `psc-pass` is fast, the stock timer's state carries the cost, which is outside the fence. If it is slow, the cause is the guard's own state, which is inside it.

**Step 0, block d** (05:47-05:57Z on 12-26, load 12.2-17.1, cut at 300 wall s):

| probe | refusals by 300 s | virtual s reached | busiest thread |
|---|---|---|---|
| 570e848 + `psc-pass` (PSC = 0x29 still refused, recorded and paused; the word also reaches the stock timer) | 9,725 | 8.66 | `Shell_thread` |
| 570e848 (`bl2-570`, rerun) | 311 | 5.99 | `machine-0.cpu[0`: 17,535 user ticks, 13 system |

- **The cause is the stock timer's state after the refused write, not the guard and not the pause.** With the refusal, its record and its pause all kept, letting the stock model take PSC = 0x29 makes the run good. Dropping that one word makes it bad.
  - Put back alone makes it bad: `bl-570`, `bl2-570`, `acc-570`, and `psc-narrow` on 7c3399c.
  - Taken out alone makes it good: `psc-29`, `psc-pass`, and recorded 570e848.
- **The wall goes to Renode's guest CPU thread, in user time,** with the guest's bus accesses unchanged (block c). Stock TIM1 at PSC = 0xC7, ARR = 7, CEN = 1 costs about 45x the wall per virtual second of PSC = 0x29 at the same ARR. Why Renode's timer or clock source costs more in that state is not found; that code is outside the fence.
- **That is the flag-and-stop "the cause is outside the fence: in Renode or the stock models"** (and "the only fix that works moves a refusal or an allow-list value"). Nothing is built. Options are posted on the bus for a ruling.

**The ruling (architect, 06:35Z on 12-26):** "1317's stop, ruled (b), then (a)". "(c) is refused." "The exit gate's 'fixed pre-#124 replay at 1.25×' is struck by this ruling: the cost isn't ours to fix under R1." "F16 (c947e11) stays on this branch and ships with 1317's PR."

**(b), the guard-free repro: the 60 minutes were spent and the mechanism is not named.** `spike/1317/stock-timer/` (a bare Cortex-M7 with the stock `STM32_Timer`, replaying the guest's TIM1 writes) ran its first case only. The script's stdin pipe held its container, and the suite lock, from 06:36Z to 15:05Z, blocking tvi1314's gate7. Disclosed on the bus; the script is fixed but not rerun. The one case measured, a WFI loop, executed 1 instruction, which says nothing about the cost.

## Next: (a), per the 06:35Z ruling

1. **Step 0's storms (P6) and floor (P7),** posted on the bus before building, as R3 asks.
   - The good storm's refusals leave the stock timer cheap.
   - The mutant storm leaves TIM1 at PSC 0xC7, ARR 7.
   - So the case catches the class: a refusal that leaves a stock model costly.
2. **The build:**
   - `firmware/storm.rs`;
   - `tests/1317/storm.sh`, enforcing, which fails under the refusals-per-wall-second floor, printing the count, the wall and the floor;
   - its `SUITES` row;
   - mutants from 1317-08;
   - `tests/ci/times.tsv`.
3. **Then:** the adversarial pass, the reduction pass, and this file's full form (P1-P7 scored; "For the next release's notes").

**For the next release's notes** (draft, to be completed with (a)):
- A refused write can leave a stock Renode model in a state that is much costlier to emulate. Sentinel-03's dropped `TIMx_PSC` = 0x29 left stock TIM1 at PSC 0xC7, ARR 7, and the run took about 45x the wall per virtual second. It is Renode's cost, not the guard's: the 1.25x exit line was struck by the architect's 06:35Z ruling, "the cost isn't ours to fix under R1".
- F16: a boot with no whole-boot VmHWM is now a failed boot, and the budget ceiling holds the largest of the four memory readings.
