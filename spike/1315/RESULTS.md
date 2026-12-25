# TVI-WO-1315 step 0: results (tvi1311, 2026-12-25)

Predictions are in PREDICTIONS.md (7ef70b4), committed before any of this was run. Furnace's load was 12-41 through these runs, from other builders' work. Outputs are under /scratch/forge/tvi-1315 (not committed).

## P1. Sentinel-03's HSE ELF on main be7fecf: r5's four refusals, one more, and a 40x slower refusing stretch

- **The run:** 1300d's r5 command (its caps.log) with main's release (sha256:ecdc9f00…), the same capture and ELF ffec68c5, in aethelgard-tools@5072d92f.
  - **The kit, corrected:** 1300d's replay-br.sh appends the DMAMUX restatement after the timer, DMA and ADC ones. My copy loads it before them, as tests/1301/replay-1301.sh:68-75 does.
- **Result:** rc 0, `CHECK REFUSED`. 34 witnesses, 503 acknowledged records, 34 ends, 18,074 refusals. Error lines 49,567 (r5: 49,564).

| rule | bit | first | count | r5 (44afe7d) |
|---|---|---|---|---|
| TVI-TIM-FIELD | `TIMx_PSC` = 0x29 | 5.898122800 | 1 | (none) |
| TVI-TIM-FIELD | `TIMx_DIER.UDE` = 1 | 5.898123060 | 1 | 1, 5.898123060 |
| TVI-DMA-FIELD | `DMA_SxFCR.DMDIS` = 1 | 5.900179400 | 6,024 | 6,022 |
| TVI-TIM-FIELD | `TIMx_DCR.DBL` = 00011 | 5.900179470 | 6,024 | 6,022, 5.900162380 |
| TVI-DMA-REQUEST | dma2 stream 3, request 15 (TIM1_UP) | 5.900179540 | 6,024 | 6,022, 5.900162380 |

- **P1 holds in part.** r5's four rules refuse. UDE comes at r5's exact time, and the first record is within 1 ms. The counts are within 0.1%.
  - **"Nothing new" is wrong:** PSC = 0x29 refuses once. PSC's allowed values were narrowed to the probed ones (0, 0x3F, 0xC7; the timer guard's PSC row) by TVI-WO-1309 S6a/S6b, after r5's 44afe7d.
  - The repeating three start about 17 µs later than in r5. That is the code since 44afe7d moving ArduPilot's timing, as in an armed run.
  - There is no TVI-TIM-DMAR refusal: the DMA guard refuses the stream's EN first, so nothing reaches DMAR.
