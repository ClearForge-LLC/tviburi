# TVI-WO-1317 step 0: predictions, written before any run

Committed before the first probe. Each probe is `spike/1317/probe.sh TAG COMMIT MODE [DIAG]`. It runs 1300d r5, Sentinel-03's HSE replay, cut at 300 wall s. The kit is 1315's step-0 kit, copied to `/scratch/forge/tvi-1317/kit` with only its own paths changed. Its command is the bisect's own, from that kit's `caps.log` (15:36-15:41Z):

```
UDR=0 WALLCAP=300 RETYPE=drop HSE=16000000 ADC_LEVELS="adcM1S2:10:1.40" EXTRA="…usart6.bin true" bash replay-br.sh r5 1 guarded TAG
```

The sampler beside Renode records three things every 2 s: the wall, the record count, and the console's last virtual stamp. "The stretch" starts at the first refusal (virtual about 5.9 s) and ends at the cut.

Two definitions:
- **Wall per refusal:** the stretch's wall over its refusals.
- **Wall per virtual second:** the stretch's wall over the virtual time it covered.

Runs go one at a time on Furnace, back to back, with the load given for each.

## What is already known (not predicted)

1315 F1's bisect, judged by refusals by 300 s:
- 7c3399c: 9,505 (good);
- 570e848: 317 (bad);
- refusal mix: about one third `DMA_SxFCR.DMDIS` on both sides (3,168 and 105).
- On be7fecf, Renode reached the stretch after about 180 s, so each side's stretch is about 120 s of wall.

Two facts read from the code since:
- **Recorded mode lets the write through** (`model/Refusal.cs:46-48`, RUL-19). Under 570e848, `TIMx_PSC` = 0x29 therefore takes effect in recorded mode, and TIM1 is not in the enforcing run's state.
- So "recorded is fast, hence the cost is the pause" (the work order's reading of tvi1311's 519 s) does not follow. A fast recorded run on 570e848 is equally explained by the guest never entering the refused-PSC state.

## Predictions

**P1. The bisect reproduces** (enforcing, 300 s):
- 7c3399c reaches 9,000-10,700 refusals;
- 570e848 reaches 280-350;
- b3b452e (pre-#124 main) is bad, at 280-350.
- Wall per refusal over the stretch: 7c3399c 10-15 ms; 570e848 0.3-0.5 s. The ratio is at least 25x, against the stop's 3x.

**P2. The guest is slow, not the pause.** Wall per virtual second over the stretch is at least 20x larger on 570e848. The virtual density of refusals stays within 1.5x of 7c3399c's, about 3,000 per virtual second (the work order's reading).
- So the extra wall is spent between refusals, in the guest's virtual time.
- It is not spent per refusal: at least 80% of the bad side's wall is not attributable to a longer pause.

**P3. Recorded mode:**
- 570e848 recorded is fast. Its wall per virtual second over the stretch is within 1.5x of 7c3399c recorded, because PSC = 0x29 takes there.
- 7c3399c recorded and 7c3399c enforcing are within 2x of each other.

**P4. Which of 570e848's three changes carries the cost** (confidence about 60%):
- **PSC narrowed alone carries at least 80% of it.**
  - 7c3399c + `psc-narrow` is bad: under 500 refusals by 300 s.
  - 570e848 + `psc-any`, the inverse, is good: over 5,000.
- **EGR.UG narrowed alone is good:** 7c3399c + `ug-narrow` gives over 5,000.
- **`Unchanged` called with nothing narrowed is good**, within 1.5x of 7c3399c. This is the third probe, built after the two above as 570e848 with every changed `Fields` row restored to 7c3399c's. It runs only if the PSC pair leaves the cause open.
- **If P4 holds, that is the flag-and-stop "a `Fields` row's value"**, and R1 forbids moving it.
  - I stop with the evidence and look for the mechanism after the refused PSC: what the guard or the stock timer does differently while TIM1 runs on PSC 0xC7 with ARR 7.
  - A mechanism inside the fence, for example a guard path that runs per timer event or per guarded read in that state, is a fix that moves no value. It is in scope.

**P5. Where the wall goes, per refusal.**

| Part | 7c3399c (good) | 570e848 (bad) |
|---|---|---|
| Guard's evaluation (field checks, plus `Unchanged` on 570e848) | under 0.05 ms | under 0.05 ms |
| Pause (`Refuse` to paused) | 1-5 ms | the same |
| Kit's resume | about 3 `RunFor` quanta per refusal, at 3-10 ms each | the same quanta |
| Guest's work in those quanta | | at least 10x more wall per virtual second |

- The bad side's guest work most likely means more guarded register accesses per virtual second: a polling loop on a TIM1 or DMA register that waits longer, or forever, with PSC held at 0xC7. Its accesses each take the guard's C# path.
- How it is measured, after P1-P4: a diagnostic build under `spike/1317/` that counts each guard's accesses by register and times `Refuse` with a `Stopwatch`. Its counts are printed every 1,000 refusals, as a record on the logger channel, so a run cut at 300 s still has them. Renode's counters (`sysbus.cpu ExecutedInstructions`) are read only if they can be read without changing the run.

**P6. A planted storm:**
- **One that refuses only at an audited field check over and over** (a `DMA_SxFCR.DMDIS` storm) does not reproduce the ratio, as the monitor `DMAR` repro did not: within 2x of the good side.
- **One that leaves TIM1 at a refused PSC with a small ARR, and polls as Sentinel-03 does**, reproduces at least 10x, if P4 holds. Its PSC must be one that still refuses after #124, so not 0x29 (R2).
- The combined storm behaves as the second.

**P7. The floor (R3).** It is set from the storm's own numbers: the good side over the mutant side at three times margin each way, on the 1.53 slowest-class factor. Predicted: the good storm at least 100 refusals per wall s on Furnace, the bad at most 5. That gives a floor of about 20 per wall s, with the good side's case under R5's 120 s.

## Order, and where each answer stops the work

1. The P1 baseline pair: 7c3399c, then 570e848, enforcing. If they are within 3x, **stop** (the work order's first flag).
2. The P4 PSC pair: 570e848 + `psc-any`, then 7c3399c + `psc-narrow`. If the PSC row carries it, **stop and post** before any storm work (P4).
3. b3b452e enforcing; the recorded pair (P3); 7c3399c + `ug-narrow`.
4. The split (P5), then the storms (P6) and the floor (P7).
