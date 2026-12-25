# TVI-WO-1318 FEEDBACK

**Builder:** tvi1311. **Branch:** `wo/tvi-1318-burst-end`, from main 5e4ae0e, merged with main f6fd92f (TVI-WO-1310d).

One commit per item, after the predictions (e9ecfc3), then fix-ups:
- **Item 1:** 88d6d14.
- **Item 2:** 35e20ad.
- **Item 3:** 2f10acf, then 214f549 (the header and BurstIndex's comment).
- **Item 4:** b3c7fb6, then ce4510c (PAR read before EN).
- **Item 5:** 150237c, then d4d0b13 (the pattern fix).
- **Reduction:** 3c7bcc1.
- **The replay's evidence:** 977c6d8.

## The predictions, scored

| | Predicted | Measured | Score |
|---|---|---|---|
| P1 | The rule in `RefusedBurst`, TVI-TIM-DMAR, unmodeled; the DMA guard answers one query; about 10 lines | As predicted: a third `RefusedBurst` condition, and `PacedLeft(timer, burst)` in the DMA guard (8 lines). The bit names the stream: "TIMx_DCR.DBL = 3 (bursts of 4) with dma2 stream 3 (NDT 1) left" | ✔ |
| P2 | `partial-dcr` and `partial-en` re-pointed; the part-served end stays reachable through a refused burst access (`hole-width`'s route) | Re-pointed, but my route was wrong. A refused access still moves the index, so a stream of whole bursts still ends whole. The only route left to a part-served end is a recorded run, where the new rule records and passes. `partial` became two runs: enforcing (`partial-dbl`), and recorded timer1 and dma2 (`partial-dcr`, `partial-en`) | ✘ (route) |
| P3 | No new refusal on the HSE replay; rc 0, 34/506/34; wall within 10% of 557.7 s | rc 0, check 0, 34/506/34, no refusal. The paced stream (dma2 S3, PAR 0x4001004C) was enabled 7,323 times. Wall 483.4 s, −13.3% (load 10.1-11.1 against 13.9-13.2), with dma1/dma2 access-logged (spike/1318/REPLAY.md, tree 3c7bcc1) | ✔ records; ✘ wall (outside ±10%, faster) |
| P4 | No FCR read after EN on a memory-to-memory stream; no M2M stream on the boot | Neither controller enables a memory-to-memory stream, and there are 0 DMA_SxFCR reads on any stream | ✔ |
| P5 | Three texts; `inflight-ccr1` re-pointed; a new check for the no-request case | As predicted. `inflight` plants all three: UDE = 0, UDE = 1 before any update event, and the request held. `inflight-text` checks the first two | ✔ |
| P6 | The control moves its 4 bytes; the destination reads 0x14 | Wrong in its detail. Measured on a plant (all three CR writes back to bytes): PAR reads 0x00 before EN and 0x00 after, since a byte stream from the buffer's 0x11 ends on a 0 byte, and 0x00 is indistinguishable from untouched memory. The control is now word to word (CR 0x5441/0x5440, as the paced streams). PAR reads 0 before EN and 0x14 after | ✘ (detail) |
| P7 | Diagnostics on failure; a planted failure prints the actual lines; the roadmap row left to the architect | As predicted (item 5 below) | ✔ |
| P8 | 150-300 changed lines; 1 new mutant; 1 row re-pointed (1315-10 or 1315-42); gate about 75 min under the lock | Model and tests +82 −34 (116 changed lines), with spike and FEEDBACK on top. One new mutant (1318-01). No row was re-pointed: the checks moved, but their labels stayed, so 1315-10 and 1315-42 are byte-identical. The gate took 32 min (20:50-21:22Z) | ✘ (smaller, and no row re-pointed) |

## The items

1. **F21, refused by name** (88d6d14).
   - **The rule:** a DCR write that changes DBL while a paced stream on that timer runs, with items left that are not a whole number of the new bursts, refuses TVI-TIM-DMAR, unmodeled. The timer asks each DMA guard (`PacedLeft`) for its running paced streams sourced on this timer.
   - **Reason given:** "the transfer would end with a burst part-served, and RM0433 does not say what the timer's request does then" (p1585-1586, p1615).
   - **`partial`:** in enforcing mode, `partial-dbl`: the DBL write refuses, DCR keeps 0xD, and UG moves the one item as a burst of 1 (NDT 0).
   - **`partial-dcr` and `partial-en` re-pointed, with the reason:** the part-served end they test is now reachable only where the rule records and passes. So they run on a recorded timer1 and dma2 (`partialrec`), whose three records are, in order, the DBL rule, DCR mid-burst ("with 1 of 4 transfers served") and EN ("with transfer 1 of 3 next").

     1315-10 and 1315-42 keep their rows and labels, byte-identical.
   - **Mutant:** 1318-01 (the condition dropped) must die by `partial-dbl`.
2. **DMDIS's `unaffected:` clause.** The clause is narrowed to what was measured, not to "no consumer reads it". It now ends: "and a memory-to-memory stream, where they differ in what FCR reads after EN, is not on the flight path: Sentinel-03's HSE boot enables none, and reads no DMA_SxFCR on either controller (both access-logged, TVI-WO-1318)".
   - **Where it lives:** `tests/1303/fields.py`'s READ_1206 entry, spliced into `GuardedSTM32DMA.cs`'s Fields block. `regen`, `fields` and `ledger` pass.
   - **Which check would fail without it:** none does. `regen` fails if only one copy changes, but no check reads the clause's claim. The claim's evidence is the replay's access log (spike/1318/REPLAY.md), which a suite does not rerun.
3. **`RefusedDmar`'s text** (2f10acf). It now names each case, and the refusal is unchanged:
   - "with the update DMA request held, not a paced stream's access";
   - "with UDE = 1 and no update DMA request held";
   - "with UDE = 0".

   The condition says the writer is "the CPU's, or a stream no timer paces", which the timer can't tell apart. `inflight-ccr1` is re-pointed to the held text. The new `inflight-text` checks the other two, and fails on the old text, which said "by the CPU with UDE = 1" for both of the UDE = 1 cases.
4. **`fifo-m2p`'s control** (b3c7fb6): the DMDIS = 0 stream on 42 must move its words. PAR (0x38001000, fixed) reads the last, 0x14. The check now reads PAR before EN as well (0) and after (0x14), so a stream that moves nothing fails it. The byte plant (P6) is that failure: fifo-m2p FAIL, M2P 0x00. See P6 for why the stream is now word to word.
5. **`registrations`' diagnostics** (150237c).
   - **On failure,** the check prints the console's lines for `timer1 (`, `timer8 (` and `OUT0 `, or says no such line was printed. The condition is unchanged: `… || { regdiag; false; }`.
   - **The planted failure, one expected line removed:** a copy of the tree whose case drops the `python` command, so OUT0 is never printed. Its output:
     ```
       registrations printed:   ├── timer1 (GuardedSTM32_Timer)
       registrations printed:   ├── timer8 (GuardedSTM32_Timer)
       registrations printed no line with 'OUT0 '
     FAIL registrations: …
     ```
     An earlier plant dropped the `peripherals` command instead, which removes two lines. It printed "no line with 'timer1 ('" for both timers, plus the OUT0 line. It also showed `lptimer1 (STM32L0_LpTimer)` matching the timer1 pattern, so the patterns now take a leading space.
   - **The roadmap row** ("`tests/1302/timer.sh`'s `registrations` check") is done by this commit. The roadmap is a steering doc outside the fence, so moving the row is the architect's.

## Findings

- **F1, outside the fence and not edited.** `tests/1302/fields.py:175`, the TIMx_DCR DBL row, says "changed with part of a burst served refuses (TVI-TIM-DMAR, unmodeled)". That is still true, but it no longer names item 1's DBL rule. The text is generated into `GuardedSTM32_Timer.cs`'s Fields block, so changing it needs that file in the fence.
- **F2, pre-existing (the adversarial pass, PLAUSIBLE).** A timer reset during a paced transfer (`Reset()`, or RCC's TIMxRST) zeroes the timer's DCR, UDE, burst index and request. The DMA stream keeps `pacedStart` and its source, so the stream stalls instead of ending part-served. No refusal is recorded for the reset. A later DCR write is still judged by item 1's rule. Backlog.
- **F3.** P3's wall-time miss is faster, not slower, so it cannot be the logging's cost. Load was about 3 lower than on 1315's run, which is the likelier cause. The records are identical.

## Adversarial pass

A fresh subagent read the diff with RM0433 open, and none of its findings was CONFIRMED.
- **REFUTED:**
  - DBA changed with DBL;
  - two streams on one timer;
  - a DCR write with the request held at index 0 (Serve drains synchronously);
  - LOCK;
  - a DMAMUX retarget (TVI-DMAMUX-LIVE);
  - a DMA reset (`ResetCopies` clears `pacedStart`);
  - a stream ended by NDT 0 or by EN = 0;
  - the same DBL written again;
  - DCR written before EN;
  - a paced stream's own access reaching `RefusedDmar`;
  - item 5's `|| { regdiag; false; }`, which keeps the check's truth value.
- **PLAUSIBLE:** F2 (pre-existing).
- **Nit, fixed:** "no update event since the last burst ended" was wrong before any burst had run. It now says "since UDE was set or the last burst ended".

## Reduction pass

Reduction pass (diff): −1 net · 1 duplicate removed (the DBL a DCR write sets, decoded once in `RefusedBurst` and compared with `BurstTransfers`) · 0 dead paths removed · 0 protected kept · 1 finding below.
- **The finding:** `BurstTransfers` still decodes DBL itself. Mutant 1315-14 anchors on that line, and main's rows stay byte-identical, so the copy stays.

## Gates

**On 977c6d8,** before the main merge (20:50-21:22Z, under the suite lock, nice 10, load 6-20):
- route: `class=code`; inventory 713 files, 0 failures.
- `tviburi-route stale` over the whole table: no row.
- Mutants (the 43 1315 rows and 1318-01): 44 of 44 ALL KILLED. Each was killed by its expected check, including 1318-01 by `dshot-partial:partial-dbl`.
- dshot: 31 ok, 0 FAIL. timer: 0 FAIL. dma: 0 FAIL.
- Enforcing: release sha256:0d53db26…75ee. hsi CHECK PASS, hse CHECK PASS, plant CHECK REFUSED (34 instances each): ENFORCING PASS.
- Bench self-test: 0 failures.
- `test-budget.sh`: ALL PASS. `ci-memory.sh`: PASS.

**The HSE replay on 3c7bcc1** (the corrected kit, DMAMUX first; dma1 and dma2 access-logged): rc 0, check 0, witness 34 / acknowledged 506 / end 34, no refusal (P3, spike/1318/REPLAY.md).

**After the main merge, on 755308a** (21:28-21:47Z): route `class=code` (inventory 724 files, 0 failures); stale scan no row; dshot 31 ok, 0 FAIL; timer 0 FAIL; dma 0 FAIL; `test-budget.sh` ALL PASS; `ci-memory.sh` PASS. The merge changes no model file, so the mutants, enforcing and the bench were not rerun.

## The roadmap

Item 5 closes the roadmap's `registrations` row. The roadmap is a steering doc outside the fence, so moving the row is the architect's.

## A measurement outside the predictions

The first run of mutant 1318-01 came back BROKEN, because the host's OOM-kill counter moved (75 to 76) during the run. The kill was in another builder's scope: tvi-1310d's spike run, 20:05:35Z, `journalctl --user`. The rerun killed the mutant.
