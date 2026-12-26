# TVI-WO-1318: predictions (tvi1311, 2026-12-25, before any measurement)

Written from the work order, TVI-WO-1315's FEEDBACK (F6, F19-F21) and the code as #124 merged it (main 8ec04c7). Nothing here has been run for this work order. Each prediction is scored in FEEDBACK.

## P1. Item 1: the rule, and where it lives

- **Where:** in the timer guard's `RefusedBurst`, as a third condition beside "UDE cleared with the request held" and "DCR changed mid-burst".
- **Rule name:** `TVI-TIM-DMAR`, unmodeled, as the burst family's other refusals.
- **What it judges:** a DCR write whose DBL differs from the current DBL. The timer asks each DMA guard for its enabled paced streams sourced on this timer (`source[s]`), and their remaining NDT.
- **When it refuses:** any such NDT that is not a whole number of the new DBL + 1.
- **Its bit text** names the stream, its NDT and the new burst length.
- **The DMA guard's change:** one public query, about 10 lines.

## P2. `partial` under the rule

- `partial`'s DBL change (0 → 3, one item left, NDT 1) now refuses at its DCR write. So the stream ends at a whole burst of 1, `burstIndex` stays 0, and no part-served end follows.
- **`partial-dcr` and `partial-en`** test the states after a part-served end. That end is now unreachable by DBL, the route `partial` took. I'll re-point them, with that as the reason.
  - `partial-dcr`'s "DCR changed mid-burst" stays reachable only through a burst whose access refused in enforcing mode: `Burst` still moves the index after refusing (the width or hole refusals).
  - `partial-en`'s EN check is reachable the same way.
  - I predict both stay reachable through `hole-width`'s route. A half-word access on DBL = 3 refuses at transfer 0, and the index moves to 1.
- **Cost:** `partial` becomes two runs, or one run with the new refusal first. About 30 changed lines in `dshot.sh`.

## P3. Item 1 on the held DShot replay

- **No new refusal.** ArduPilot's `send_pulses_DMAR` writes DCR to the same value (DBA = CCR1, DBL = 3) before each stream's EN, while EN reads 0.
- **The predicate:** an unchanged DBL never refuses.
- **The run:** rc 0 and CHECK PASS: 34 witnesses, 506 acknowledged, 34 ends (#124's run on 6bea312), wall within 10% of 557.7 s at similar load.

## P4. Item 2: DMDIS on memory-to-memory

- **Prediction:** no consumer path reads `DMA_SxFCR` after EN on a memory-to-memory stream. ArduPilot's ChibiOS starts no memory-to-memory stream on Sentinel-03's HSE boot at all.
- **Measured by** the replay's DMA access log (`LogPeripheralAccess` on dma1 and dma2): 0 FCR reads on any stream with DIR = 10 enabled.
- **If that holds,** the clause says so, citing the measurement.
- **If the boot reads FCR on an M2M stream,** the clause is narrowed: the read-back differs, and the clause stops claiming "unaffected" for it.

## P5. Item 3: `RefusedDmar`'s text

- **Three cases, refusal unchanged:**
  - UDE = 1 with the request held;
  - UDE = 1 with no request held;
  - UDE = 0.
- **Each text** names the writer as "not a paced stream's DMA access (the CPU, or a stream no timer paces)". The timer can't tell the CPU from an unpaced stream, since both arrive without `DmaAccess`.
- **`inflight-ccr1`'s expected bit** is re-pointed to the new text.
- **A new check** for the no-request case: a DMAR write with UDE = 1 before any update event.

## P6. Item 4: `fifo-m2p`'s control

- The DMDIS = 0 stream on 42 moves its 4 bytes from 0x24000000 to 0x38001000 (fixed PAR, PINC = 0, byte sizes). The destination reads the last byte, 0x14, as 0x14.
- **The mutant `dir == PeripheralToMemory`** keeps passing the control, as before. So the new assertion's mutant is the control's own: a stream that moves nothing would now fail.
- **Cost:** one read and one check term.

## P7. Item 5: `registrations` diagnostics

- **On failure**, the check prints `console registrations`' lines matching `timer1 (`, `timer8 (` and `^OUT0 `, or "none printed" for each that is missing.
- **The planted failure:** a copy of the suite whose expected `OUT0 7 STOCK0 1` is changed, run on the host. It prints the actual line.
- About 10 lines in `timer.sh`.
- The roadmap row moves to done in FEEDBACK only. The roadmap is a steering doc, outside the fence, so the architect moves it.

## P8. Size and time

- **Size:** 150-300 changed lines of code and tests, against the 2,500 ceiling.
- **Mutants:**
  - 1 new row (item 1);
  - 1 re-pointed if `partial` changes (1315-10 or 1315-42);
  - main's rows byte-identical otherwise.
- **The gate:** route, stale, the touched suites (dshot, timer, dma), enforcing, the bench self-test, the 1315/1318 mutants and the replay. About 75 min under the lock at Furnace's current load.
