# TVI-WO-1315 step 0: predictions (tvi1311, 2026-12-25, before any measurement)

Written from the work order and 1300d's r5 record only. Nothing here has been run, and no stock or consumer model source has been read for it. Each is scored in RESULTS.md.

## P1. Sentinel-03's HSE ELF replayed guarded on current main (1300d r5's form)

- **The refusing rules are r5's four:**
  - TVI-TIM-FIELD on `TIMx_DIER.UDE`, once;
  - TVI-TIM-FIELD on `TIMx_DCR.DBL`;
  - TVI-DMA-REQUEST on dma2 stream 3, memory-to-peripheral on request 15 (TIM1_UP);
  - TVI-DMA-FIELD on `DMA_SxFCR.DMDIS`.
- **First times:** the first record is within 1 ms of r5's 5.898 s, UDE first.
- **Counts:** the three repeating rules within ±10% of r5's 6022 each, since the motor loop rewrites them at the same rate.
- **Nothing new:** no other rule refuses. 1311's clock-off reads add acknowledged records only. The run reaches its end (rc 0 to the kit, `CHECK REFUSED`).

## P2. The stock timer and DMA

- **The stock timer** stores `UDE`, `DCR` and `DMAR` and raises no DMA request at an update event. A `DMAR` access reads or writes a plain register, with no burst to `DBA`.
- **The stock DMA, on a memory-to-peripheral stream at `EN`:**
  - if its request line is never raised, it moves nothing;
  - if the stream is treated as software-triggered, it moves the whole `NDTR` at once.
  - I predict the second, since the work order quotes "completes the transfer at the EN write".
- **The consumer (Aethelgard):** its timer model raises an update-DMA request and moves `DBL` + 1 registers per burst (AET-WO-4417 option (c)). Its DMA model paces on the request.

## P3. Pacing per request edge

The guard can pace a memory-to-peripheral stream one item (or one burst) per request, through the stock model's existing wait-on-request path, without reflection beyond what 1305 already uses. Cost: 150-300 lines in the DMA and timer guards.

## P4. Memory-to-memory

The stock model finishes the copy at `EN` in one step. `NDTR` reads 0, and `EN` reads 1 (it is never cleared). For `DIR` = 10 with `MINC` = 0, the stock model copies one source item `NDTR` times (each destination gets the same item), and the guard does not judge it today (F10).

## P5. USART1 receive (roadmap :89)

The request is raised and moved (as the work order says); what remains open is:
- (a) no MANIFEST row for the consumer's line;
- (b) no firmware-driven case.

Neither needs guard code. (a) is the consumer's; (b) is a test that R3 can cut.

## P6. CHxN with CCxNE = 0

The GPIO guard's `invertedAFPins` path drives the complementary pin as NOT CHx whenever the pin is in AF mode, whatever `CCxNE` holds. A fix needs the timer guard to publish `CCxNE` (and `MOE`) per channel, and the port to read it: 40-80 lines.

## P7. TIMPRE and the timer's clock

The timer's time base does not move when `TIMPRE` or an APB prescaler changes: `frequency` is a platform constant. A check that compares it with the RCC guard's timer clock at `CEN` costs 30-60 lines, as an `unmodeled` refusal on mismatch.

## P8. F27 (measured only, R2)

The twin's period is `ARR` ticks where silicon's is `ARR` + 1 (Figure 379 p1558). The first edge comes one tick early. Aethelgard's motor witness encodes the twin's convention (`ARR` ticks), so a fix would move it.

## P9. The armed run's wall time on main

Two runs back to back, each 65-80 s, within 10% of each other.

## P10. Size

The build (step 1) comes to 1,200-2,000 changed lines with USART receive in, so under R3's ceiling.
