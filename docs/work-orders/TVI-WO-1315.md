# TVI-WO-1315: DShot under the guards: a peripheral raises its DMA request, and DMA moves data only on it

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` after `TVI-WO-1311`'s #117 merges, named in the kickoff.
**Branch:** `wo/tvi-1315-dshot`.
**Author:** Claude (architect) · **Builder:** `tvi1311`, strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-25. **Cadence:** measure first and post the table on the bus, then go straight on to the build (no stop unless a flag-and-stop condition hits, (architect, 2026-12-25T07:00Z)), then the build in stages (`docs/process.md` §3), ending in **one PR**.

**Why now.** The DShot work order was named and not written (`docs/roadmap.md:223`; `docs/handoff.md:24`). Its precondition, `1300d`, is done. What it closes:
- **Sentinel-03's HSE ELF refuses on the DShot seam:** `TIMx_DIER.UDE`, `TIMx_DCR.DBL`, `TVI-DMA-REQUEST` on request 15 (`TIM1_UP`), and `DMA_SxFCR.DMDIS` (`TVI-WO-1300d.FEEDBACK.md:20`; `spike/1300d/out/acceptance-r5-full.txt:6-9`).
- **Memory-to-peripheral is not paced** (`docs/roadmap.md:90`): the stock model completes the transfer at the `EN` write.
- **Memory-to-memory never clears `EN`** (`TVI-WO-1313.FEEDBACK.md:59-62`, `:321`, on #114). Silicon clears it, and row D2 confirmed that on the bench (`:101`). The guard clears `EN` only at the end of a peripheral-to-memory transfer (`model/GuardedSTM32DMA.cs:20-24`), so D2's wait never ends on the twin.
- **USART1's receive request, id 41** (`docs/roadmap.md:89`). **Correction:** that row is mostly stale.
  - The USART guard raises the request (`ReceiveDmaRequest`, `model/GuardedSTM32F7_USART.cs:118-119`).
  - The DMA guard lists 41 as raised (`model/GuardedSTM32DMA.cs:1035`).
  - `usart-dmarx` moves bytes (`tests/1305/usart.sh:224-241`).
  - What is still open: the line is a consumer fact with no MANIFEST row (`spike/2100/consumer-platform.py:249`), and no case drives it from firmware. Step 0 says which of these is real.
- **`CHxN` in AF mode with `CCxNE` = 0** (`docs/roadmap.md:81`): it shows NOT CHx where silicon leaves it Hi-Z. That is the GPIO guard's path, outside this fence: see RULING (P1).
- **`TVI-WO-1309.FEEDBACK.md`:**
  - **F10** (`:1035`): `MINC`'s path judges `DIR` = 01 only.
  - **F31** (`:1264-1266`): the timer's update-event load ignores `TIMx_RCR`. **Correction:** the kickoff named F16 (`:1047`). F16 was built in S7 (`:1190`), and F31 is what it left open. It matters here because `TIM1_UP` is raised at the update event, which comes every `RCR` + 1 overflows (p1544).
  - **F26** (`:1279`): one bench row per rule, not per branch. `TVI-DMA-EN` has three branches, and D2 covers only PAR.
- **The 2026-11-30 audit** (`docs/reviews/2026-11-30-fable-audit.md`):
  - **`:141`:** the timer's clock is a platform constant (`frequency: 250000000`, `model/stm32h7-timer-restate.repl:14,27`). Nothing ties it to the RCC guard's clock tree, so a wrong `RCC_CFGR.TIMPRE` (§8.7.7 p392) gives correct-looking DShot timing.
  - **F27** (`:60`): the period (`ARR` ticks where silicon counts `ARR` + 1) and the first edge are kept `stock-wrong` (`model/GuardedSTM32_Timer.cs:756`, `:891`; the audit's `:562,697` have moved). **Measured only (R2).**

**Why together:** it is one mechanism. A peripheral raises its request, and DMA moves data only on it, in the timer, DMA and DMAMUX guards. DShot (timer to DMA) and MAVLink receive (USART to DMA) are its two flight-path users.

**Grounds:**
- `RUL-13` (DShot DMA is in its order), `RUL-17`, `RUL-18`, `RUL-09` (b) (the restate files);
- `TVI-WO-1303.measure.md` (§2.2, §5 Q5 (c): the requests the DMA guard acknowledges), `TVI-WO-1308` (DMAMUX1), `TVI-WO-1307` (the ADC's paced requests, the one paced path today);
- Aethelgard's timer and DMA models, the consumer's burst semantics (`AET-WO-4417` option (c)). Read them at a named commit; never edit them;
- RM0433 Rev 9, held on the build host: `TIMx_DCR`/`DMAR` (§38.4.21-22 p1615-1616), DMA (§15), DMAMUX1 (§17).

## Architect's rulings (ruled 2026-12-25)

- **(R1)** The step-0 measurement starts now, in `spike/1315/` only. Guard edits start after #117 merges.
- **(R2)** F27 changes a convention that Aethelgard's motor witness shares, so it is **measured and reported only**. A paired Aethelgard work order would build it. It is not built here.
- **(R3)** The ~2,500-line ceiling holds (`docs/process.md` §3.4). If the bundle would pass it, USART receive is cut first and stated as a follow-up.
- **(R4)** The armed run's wall time is measured before and after. **A rise over 25% is a stop** for the architect: the last pacing change, `1307`'s ADC requests, raised it 31-41% (`TVI-WO-1307.FEEDBACK.md:125`; `docs/roadmap.md:138`).
- **(R5)** Each new `predicted-fault` rule gets a new `unrun` bench row in `model/bench-checks.tsv`, appended, with ids `1315-1`, `1315-2`, ….

> **What this is.**
> - **(0) Measure first (R1),** with predictions in `spike/1315/PREDICTIONS.md` committed before any measurement:
>   - Sentinel-03's HSE ELF replayed guarded on current `main`, as `1300d` r5 did: every DShot-seam refusal, by rule, first time and count.
>   - What the stock timer and the stock DMA do with `UDE`, `DCR`, `DMAR` and a memory-to-peripheral stream on `TIM1_UP`. What the consumer's models do with them.
>   - Whether the guard can pace a memory-to-peripheral stream one item, or one burst, per request edge. The stock model already waits on requests from a peripheral, which is the path `1307`'s ADC requests use. The guard already reaches the stock DMA's private members for the suspension (`model/GuardedSTM32DMA.cs:1038` onward, `TVI-WO-1305`).
>   - Memory-to-memory: when the stock model finishes, and what `EN` and `NDTR` read after. Then `DIR` = 10 with `MINC` = 0 (F10).
>   - USART1 receive: which part of `:89` is still open (above).
>   - `CHxN` with `CCxNE` = 0: what the GPIO guard's `invertedAFPins` path does, and what a fix costs.
>   - `TIMPRE` (`:141`): does the timer's time base move when `TIMPRE` or an APB prescaler changes? What would a check that the platform's `frequency` matches the RCC guard's timer clock cost?
>   - F27 (R2): the twin's period and first edge against Figure 379 p1558, and the convention Aethelgard's motor witness encodes.
>   - The armed run's wall time on `main`, twice, back to back (R4's baseline).
>   - **Post one table on the bus** (item, what silicon does with its page, what the twin does, the fix, its rule and kind, lines, wall time) and a staging. **Then go on.** No stop, unless a flag-and-stop condition hits.
> - **(1) Build to the ruling, after #117 merges:**
>   - **The timer guard:**
>     - `UDE` raises `TIM1_UP` (and `TIM8_UP`) at each update event, `RCR` counted (F31);
>     - a DMA access to `DMAR` moves `DBL` + 1 registers from `DBA` (p1616);
>     - each field leaves the tag list only for the values the build models.
>   - **The DMA guard:**
>     - a memory-to-peripheral stream on an acknowledged request moves on that request only;
>     - memory-to-memory clears `EN` at its end;
>     - `DMDIS` for the FIFO values DShot writes;
>     - F10's `DIR` = 10 path, judged.
>   - **The DMAMUX guard:** the routing for each newly acknowledged request.
>   - **The USART guard's request hook only:** whatever step 0 shows is open, if R3 leaves it in.
>   - **Each new `predicted-fault`:** in its guard's `PredictedFaults` table, with a bench row (R5). F26: a row for each new branch of a rule that has several.
>   - **A new `firmware/dshot.rs`,** the planted ELF. It arms TIM1 with `UDE`, `DCR` and a DMA2 stream on `TIM1_UP` over a buffer of known frames, and writes what moved to a marker.
>
> It is NOT F27's change (R2), a model of the invalid data a clock-off read returns, a change to Aethelgard, or a new release.

## Exit gate

- A `DMAR` burst moves one `DBL` burst per `TIM1_UP`, counted against the planted ELF.
- Sentinel-03's DShot refusals are gone. Any that stays needs the architect's ruling on the bus, quoted in FEEDBACK with its rule and the reason it stays.
- USART1 receive over DMA moves bytes. If R3 cut it, the architect's ruling on the bus accepting the cut is quoted in FEEDBACK, with the follow-up.
- The enforcing ArduPilot boots (HSI and HSE, `tests/1301/ci-enforcing.sh`) still pass.
- Every new guard path has a mutant, and each is killed by the check its row names.
- The armed run's wall time, before and after, is in FEEDBACK (R4).
- F27's measurement is in FEEDBACK, for the paired Aethelgard work order.
- `docs/work-orders/TVI-WO-1315.FEEDBACK.md`, with every prediction scored and a "For the next release's notes" list. The full CI is green.

## Fences

- **Fence:**
  - the timer, DMA and DMAMUX guards (`model/GuardedSTM32_Timer.cs`, `GuardedSTM32DMA.cs`, `GuardedSTM32H7_DMAMUX.cs`) and their restate files (`model/stm32h7-{timer,dma,dmamux}-restate.{repl,awk}`);
  - the USART guard's request hook only (`ReceiveDmaRequest` and its `Request()` path);
  - `tests/1302/`, `tests/1303/`;
  - a NEW `firmware/dshot.rs`;
  - `spike/1315/`, `docs/work-orders/TVI-WO-1315*`.
- **Not:**
  - **the existing `firmware/` files,** `timer.rs` and `dma.rs` included, nor `supply.rs`, `pins.rs` or `link.x`. A byte change there moves the bench ELFs' sha256s (`TVI-WO-1313.FEEDBACK.md:320`, on #114). `dshot.rs` may use them; it must not change them;
  - `model/Refusal.cs`; the GPIO guard (unless P1 is ruled yes); `tests/1301/`;
  - `tools/`, `.github/`, `tests/ci/` (`TVI-WO-1316`'s); the steering documents; Aethelgard.

## Flag-and-stop conditions

- The armed run's wall time rises over 25% (R4).
- The bundle would pass ~2,500 changed lines (R3): cut USART receive first, then stop if it still would.
- A CI ArduPilot boot gains a record or a refusal.
- A `predicted-fault` whose consequence rests on memory, not a held page.
- A change that would move Aethelgard's motor witness (R2), a bench ELF's hash, or a file outside the fence.

## RULING (P1) (architect, 2026-12-25T07:00Z): (a)

**`CHxN` with `CCxNE` = 0 (`docs/roadmap.md:81`) needs the GPIO guard.** The pin's level comes from the port's `invertedAFPins`, so the timer guard alone cannot make it Hi-Z. The options:
- (a) widen the fence to `GuardedSTM32_GPIOPort.cs`'s `invertedAFPins` path only. No sitting builder holds that file once #117 merges;
- (b) measure in step 0, and leave the build to the GPIO guard's next work order.

**Ruled: (a).** The fence widens to `GuardedSTM32_GPIOPort.cs`'s `invertedAFPins` path only, and only after #117 merges. The fix needs the timer's `CCxNE` and the port's pin together. It sits on the motor path DShot uses, and step 0 prices it.

## Hot files (shared with `TVI-WO-1316` and the sitting work orders)

- `tests/mutants.tsv`: append only, with ids `1315-01`, `1315-02`, ….
- New spike cases go in this work order's own sub-suite file (`tests/1315/dshot.sh`), plus one `DSHOT_CASES` line and its `t_sub` line in `tests/spike.sh`. If 1316's R1 (one suite table) lands first, it becomes one row of that table.
- `tests/ci/times.tsv`: append only.
- `model/bench-checks.tsv`: `TVI-WO-1314` (tvi1313's sitting work order) owns the existing rows. This work order appends only.
- `tests/1302/timer.sh` and `tests/1303/dma.sh`: 1316 changes only their `regen` lines (the generator compares in the image), in one commit. Merge `main` after it.
- 1316's citation index: whichever of the two merges second indexes the other's new page citations.

## Working conditions

- **The owner's direction (Scotty, 2026-12-25):** more builders, and larger per-builder chunks ending in one PR. Quality is not traded: the adversarial pass, the reduction pass, mutants and CI all stand.
- **The builders beside this one:**
  - Tviburi: `tvi1300d` (`1310d`), `tvi1313` (`TVI-WO-1314`), `tvi1312` (`TVI-WO-1316`);
  - Aethelgard: `aet3310`, `aet4415`, `aet4419`, `aet5100`, `aet1325`, `aetslc`, `aetver`;
  - Farfield: `far1107`, `far2100`, `far1111`.
- **Furnace:**
  - every container through `~/bin/capped-run`, at nice 10, one at a time;
  - none started while the host has under 16 GiB available;
  - full gates staggered under the suite lock (`flock -o`).
- **The bus:** `~/.cache/aet-bus/<session>.md`, with notes for the architect to `architect.md`. The table is a note there.
- **Push:** mint the token, `chmod 0600` it, push with `gh-write`, then revoke it. Never merge.