- **USART1 receive:** DMA1 stream 0 read the receive register 8,320 times (`usart1: ReadByte from 0x24`) and the CPU never did (r5: 8,319 by DMA).
- **Wall: 16,638 s at load 12.6-13.9, against r5's 416 s at load 2.7 and 615 s at 44afe7d at load 26.9.**
  - Virtual 0-5.95 s took about 3 minutes. The other 4.5 hours were the 6.1 s of refusing DShot, about 0.9 s per refusal.
  - Each enforcing refusal pauses the machine (the records contract's refusal path, unchanged since TVI-WO-0100a), and the kit resumes with its next 100 µs `RunFor`. That was so at 44afe7d too.
  - Every guard's start hook unsubscribes at the first start, so the cause is not among them. **The cause is open:** a bisect would cost hours per step. Once the build removes these refusals, this stretch no longer runs.
- **The kit fault** (the first run, with 1300d's kit unchanged, on 9f18fee): rc 0, no refusal, wall 42.0 s, and DShot never started. USART1 receive fell to the CPU (8,320 reads at PC 0x0810622E), and the stock DMA warned "transfer on disabled DMA stream 0" 16,640 times.
  - **Cause:** request 41 was routed to the cancelled stock dma1.
  - **A first-parent bisect** (44afe7d..9f18fee, good = more than 99 DMA reads of RDR) gives last good 7134351 and first bad 88f9d87, the move of the restatements to MANIFEST format 3. That is where DMAMUX became a core file loaded first.
  - So the fault is in the kit, not the twin.
- **A full /scratch** (08:55Z) aborted the second run at virtual 7.31 s (rc 134). This is the third.

## P2. The stock timer and DMA (read; the stock source at the image's Renode 1.17.0)

- **The stock timer:** `UDE` is a tag (STM32_Timer.cs:224). `DCR` and `DMAR` exist only as enum names (:989-990), with no register behind them. The model has no DMA request output. RCR is counted only with UIE = 1 (:86-97).
- **The stock DMA moves memory-to-peripheral and memory-to-memory whole at the EN write** (`HandleEnable`, STM32DMA.cs:236-245). It ignores a request edge unless DIR = P2M (`OnGPIO`, :164-183). It never clears EN. P2's second branch holds.
- **The guard today:**
  - A `DMAR` write refuses TVI-TIM-DMAR, unmodeled (GuardedSTM32_Timer.cs:496).
  - UDE, DBL, DBA and RCR.REP allow 0 only.
  - Requests 15 (TIM1_UP) and 51 (TIM8_UP) are in neither of the DMA guard's raised lists (GuardedSTM32DMA.cs:1035-1036).
  - DMDIS allows 0 only. The DMAMUX guard has no Pair for 15 or 51.
- **The consumer (Aethelgard 2d9f8337 main; 4417 worktree a40b9041):**
  - Its timer raises `UpdateDmaRequest` at the update event when UDE = 1, and at UG with URS = 0.
  - A `DMAR` access moves to (DBA + index) × 4. After DBL + 1 accesses it drops the request.
  - Its DMA paces a memory-to-peripheral stream on that request's level and clears EN at NDTR = 0.
  - RCR is counted for the interrupt only, not for the request.

## P4. Memory-to-memory (probe.sh m2m, m2mfix)

| case | CR after | NDTR | LISR | destination |
|---|---|---|---|---|
| MINC = 1 (CR 0x5681) | 0x5681 (EN = 1) | 0 | 0x20 (TCIF0) | 0x11111111 0x22222222 0x33333333 0x44444444 |
| MINC = 0 (CR 0x5281) | 0x5281 (EN = 1) | 0 | 0x20 | 0x44444444 0 0 0 |

- **EN stays 1 after the copy,** and no record is made. That is D2's defect (silicon clears EN).
- **MINC = 0:** the last source word lands at the one destination address. That is silicon's end state too, since each write goes to the same address. My P4 ("each destination gets the same item") was wrong in wording: only one address is written, and it holds the last item.

### F10: a fixed source (probe.sh m2mone, m2mfill; 13:51Z, load 10.5)

| case | CR after | NDTR | LISR | destination | silicon |
|---|---|---|---|---|---|
| PINC = 0, MINC = 0 (CR 0x5081) | 0x5081 | 0 | 0x20 | 0 0 0 0 | 0x11111111 at D0 |
| PINC = 0, MINC = 1 (CR 0x5481) | 0x5481 | 0 | 0x20 | 0x11111111 × 4 | the same |

- **The stock engine reads a fixed memory source once,** into a buffer that is otherwise zeros (DmaEngine.cs L58-75).
  - An incrementing destination gets the first unit in every place (L124-140), which is right.
  - A fixed destination gets the buffer's last unit (L141-152), which is 0. That is wrong.
- **So F10's wrong path on DIR = 10** is PINC = 0, MINC = 0 and NDT > 1. The fixed-destination case with PINC = 1 (m2mfix) ends holding the last item, as silicon does.

## P7. TIMPRE: the timer's clock follows the RCC after the first propagation (probe.sh tfreq)

| point | timer1 Frequency | silicon (HSI 64 MHz sys_ck) |
|---|---|---|
| reset, after the supply | 250,000,000 (the platform's `frequency`) | 64,000,000 |
| RCC_D2CFGR.D2PPRE2 = /4 | 32,000,000 | 32,000,000 (APB2 /4, TIMPRE 0: ×2) |
| RCC_CFGR.TIMPRE = 1 | 64,000,000 | 64,000,000 |

- **P7 is wrong.** The time base does move: the stock RCC rewrites a registered timer's `Frequency` on every clock propagation (STM32H7_RCC.cs:1450-1471, Table 57 at :1482-1494).
- **What stays wrong** is the value before the first propagation: the platform's 250 MHz, where silicon runs at 64 MHz until the firmware sets the clock tree. Firmware that never writes the RCC clock registers (none of the flight firmware) would time its PWM at 250 MHz.
- The audit's `:141` holds only for that window.

## P9. The armed run on main 9f18fee (R4's baseline)

| run | wall | VmHWM | load (1 min) | records |
|---|---|---|---|---|
| main-1 | 89.59 s | 668,988 KiB | 19.30 | no refusal or would-refuse; 34 witnesses and ends |
| main-2 | 92.34 s | 668,672 KiB | 18.68 | the same |

- Within 3% of each other.
- 1300d's armed runs were 67-73 s at load 2-5, so this baseline holds only at this load. The after-run has to be taken beside a fresh main run at the same load.

## P5. USART1 receive (the roadmap's request-41 row)

| Part | State | Evidence |
|---|---|---|
| the USART guard raises the request | built | `ReceiveDmaRequest`, GuardedSTM32F7_USART.cs:119; `Request()` :806 |
| the DMA guard acknowledges 41 | built | `RaisedToMemory`, GuardedSTM32DMA.cs:1035 |
| a case moves bytes | built | `usart-dmarx` (tests/1305/usart.sh:224-241), NDTR 8 to 5 |
| the line as a MANIFEST row | open, the consumer's | spike/2100/consumer-platform.py:249 (the MANIFEST lists no connections). A row would be tools/ (1316's fence) |
| a firmware-driven case | open | no firmware/*.rs drives a USART receive over DMA (firmware/dmamux.rs routes 41 only for its routing faults) |

- **P5 holds.** Neither open part needs guard code. R3 can cut the firmware case if the bundle is near its ceiling.
- **The replay also exercises it:** USART1's 8,238 B arrive over DMA1 stream 0 on request 41 (P1, the corrected kit).

## P6. CHxN with CCxNE = 0

- **The port:** `Peripheral()` returns `sources.Any(g => g.IsSet) ^ inverted.Contains(pin * 16 + af)` (GuardedSTM32_GPIOPort.cs:581). It never consults CCxNE, MOE or CCxE.
- **The timer guard:** the CC{1-4}N{E,P} rows allow 0 only (GuardedSTM32_Timer.cs:869-882; ruled 2026-11-24T06:10Z Q5 (a)). So on the twin CCxNE is always 0. Its channel level is low with CCxE = 0 or MOE = 0 (:456-476).
- **The consequence:** an inverted TIM1 or TIM8 CHxN pin reads HIGH whenever the channel is low. Silicon leaves it Hi-Z, since CCxNE = 0 means OCxN is not driven (Table 337 p1608).
- **The fix:** the port gives an inverted AF pin whose source is a guarded timer's channel the not-driven level (low, the twin's convention for Hi-Z, :24-26), since CCxNE cannot be 1 on the twin. That is 20-30 lines in the port's `invertedAFPins` path, plus a tests/1302 case and a mutant.
  - The timer needs to publish nothing while CCxNE stays refused.
  - The inverted list also holds AF entries of unguarded timers (AF 4 at gpio-restate :93 and others), which must keep today's XOR. So the fix is gated on the source being a guard.
- **P6 is partly wrong:** no timer-side CCxNE publication is needed (CCxNE = 1 refuses), so the fix is port-only, and smaller.

## P8. F27 (measured only, R2)

- **The twin's convention:** a period is ARR ticks (`Limit = autoReloadValue`, STM32_Timer.cs:62), and the first rise is one period after CEN. The guard keeps this `stock-wrong` (GuardedSTM32_Timer.cs:756, :891).
- **Silicon:** ARR + 1 ticks (Figure 379 p1558).
- **Aethelgard's motor witness** encodes the twin's convention: "a period is ARR ticks, where silicon counts ARR + 1; the first rise is one period after CEN" (aethelgard-twin/src/timer.rs:14-24 at a40b9041). Its PWM witness is anchored at the first rise (chaos/tests/motor.rs:77-87).
- **Its DShot decode already uses silicon's ARR + 1** (twin/src/dshot.rs:10, :83; cli/src/renode/foreign.rs:649).
- **So P8 holds.** Correcting the twin moves the motor witness by one tick per period and moves its first-edge anchor. The paired Aethelgard work order would change timer.rs and motor.rs together, and the guard's two rows (under 20 lines here).

## P3. Pacing per request edge (read; priced, not built)

- **The stock model's wait-on-request path serves peripheral-to-memory only.** `OnGPIO` moves one transfer on a rising request only when DIR = P2M (STM32DMA.cs:164-183). For memory-to-peripheral, `GetCurrentTransferSize` is the whole NDT (:345-359), and `HandleEnable` moves it at EN (:236-245).
  - So P3's path is wrong: no stock path waits for a memory-to-peripheral request.
- **The guard can still pace it.** For a stream on an acknowledged timer request, the guard keeps the stock stream from moving at EN, and moves one item per request while the line is high. It does this by reaching the stock stream's private fields, as it already does for the suspension (GuardedSTM32DMA.cs:1038-1044). The end of the transfer (NDT 0, TCIF, EN clear) stays the stock model's and the guard's existing code.
- **Price:** 120-180 lines in the DMA guard, plus 60-100 for the timer's DMAR burst. P3's 150-300 holds for the two together.

## P10. Size

Scored at the build's end, in FEEDBACK. The priced items come to about 1,100-1,600 lines with USART receive in.
