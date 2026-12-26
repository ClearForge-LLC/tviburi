# TVI-WO-1315 FEEDBACK

Builder: `tvi1311`, 2026-12-25.
- **Step 0:** predictions committed first (`spike/1315/PREDICTIONS.md`, 7ef70b4), then measured (`spike/1315/RESULTS.md`). The table and the staging went on the bus. There was no stop.
- **Rulings:**
  - **Step 0:** R2 (F27 measured only), R3 (2,500 lines), R4 (armed wall time, a rise over 25% is a stop), R5 (a bench row per new predicted-fault rule), P1 (a) (the fence widens to the GPIO `invertedAFPins` path).
  - **13:55Z:** the refusing-run wall time is its own finding; PSC 0x29 allowed as the RM formula, not probed, with bench row 1315-1; the GPIO work after the witness check; prune each stage's probe trees.
  - **14:30Z:** Q1-Q3 (quoted under F7, F12 and F13), the witness check (F14), and the wall-time bisect (F1).
  - **15:05Z:** Q4 (a), H04 (quoted under F13); the three build notes go to FEEDBACK as written (F3, F5, F6): "The FTH change narrows nothing silicon allows, and Table 114 p652 is the right page."
- **One PR:** the timer, DMA, DMAMUX and GPIO guards, `firmware/dshot.rs`, and `tests/1315/dshot.sh`.

## The predictions, scored

P1-P9 are scored in RESULTS.md; their scores are repeated here. P3's and P6's prices and P10 are scored against the build.

| # | Predicted | Measured | Score |
|---|---|---|---|
| P1 | r5's four DShot refusals on main, first within 1 ms, counts ±10%, nothing new | The four, UDE at r5's exact time, counts within 0.1%; and PSC = 0x29 refuses once (1309 S6a narrowed PSC after r5) | ✔ four / ✘ "nothing new" |
| P2 | The stock timer has no DMA request; the stock DMA moves memory-to-peripheral whole at EN; the consumer paces | All three (STM32_Timer.cs:224, :989-990; STM32DMA.cs:236-245) | ✔ |
| P3 | Pacing through the stock wait-on-request path, 150-300 lines in the DMA and timer guards | No stock path waits for a memory-to-peripheral request (`OnGPIO` serves P2M only): the guard moves each item itself. Built: DMA guard +190/−10, timer guard +105/−8 | ✘ path / ✔ price (295 net, at its top) |
| P4 | Memory-to-memory finishes at EN, EN stays 1; MINC = 0 gives each destination the same item | EN stays 1 (D2). With a fixed destination only one address is written, holding the last item; F10's wrong path is PINC = MINC = 0, NDT > 1 | ✔ EN / ✘ wording |
| P5 | USART1 receive: the request is raised and moved; only the MANIFEST row and a firmware case are open | As predicted; the replay moves 8,320 bytes' reads by DMA, main and branch alike (F13) | ✔ |
| P6 | CHxN drives NOT CHx whatever CCxNE; a fix needs the timer to publish CCxNE, 40-80 lines | The XOR is unconditional (✔). CCxNE = 1 refuses, so the fix is port-only: +33 lines | ✔ fault / ✘ shape and price |
| P7 | The time base ignores TIMPRE and the APB prescaler | The stock RCC rewrites `Frequency` at every propagation; only the window before the first one is wrong (250 MHz against 64 MHz) | ✘ |
| P8 | F27: ARR ticks against ARR + 1; the motor witness encodes the twin's convention | As predicted (F8) | ✔ |
| P9 | Armed run on main 65-80 s, within 10% | 89.6 s and 92.3 s at load ~19, within 3% | ✘ range / ✔ spread |
| P10 | 1,200-2,000 changed lines with USART receive in | 755 in code and tests against main b3b452e (+710 −45): the guards and firmware +428 −19 (`dshot.rs` 95), the tests +282 −26 (`dshot.sh` 211, 37 mutant rows). USART receive needed none. After the #124 review, 972 against main 46c03dd (+900 −72); the review round itself was +228 −65, with 43 mutant rows. R3's ceiling is 2,500 | ✘ (under) |

