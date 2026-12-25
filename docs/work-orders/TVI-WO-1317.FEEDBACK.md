# TVI-WO-1317 FEEDBACK (in progress)

## Where it stands (parked 2026-12-25 about 23:55Z, when the phone window closed)

Branch `wo/tvi-1317-refusal-wall` at `/scratch/forge/tviburi-1317`. It is local only, not pushed.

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

- **P1 holds** (49x).
- **P4's main half holds:** the PSC row alone puts the cost back on 7c3399c.
- **The stretch's refusals are identical on both sides.** Over virtual 5.90-5.99 s there are 89 each of `TIMx_DCR.DBL`, `DMA_SxFCR.DMDIS` and `DMAREQ_ID`, one triplet per DShot frame. The guest's console lines match to within 0.03 µs of virtual time.
- **The bad side spends about 45x the wall per virtual second:** about 3 s per frame, against about 60 ms.
- **Not yet separable:** with equal refusal density, wall per refusal and wall per virtual second move together (P2 open).
- **Checked and rejected as the mechanism:** the stock timer with ARR under its count. Renode v1.17.0, infrastructure 066a7f13, `BaseClockSource.cs:315-319`, resets the count once. The good side's TIM1 also counts 4.8x faster.

## Next

1. **Block b** (`/scratch/forge/tvi-1317/step0b.sh`, queued under the suite lock; log `step0b.log`, outputs `kit/p17/`). It runs `psc29-570`, `bl-b3b`, `rec-7c3`, `rec-570` and `ugnarrow-7c3`, with CPU ticks in each `.series`.
   - Busy CPU on the bad side means guest or model work.
   - Idle CPU means a wait in the pause or resume path.
2. **If `psc29-570` is good, the cause sits behind the PSC row's value.** Find the mechanism (P5's split) before building anything. A cause in a `Fields` value is the work order's flag-and-stop: post it, with the options, for a ruling.
3. Then the storms (P6), the floor (P7), the build, and this file's full form.
