# TVI-WO-1300d part (1): predictions

Written 2026-12-01, before any Renode run of this work order. Base `main` `89dc35e`.

**What I had read when I wrote these:**
- the work order, the 2026-11-30 audit and its response;
- Aethelgard `origin/main` `14357f4a`: `spike/4417/RESULTS.md` (whole), `AET-WO-4417.FEEDBACK.md`, `models/renode/AethelgardSTM32DMA.cs`, `spike/4417/sh/replay.sh`;
- ArduPilot's `UARTDriver.cpp` and `stm32h7_mcuconf.h`, copied from Aethelgard's pinned `aethelgard-ardupilot@sha256:e1809b90…c2b6`;
- RM0433 Rev 9 pp. 345, 391–392, 417, 469, 604–605 and 654.

So the MAVLink prediction (M1–M4) is formed from source, not blind.

**The inputs:**
- Option (a)'s capture is 4417's R5. It is copied from the parked 4417 builder's kit (`~/.cache/aet-4417/cap/r5`), not from Aethelgard `main`, which commits only its outputs.
- Its ELF is `ffec68c5fda78455…`.
- The release is v0.1.0 (tarball `f364ecc7…76c1`).
- The image is Aethelgard `main`'s `aethelgard-tools@sha256:5072d92f…`. 4417 measured in `1e0ab105…`.

## MCO1 and MCO2

- **C1. ChibiOS selects `MCO1` = HSE before it starts the HSE.** In the access log, the `RCC_CFGR` write carrying `MCO1` = 010 comes before the `RCC_CR` write that sets `HSEON` (4417's PCs `0x081088B8` and `0x081088C0`).
  - RM0433 p391 recommends this order: "configure these bits only after reset, before enabling the external oscillators and the PLLs".
  - So a rule "refused when `MCOx` selects a source that is not running" would refuse ArduPilot at that write. 90 %.
- **C2. Every ArduPilot H7 build writes `MCO1PRE` = 4, `MCO2` = 000 and `MCO2PRE` = 4** (`stm32h7_mcuconf.h` 300–310). It writes `MCO1` = 010 on HSE builds and 000 on HSI builds. 95 %.
- **C3. On Sentinel-03, neither PA8 (`MCO1`, AF0, DS12117 p89) nor PC9 (`MCO2`, AF0, p92) is ever in AF0.** So no MCO reaches a pin there, and silicon drives none either. 90 %.

## USART6

- **U1. With USART6 under the RCC guard's kernel-clock query, R5 raises no `TVI-RCC-FIELD` on `USART6EN`.**
  - The query takes `usart6` on `USART16SEL` (p417), with enable `RCC_APB2ENR` bit 5 (p469).
  - USART6 then receives and transmits.
  - Requests 71 and 72 (p605) still refuse `TVI-DMA-REQUEST` until the DMA guard's raised sets name them. 90 %.
- **U2. The USART restatement wires no `ReceiveDmaRequest`.** So request 71 moves bytes only where the consumer's platform wires `usart6 ReceiveDmaRequest -> dmamux1@71`. 85 % that R5's platform wires it (Aethelgard `4400i`).

## The MAVLink loss (option (a): Tviburi's USART guard with `AethelgardSTM32DMA`)

- **M1. Option (a) reproduces in this image:** usart1 output 523 B ± 5 %, and no DShot transfer. 85 %. If it doesn't reproduce, I suspect the image first.
- **M2. The cause is the consumer's DMA model, not the USART guard.**
  - ArduPilot ends a receive frame at the USART's IDLE by clearing the RX stream's `EN` with NDT > 0 (`UARTDriver.cpp` `rx_irq_cb`, H7 branch, "triggering DMA transfer complete interrupt").
  - It restarts the stream on the other bounce buffer, from the TC interrupt (`rxbuff_full_irq`) or from the 1 kHz tick (`_rx_timer_tick`).
  - RM0433 §15.3.16 p654: the suspension sets TCIF, and the next transfer starts at the programmed addresses.
  - `AethelgardSTM32DMA` does neither for an unpaced stream. It sets no TCIF, and it keeps `dataOffset`, so the next frame's bytes land at `M0AR` plus the earlier frames' count.
  - Stock USART never raises IDLE, which is why (a′) works. Tviburi's DMA guard models the suspension (TVI-WO-1305 Q6), which is why the full map works. 80 %.
- **M3. Patching a scratch-only copy of the consumer's model:**
  - (i) TCIF at the suspension only: the link stays lost (usart1 out under 1,000 B). 70 %.
  - (ii) `dataOffset` reset at `EN` only: the link returns (usart1 out above 7,500 B, DShot transfers above 5,000). 75 %.
  - (iii) Both: as (ii). 80 %.
- **M4. A one-frame trace under (a)** shows the `SxCR` write clearing `EN` with NDT > 0, no TCIF read set, a re-enable with a new `M0AR`, and the next received byte written at `M0AR` + k with k > 0. 80 %.
- **M5. The USART guard's own side passes against the manual:** IDLE one frame after the last byte (p2090), and the request as a level (p2048). No change is needed here. 75 %.

## Packaging and the subset contract

- **P1. Shipping the ten restate files as tarball members** bound by `file <sha> <name>` lines needs about 40 lines in `tviburi-release`: three places, plus a format bump to 3. The tarball's hash changes. 85 %.
- **P2. Exactly three of the ten name another file's variables:** gpio names `tviburiTimer1`/`8`; dmamux names `tviburiDma1`/`2` and `tviburiAdc*`; rcc re-registers stock names that other files cancel. So the subset contract is stated per file: which files a consumer may leave out, and what it must repoint when it does. 85 %.

## F8, F11, F14

- **F8.**
  - The HSI fixture (`a799dfb6…`) boots enforcing, from the built tarball, with 0 refusals on v0.1.0's guards. 80 %.
  - The HSE ELF built from Aethelgard's `sentinel-03.hwdef.dat` in the pinned ArduPilot image reproduces `ffec68c5…` byte for byte. 60 %.
  - The HSE ELF on v0.1.0 enforcing refuses `MCO1`, `USART6EN` and, with no declared level, `TVI-ADC-LEVEL`. 90 %.
- **F11.** A live-rule set for each guard fits in one more witness field without moving any refusal. The existing extra witness fields (GPIO `external`/`package`, ADC/PWR `revision`) are its precedent. 85 %.
- **F14.**
  - With stdin on a held pipe carrying `quit\n`, the budget job's ArduPilot boot (5 s foreign, HSI) peaks lower than at `/dev/null`, by 50–300 MiB.
  - The boot-to-boot spread within a side falls below 32 MiB.
  - 65 % for the size of the drop, 55 % for the spread.
  - Aethelgard's 3.8 GB against 778 MB was a 12 s armed run under heavy console load. The budget boot is shorter and quieter.