## Findings

- **F1. The refusing run's wall time (ruled 13:55Z: its own finding; 14:30Z: bisect, don't fix).**
  - On main be7fecf, Sentinel-03's HSE replay took 16,638 s at load 12.6-13.9, against r5's 416 s at load 2.7 (1300d) and 615 s on 44afe7d at load 26.9. Virtual 0-5.95 s took about 3 minutes; the 6.1 s of refusing DShot took the rest, about 0.9 s per refusal.
  - On this branch the same replay takes 552 s at load 9.1-11.6, because the stretch no longer refuses (F2). The cause on main is not fixed here.
  - **The bisect: first bad 570e848** (TVI-WO-1309 S6a, "the ledger's moving rows: A computed, B judged on change, C, D and E narrowed, a release read-set check", #95). The last good commit is 7c3399c. It was first-parent over the 41 commits 44afe7d..be7fecf, 15:20-15:46Z.
    - **The method:** a minimal repro does not reproduce it. 200 monitor DMAR refusals, each followed by a 100 µs `RunFor` as the kit resumes, take 6 s of container wall on be7fecf. So each step ran the replay itself (`UDR=0`, the step-0 kit), with Renode stopped after 300 wall seconds, and was judged by the refusals reached: good above 2,000.

| commit | refusals by 300 s | last refusal (virtual) | load (1 min) | verdict |
|---|---|---|---|---|
| be7fecf (main) | 299 | 5.999 s | 14.95 → 17.24 | bad |
| 44afe7d (r5) | 50,052 (finished) | 11.999 s | 17.24 → 14.70 | good |
| 6611420 | 332 | 6.010 s | 14.43 → 23.44 | bad |
| 1758a25 | 10,681 | 9.505 s | 23.44 → 18.85 | good |
| 036dd15 | 9,040 | 8.951 s | 18.85 → 29.17 | good |
| 7c3399c | 9,505 | 9.108 s | 28.27 → 11.78 | good |
| 570e848 | 317 | 6.005 s | 11.78 → 15.23 | bad |

    - **The mechanism is open (not fixed here, as ruled).** S6a narrowed `TIMx_PSC` to the probed values, and on main the stretch's first refusal is PSC = 0x29 at 5.898 s. But the refused write leaves PSC at 0xC7, written just before (TIM1's log: PSC 0xC7, ARR 0x9C3, then PSC 0x29 refused, ARR 7), so TIM1 runs slower, not faster. A faster time base is therefore not the cause. On this branch PSC 0x29 passes and nothing refuses, so the stretch no longer runs.
- **F2. Sentinel-03's DShot refusals are gone.** The replay on 88c45f8 (1300d r5's command, the corrected kit; the guards as at the PR's head but for the adversarial fixes, which touch no path this ELF takes):
  - rc 0, `CHECK PASS`, 34 witnesses, 506 acknowledged records, 34 ends, no refusal and no would-refuse.
  - The three new acknowledged records are DMA2 stream 3's, each once: `DMA_S3FCR.FTH[1:0]`, `DMA_S3FCR.DMDIS` and `DMA_S3CR.EN`. On main the stream refused at EN before they were reached.
  - **The bursts moved** (the same replay on 3003b55 with TIM1's accesses logged, 476 s at load 12.4; the same records): 556,548 DMAR writes and 7,323 DCR writes. 556,548 = 76 × 7,323 exactly: each DShot frame's 19 bursts of DBL + 1 = 4, every frame moved whole. The planted ELF counts one burst per TIM1_UP (`dshot-elf`: three frames, NDT steps of 4, the first at EN on the held request).
- **F3. The stock DMAMUX forwards edges only** (STM32_DMAMUX.cs L44-52). A request raised before its channel selects it never reaches the stream, where silicon's channel selects the line itself (§17.4.4 p703). The timer raises TIM1_UP at the first update event, before ArduPilot writes C11CR, so a paced stream would never see it. The DMA guard therefore reads the request's level at the timer guard its PAR names, held from EN (`source[]`).
- **F4. The stock DMA's `HandleEnable` runs on every EN = 1 write** (STM32DMA.cs L194, L237-244), not only the rising one. A running paced stream's CR rewrite with EN still set would move it whole. The guard holds EN back from the stock model on a paced stream, at EN and while it runs, and sets the stream's private `isEnabled` itself (checked at load).
- **F5. A paced stream with nothing to pace it refuses `TVI-DMA-REQUEST`, unmodeled, at EN:**
  - PAR at no guarded timer;
  - a timer whose `UpdateDmaRequest` is not wired to that DMAMUX1 input;
  - NDT not a whole number of the timer's bursts (DBL + 1).
  - Without the first two the stream would stall silently after one burst (found by the advisor pass); without the third the last burst is part-served.
  - **The wiring is the consumer's:** Sentinel-03's platform wires `UpdateDmaRequest -> dmamux1@15` in its own timer block, and the kit carries that line onto the guard. A MANIFEST row for the connection is a follow-up for `tools/` (F13).
- **F6. FIFO mode (DMDIS = 1)** passes on memory-to-memory streams (silicon sets it there itself, p667) and on paced streams; on any other it refuses `TVI-DMA-FIELD`, unmodeled. FIFO prefetch is not modeled: the twin moves each item at its request, so the two differ only if memory under the transfer changes while it runs. FTH is acknowledged by name; it governs memory bursts only (Table 114 p652), so the "FTH = DBL + 1" condition I first wrote has no page and was dropped.
- **F7. F31 stays open (ruled 14:30Z Q1 (a)):** "REP stays 0-only. The request is raised at each update event (overflow, or UG with URS = 0, never with UDIS = 1). F31 stays open in FEEDBACK with its reason: no firmware writes REP ≠ 0, so the counting code can't be killed."
- **F8. F27, measured only (R2; RESULTS P8):**
  - The twin's period is ARR ticks (`Limit = autoReloadValue`, STM32_Timer.cs:62) and its first rise one period after CEN; silicon's is ARR + 1 (Figure 379 p1558). The guard keeps both `stock-wrong`.
  - Aethelgard's motor witness encodes the twin's convention (aethelgard-twin/src/timer.rs:14-24 at a40b9041), anchored at the first rise (chaos/tests/motor.rs:77-87). Its DShot decode already uses ARR + 1 (twin/src/dshot.rs:10, :83; cli/src/renode/foreign.rs:649).
  - The paired Aethelgard work order would change timer.rs and motor.rs together with the guard's two rows (under 20 lines here).
- **F9. OCxPE becomes observable under DMAR bursts.** The OCxPE rows are `stock, wrong`, acknowledged by name (ruled 2026-11-24T06:10Z Q7), with "Aethelgard lists it unobservable". DShot writes CCR1-CCR4 by DMAR at each update with OC1PE-OC4PE = 1 (CCMR1/2 = 0x6868). Silicon loads them at the next update event (p1603); the twin applies them at once, one period early. Sentinel-03's decode tolerates it; a consumer that times each DShot bit would see the shift. Not built here.
- **F10. `dma-recordedsame` moved from DMDIS to MSIZE = 11.** It needed a one-bit field whose disallowed value is a would-refuse; DMDIS's row is now `Any`. The case still writes 0x6000 twice, 0, 0x6000 and expects two would-refuses.
- **F11. The stock timer still warns once at UDE** ("Unhandled write to offset 0xC ... (UDE)"), since UDE is a stock tag. The guard keeps the bit and serves it; the warning is the stock model's only.
- **F12. `tests/1308/dmamux.sh` `pairs` (ruled 14:30Z Q2 (a)):** "The fence widens to `tests/1308/dmamux.sh`'s `pairs` check only: a separate `PacedFromMemory = { 15, 51 }`, with the check reading both lists and counting 17. DM25's anchor stays untouched."
- **F13. CHxN (ruled 14:30Z Q3 (a)):** "The point of 1315 is the twin matching silicon, and Table 337 p1608 says OCxN isn't driven with CCxNE = 0. The fence widens to `tests/1301/gpio.sh:309-310` only: PA7 reads the not-driven level, citing the RM page. H04 gets a new 1315 row appended, and its old row stays. `firmware/gpio.rs:41-42`'s comment stays as it is (the firmware fence holds), and FEEDBACK names it stale with the line, for the firmware's next WO."
  - **Stale, for the firmware's next WO:** `firmware/gpio.rs:41-42`, "the pin takes the level Renode's routing gives CH1N, CH1 inverted (stm32h7.repl invertedAFPins [7, 1, 3]; CCxNE is not gated there)". PA7 on AF1 now reads the not-driven level, low.
  - **H04 (ruled 15:05Z Q4 (a)):** "Edit H04's `tests` and `expect` columns in place, to `dshot-chxn` and `dshot-chxn:chxn-stock`. The append-only rule exists so a mutant can't be quietly weakened. This edit points it at the check that can still kill it, because Q3's ruling moved the behaviour. Leaving it WRONG would just be a red CI." The anchor is unchanged byte for byte. The early return for a guarded timer's CHxN comes before H04's XOR, so `gpio-afentern` (PA7 on TIM1_CH1N) no longer reaches it; `chxn-stock` (PB6 on the stock TIM16_CH1N) does.
  - **The new path's own row** is 1315-33 (expect `dshot-chxn:chxn-n`).
  - The inverted entries of unguarded stock timers keep the platform's XOR (`chxn-stock`, PB6 on TIM16_CH1N).
- **F14. The motor-witness check (14:30Z):** "The motor-witness check came back clear (PA8, PE11, PE13 and PE14 are all CHx)." aethelgard-twin/src/platform.rs:1139 at origin/main 6d32730b emits only `{timer}_CH{ch}`, so no CHxN pin feeds it.
- **F15. USART1 receive over DMA needed no cut.** Built by 1311 (`usart-dmarx`); in the branch's replay DMA1 stream 0 reads USART1's RDR 8,320 times and the CPU never does, as on main.
- **F16. Only TIM1, TIM8, TIM2 and TIM5 may be clocked** (the RCC guard's TIMxEN rows). A test that wants a stock timer's edge must use TIM2 or TIM5: `chxn-afsw` uses TIM2, after TIM3EN refused TVI-RCC-FIELD.

- **F17. Enforcing's plant used DMDIS = 1** (`tests/1301/ci-enforcing.sh:121`, FCR = 0x25, expecting TVI-DMA-FIELD). As F6 rules, DMDIS is judged at EN, so the plant's write no longer refuses. **Ruled 16:50Z Q5 (a):** "The fence widens to `tests/1301/ci-enforcing.sh`'s plant only: the value at :121 becomes `0x40020024 0xA1`: FEIE = 1, the rest at silicon's FCR reset 0x21, citing p667; the DMDIS wording at :13, :120 and :123 is corrected. FEIE's row allows 0 only, so the plant still refuses `TVI-DMA-FIELD`, unmodeled, at the write, and the grep stays the same." Done (d15b502), and `plant` passes.
- **F18. Bench row D2's twin column recorded the old defect** (`bench/rows.tsv`, `refuses:TVI-DMA-DONE,unfinished`). D2's ELF writes S0PAR "while EN reads 1" after a memory-to-memory copy. The twin now clears EN, as silicon did on D2's bench run. It reaches the marker with no would-refuse: CR 0x680, LISR 0x20, NDTR 0, C equal to A. **Ruled 16:50Z Q6 (a):** "The fence widens to `bench/rows.tsv` D2's twin column only: `refuses:TVI-DMA-DONE,unfinished` → `passes` ... The ELF and its sha256 stay. Also fix selftest's `:134` wording ("unfinished"), one line, since the stale word would mislead the next sitting."
  - **For the kit's owner (TVI-WO-1313), both edits:** `bench/rows.tsv` D2's twin column is now `passes`, and `bench/selftest.sh:134`'s check now reads "D2's twin run, EN cleared before its PAR write, read as unclear (its own line: requirement not met)". D2's ELF and its sha256 are unchanged.

## The #124 review (17:35Z) and the shard reds (17:55Z), scored

The architect's independent review gave five fixes, built on 106621d and the commits after it. CI on f612e7c then gave four reds, all mine.

- **R1. The CHxN rule ignored the off-state rows: HOLDS.** I checked it against RM0433 Rev 9.
  - Table 337 p1608, the row MOE = 1, OSSR = 1, CCxE = 1, CCxNE = 0, reads: "Off-State (output enabled with inactive state) OCxN=CCxNP".
  - OSSR on p1614: "1: When inactive, OC/OCN outputs are enabled with their inactive level as soon as CCxE=1 or CCxNE=1 (the output is still controlled by the timer)".
  - OSSI on p1615: "1: When inactive, OC/OCN outputs are first forced with their inactive level then forced to their idle level after the deadtime. The timer maintains its control over the output."
  - On Furnace the table's MOE = 0 rows can be aligned only from the PDF's text layer, since there is no page renderer (no `pdftoppm`). The OSSI text above says the same thing independently.
  - **Built:** one predicate, `GuardedSTM32_Timer.OffStateDriven(ccer, bdtr, ch)`, is CCxE = 1 and (MOE ? OSSR : OSSI). It is judged from both sides, each refusing at the write that makes the state true:
    - **TVI-TIM-CHXN** at a CCER or BDTR write, while a GPIO port's pin selects that channel's CHxN. The GPIO guard answers through `Complements(timer, ch)`.
    - **TVI-GPIO-CHXN** at a MODER, AFRL or AFRH write that puts a pin on a CHxN whose channel is in that state.

    The GPIO guard's `undriven` now holds each entry's timer and channel. The off-state levels are not modeled, only refused, as ruled.
  - **Case `offstate`:** four plants, one for each state in each write order. The passing writes between them are its controls.
  - **Mutants:** 1315-38 (the timer's rule), 1315-39 (the port's rule) and 1315-40 (OSSR read as OSSI).
- **R2. A CPU write to DMAR was served as a burst transfer: CONFIRMED.**
  - The DMA guard now sets `DmaAccess` on the timer around its own `Move`, in try/finally. Only that access is served as a burst transfer.
  - A CPU write to DMAR with UDE = 1 refuses TVI-TIM-DMAR, unmodeled: "whether a non-burst access moves the DMA index, RM0433 does not say".
  - At EN, a paced stream whose timer's burst is part-served (`BurstIndex` not 0) refuses TVI-DMA-REQUEST, unmodeled.
  - **Tests:**
    - `inflight-ccr1` now expects the CPU write's refusal, with CCR1 kept at 0.
    - The checks that stepped DMAR by hand now run on the DMA's own accesses. `hole` uses a one-item stream on DBA = 18, and the new `hole-width` uses a half-word stream (PSIZE = MSIZE = 01).
    - A new case, `partial`: a DBL change between bursts ends a transfer at transfer 1 of 4. DCR changed then refuses (`partial-dcr`), and so does EN with NDT 4 (`partial-en`).
  - **Mutants:** 1315-41 (`DmaAccess` dropped) and 1315-42 (the EN check). 1315-08 and 1315-10 now expect `hole-width` and `partial-dcr`, their checks' new homes.
- **R3. Stale ledger text: CONFIRMED.** The seven CCxNE and CCxNP rows stay `stock, wrong`, as the FTH row does. Each now states:
  - the stock port's inversion;
  - that the GPIO guard keeps the pin not driven;
  - that the off state is refused.

  Corrected in the same pass: the OSSR row (it said "acts only with CCxNE = 1"), the OSSI row, the timer's header (lines 27-28 still said the stock platform drives CHxN as NOT CHx) and the `Undriven` comment.
- **R4. DMDIS's class: built.** It is now `stock, wrong`. The class gives two differences and one `unaffected:` clause:
  - On a memory-to-peripheral stream silicon fills the FIFO from memory at EN and refills it at the threshold, ahead of the requests (§15.3.8 p644). The twin reads each item at its request.
  - At EN on a memory-to-memory stream silicon sets DMDIS (p667). The twin reads back the value written: the guard serves FCR from its copy.
  - `unaffected:` FIFO mode passes only there, and on the paced single-beat streams with PSIZE = MSIZE.

  The read set is unchanged, 0x0 and 0x1.
- **R5. A test gap: CONFIRMED by reasoning, not run.** The old `fifo` case's only refused stream was peripheral to memory, so `dir == PeripheralToMemory` gave the same records.
  - **Built:** `fifo-m2p` on request 42 (memory to peripheral). DMDIS = 0 passes on the stream, then DMDIS = 1 refuses TVI-DMA-FIELD, naming request 42, as the run's only other record.
  - **Mutant:** 1315-43.
- **F19. Three of main's mutant rows went STALE on f612e7c: my error.** The rows were DM43-suspendTcif, S7-13-pscOverflowUdis and S7-21-pscOverflowUdisLeg.
  - **Cause:** 1315's TCIF line in `Serve`, and its second `LimitReached` handler, contained those rows' anchors, so each anchor occurred twice.
  - **Why it got through:** my gate ran only the 1315 rows and checked only their anchors.
  - **Fixed in my own lines, main's rows untouched:**
    - the handler's operands are reversed (`UdisBit & base.ReadDoubleWord(Cr1Offset)`);
    - the TCIF line carries a comment;
    - 1315-01, 19 and 20 are re-pointed.
  - **The rule for next time (ruled 17:55Z):** "run your touched files' mutant rows' STALE check (`mutstale`) before pushing". The router's `stale` scan over the whole table now runs before each push.
- **F20. `ackgate` failed** (`tests/1300/rcc.sh`). Its DMA leg wrote FCR = 0x26 (DMDIS = 1), which DMDIS's ruled row (F6) now passes at the write.
  - **Ruled 17:55Z:** "replace the plant's DMDIS write with one that still refuses, FEIE = 1 being the obvious choice, citing p667. The fence widens to that plant line only (the same reasoning as Q5)."
  - **Built:** FCR = 0xA2. FEIE = 1 is a tag row, 0 only (p667), so the write refuses TVI-DMA-FIELD. FTH = 10 is still the acknowledged field the refused write sets, and bit 5 (FS, read-only) is written as before. The check's "DMA DMDIS" now reads "DMA FEIE".
  - **For the file's owner:** that line, and the check text.
- **F21. Not built: a transfer can still end mid-burst.** If DBL changes between bursts while a stream runs, its NDT, a whole number of the old bursts, may not be one of the new. The transfer then ends part-served with no refusal; `partial` takes this route.
  - The EN check (R2) refuses the next stream's start. Nothing refuses the end itself.
  - A DCR write with a paced stream running is the place to refuse it. That is for a later work order.

## Adversarial pass

A fresh subagent read the diff against RM0433 and the stock sources, read only. Six findings:
1. **CONFIRMED, fixed:** the GPIO guard only ever disconnected the stock AF receiver. The stock port connects it only at a MODER change (L141-144, L164), so a pin moved by AFR alone from an undriven CHxN AF to a driven one stayed deaf to its source's edges. The guard now sets `IsConnected` = AF mode and not undriven, for each pin whose selection changed. Case `chxn-afsw` (PA5, AF3 TIM8_CH1N → AF1 TIM2_CH1); mutant 1315-37.
2. **CONFIRMED, fixed:** F10's record was suppressed on any stream whose channel held 15 or 51, memory-to-memory included (which takes no request). The suppression is now the paced predicate, memory-to-peripheral only. `m2m-f10` now runs with request 15 left on its channel; mutant 1315-36.
3. **Kept, as silicon:** in recorded mode a refused paced stream with no timer stays enabled with nothing to drive it. Silicon's stream also waits for requests that never come.
4. **Kept, as silicon:** NDT's whole-bursts rule is judged at EN only. A DCR change between bursts, or EN with a burst part-served by the CPU, continues mid-burst in the twin as the timer's DMA index does on silicon (p1585-1586).
5. **Test text:** `chxn-n`'s HIGH half cannot fail on the old XOR; its LOW half can. `chxn-afsw` now covers the receiver's edges.
6. **Fixed:** the TVI-DMA-REQUEST header named only the two raised lists; it now names PacedFromMemory and the three paced causes. The NDTR and completed-state texts stay true for memory-to-peripheral streams, the only ones the twin still completes with EN set.

## Reduction pass

A fresh subagent ran the diff-sized pass. Taken:
- The 1315 text and value patches in `tests/1302/fields.py` and `tests/1303/fields.py` (two dicts and two loops) folded into the rows they patched. Both generators' output is byte-identical (`timer-regen`, `dma-regen`).
- `PacedRoute` and `PacedId` merged into one `Paced(s, crWord)`, used at the request edge, at EN and by MINC's path.
- DBL + 1 computed once (`BurstTransfers`), in place of four copies.
- `elf`'s hand-written marker read replaced by the suite's `r` helper.

Kept: `source[]` (the timer at PAR, held from EN): in recorded mode a PAR write on a running stream passes, and the stream stays on the timer it was enabled on. Out of the fence, reported: the suites' shared helpers (`check`, `run_case`, `readout`, `records`) are copied in each tests/13NN suite, `dshot.sh` included; a shared library is a new mechanism.

## Gates

- **R4, the armed run** (step 0's command; main be7fecf's tree against 3003b55's, interleaved, 14:58-15:04Z):

| run | wall | VmHWM | load (1 min, before → after) | records |
|---|---|---|---|---|
| main-3 | 77.34 s | 667,808 KiB | 10.82 → 9.63 | no refusal or would-refuse; 34 witnesses and ends |
| br-1 | 77.33 s | 671,812 KiB | 9.63 → 10.62 | the same |
| main-4 | 78.10 s | 665,396 KiB | 10.62 → 11.42 | the same |
| br-2 | 79.47 s | 667,104 KiB | 11.42 → 10.87 | the same |

  - Means 77.72 s (main) and 78.40 s (branch): +0.9%, under R4's 25%. Step 0's baseline (89.6 s and 92.3 s on 9f18fee) was at load ~19.

- **The gate on 7efcb5a** (main b3b452e merged in), on Furnace outside the lock, 15:46-16:07Z, load 12-22, 42 GiB available:
  - route: 0 (inventory 709 files, 0 failures; class=code, budget=yes).
  - **mutants:** the 37 1315 rows and H04, ALL MUTANTS KILLED, each by the check its row names (4.8 min).
  - **enforcing:** hsi and hse CHECK PASS, nothing gained. `plant` FAIL: see F17 (Q5).
  - **bench selftest:** every ELF's sha256 as rows.tsv; one failure, D2's twin column: see F18 (Q6).
- **After Q5 and Q6, on d15b502** (16:44-16:53Z, load 7.8-16.2): route 0; **enforcing: ENFORCING PASS**, hsi, hse and `plant`; **bench selftest: 0 failures**, D2 passes on the twin.
  - budget-tests: ALL PASS.
  - budget: PASS (every boot counts; the window median within 32 MiB of main's).
  - The shard sweep runs in CI only.
- **The #124 review round, on 1063721** (main 46c03dd merged in, the new pin; Furnace outside the lock, 18:23-19:02Z, load 9.8-17.9, 41-44 GiB available):
  - route: 0. **The stale scan** (`tviburi-route stale tests/mutants.tsv`, F19's rule): no row, rc 0.
  - **mutants:** 51 rows, ALL MUTANTS KILLED, each by the check its row names (6.1 min). The rows were the 43 1315 rows, H04, DM43, S7-12, S7-13, S7-21, G21, S6b-47 and S6b-51.
  - **suites, 0 FAIL in each:** `dshot` (12 cases, 29 checks), `timer`, `dma`, `gpio`, and `rcc` `ackgate`.
  - **enforcing:** ENFORCING PASS, with hsi, hse and `plant`. **bench selftest:** 0 failures.
  - **budget-tests:** ALL PASS. **budget:** PASS.
  - **The Sentinel-03 HSE replay on 6bea312** (the kit's verifier now `tviburi-release verify`, since 6fa502a removed `consumer-verify.sh`): rc 0 and CHECK PASS. No refusal: 34 witnesses, 506 acknowledged, 34 ends. 557.7 s at load 13.9 → 13.2, against 552 s before the review.
- **`tests/ci/times.tsv`:** the twelve `dshot-*` cases and the 43 rows have no weight yet, so each weighs its kind's median (the file's own rule). On Furnace each `dshot` case takes 5-10 s, and the 38 rows took 4.8 min together.

- **Reduction pass (diff, the review round),** over 106621d and 661dac5: nothing to remove. One predicate serves both CHxN rules, and one port helper (`OffState`) serves both sides.
- **Reduction pass (diff):** −35 net · 3 duplicates removed · 0 dead paths removed · 1 kept (`source[]`) · 1 finding above.

## For the next release's notes

- **TIM1 and TIM8 raise their update DMA request** (TIM1_UP, TIM8_UP) with `TIMx_DIER.UDE` = 1, at each update event: an overflow with UDIS = 0, or UG with URS = 0. The request is held until served.
  - `TIMx_DCR` and `TIMx_DMAR` are modeled. Each DMAR access while the request is held reaches the register at (DBA + index) × 4, and the request drops after DBL + 1 accesses (p1585-1586, p1615-1616).
  - Only the DMA's own access is a burst transfer. `TVI-TIM-DMAR`, unmodeled, refuses: a CPU write to DMAR with UDE = 1; a DMA access that is not 32 bits; a burst reaching DCR, DMAR or an offset with no register; DCR changed mid-burst; UDE cleared with the request held.
  - `TIMx_RCR.REP` stays 0 only (F31 open).
  - `TIMx_PSC` allows 0x29 (the RM formula, not probed, p1609; bench row 1315-1).
- **A DMA stream on request 15 or 51 (memory to peripheral) moves one item per DMAR access while its timer holds the request,** clears EN and sets TCIF at its end. It refuses `TVI-DMA-REQUEST`, unmodeled, at EN when PAR is at no guarded timer, when the timer's `UpdateDmaRequest` is not wired to that DMAMUX1 input, when the timer's burst is part-served, or when NDT is not a whole number of bursts.
  - **Consumers must wire it:** `tviburiTimer1: UpdateDmaRequest -> tviburiDmamux1@15` (TIM8: `@51`).
- **DMAMUX1 pairs 15 (TIM1_UP) and 51 (TIM8_UP)** with TIM1_DMAR and TIM8_DMAR.
- **Memory-to-memory now clears EN at its end** (D2), and PINC = MINC = 0 with NDT > 1 records `acknowledged` DMA_SxCR.MINC naming TVI-DMA-MINC (1309-F10).
- **`DMA_SxFCR.DMDIS` = 1** passes on memory-to-memory and paced streams, and refuses `TVI-DMA-FIELD`, unmodeled, on any other at EN. Its ledger row is `stock-wrong` (was `acknowledged`): silicon's FIFO fills from memory at EN (p644), and silicon sets DMDIS on memory to memory (p667), where the twin reads back the value written.
- **Behaviour change (GPIO):** an inverted AF entry a guarded timer drives (TIM1/TIM8 CHxN) reads the not-driven level (the outside level, else low), since CCxNE = 0 is the only value the timer guard allows (Table 337 p1608). An unguarded timer's CHxN keeps the platform's inversion.
  - **New refusals:** the channel's off state (CCxE = 1 with MOE = 1 and OSSR = 1, or MOE = 0 and OSSI = 1), where silicon drives OCxN, refuses unmodeled while a pin selects that CHxN: `TVI-TIM-CHXN` at the CCER or BDTR write, `TVI-GPIO-CHXN` at the MODER or AFR write.
- **Sentinel-03's HSE ELF now runs its DShot with no refusal.**
