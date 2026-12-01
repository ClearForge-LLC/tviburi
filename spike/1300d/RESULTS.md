# TVI-WO-1300d part (1): results, the table, and leans

Measured on Furnace, 2026-12-01, against `PREDICTIONS.md` (committed `ab8f62f` before any run).
- Every Renode run was in a pinned tools image under `~/bin/capped-run`, `--network none`, one container at a time, `nice -n 10`.
- Host load was 7–14 from other builders.
- **The kit** is `~/.cache/tvi-1300d/kit`: `img.sh` and `replay.sh`, the latter Aethelgard `spike/4417/sh/replay.sh` at `14357f4a`, unchanged.
- **Inputs, each by hash:**
  - **R5 capture:** Aethelgard 4417's R5, copied from the parked 4417 builder's kit (`~/.cache/aet-4417/cap/r5`). Aethelgard `main` commits only its outputs.
  - **ELF:** `ffec68c5fda78455…`.
  - **The consumer's DMA model:** byte-identical to `models/renode/AethelgardSTM32DMA.cs` on Aethelgard `main` `14357f4a`.
  - **Release:** v0.1.0, tarball `f364ecc7…76c1`, MANIFEST `sha256:0b9fff7e…6003`.
- **Images:** R5 ran in Aethelgard `main`'s `aethelgard-tools@sha256:5072d92f…`; F14 ran in CI's `1e0ab105…`. Both carry `Renode.dll` `5734eb0c…` and `Infrastructure.dll` `ddb19d7b…`.

## 1. The MAVLink loss: the consumer's DMA model, measured to its cause

**Reproduced.**
- Option (a) is Tviburi without `timer1 timer8 dma1 dma2`, with `retype.rs` kept and `hseFrequency` 16 MHz: `SKIP="timer dma" HSE=16000000`.
- It gives usart1 output **523 B**, 30/30 witnesses, no DShot, and one refusal: `MCO1` at PC `0x081088B8`.
- That is exactly 4417's `r5-1-a-hse`. **M1 right.**

**The mechanism.**
- **What ArduPilot does.** It ends each receive frame at the USART's IDLE by clearing the RX stream's `EN` with NDT > 0 (`UARTDriver.cpp` `rx_irq_cb`, H7 branch: "disable dma, triggering DMA transfer complete interrupt"). It then restarts the stream on the other 64-byte bounce buffer, from the TC interrupt (`rxbuff_full_irq`) or from its 1 kHz tick (`_rx_timer_tick`).
- **What silicon does (RM0433 Rev 9 §15.3.16 p654).**
  - Suspension: "The transfer complete interrupt flag (TCIF …) is set in order to indicate the end of transfer … The DMA_SxNDTR register contains the number of remaining data items."
  - A restart: "The peripheral and/or memory addresses have to be updated in order to adjust the address pointers." The pointer is the programmed address (`M0AR`, p666), not a hidden one.
- **What `AethelgardSTM32DMA` does on an unpaced stream:**
  - it sets no TCIF at the suspension;
  - it keeps its private `dataOffset` across it, so the next transfer writes at `M0AR + dataOffset`.
  - Its header claims both behaviours for paced streams only. Stock Renode's `STM32DMA` has the same two gaps, which is why Tviburi's DMA guard models the suspension (`TVI-WO-1305` Q6, `GuardedSTM32DMA.cs` L87–L92).
- **Why only this pair fails.** Stock USART never raises IDLE, so (a′) never suspends a stream. Tviburi's DMA guard models p654, so the full map works (4417 R4).

**The trace (M4 right).** This used a logging-only copy of the consumer's model, scratch only; the run still gives 523 B. It covers dma1 stream 0, `usart1_rx`, request 41:

| virtual time | event | silicon (p654, p666) |
|---|---|---|
| 0.500000000 | first byte to `0x380019A0` (`M0AR` `0x380019A0`, offset 0) | same |
| 0.500086810 | software clears `EN`, NDT 63; TCIF stays 0 | TCIF = 1 |
| 0.500106220 | re-armed: `M0AR` `0x38001940`, NDT 64; `dataOffset` still 1 | next item at `M0AR` |
| 0.500186810 | next byte to **`0x38001941`** | `0x38001940` |

- Over the 12 s run there are 934 received bytes. **870 of them land at or past the 64-byte buffer's end**, up to `M0AR` + 933 (`0x38001CE5`), into other data in SRAM4.
- ArduPilot reads `len` bytes from the buffer's start and finds stale data. MAVLink never parses.

**Causality.** Each variant changes a scratch copy of the consumer's model in one way and is run once:

| variant | change | usart1 out | DShot transfers ended |
|---|---|---|---|
| `orig` (M1) | none | 523 B | 0 |
| `base` (control) | the `EN` callback gains its old value, no behaviour change | 523 B | 0 |
| `tcif` | TCIF set when software clears `EN` with NDT > 0 | 347 B | 0 |
| `off` | `dataOffset` = 0 when `EN` rises from 0 | 719 B | 0 |
| **`both`** | **both** | **8,238 B** | **7,360** |

- `both` equals 4417's working (a′): 8,238 B and 7,355 transfers.
- **M3 (ii) was wrong:** the offset alone does not restore the link, and both halves of p654 are needed. Why the offset alone fails (ArduPilot's tick path should recover a frame) was not traced.

**The USART guard's side (M5).** The guard raises IDLE one idle frame after the last byte (p2090, p2034) and drives the receive request as a level (p2048, p2070). Neither is changed by this finding.
- R4 (4417, full map) shows the link working with Tviburi's DMA guard.
- The fix measured here is entirely in the consumer's model.
- **Lean: change nothing in Tviburi's USART or DMA guard.** For Aethelgard's FEEDBACK: `AethelgardSTM32DMA` should model p654's suspension on every stream (TCIF, and the restart at the programmed addresses), not only paced ones.
- **What Tviburi does owe** (F10, F11): the USART guard's IDLE assumes a DMA that suspends as p654 says. A subset run that leaves `dma1`/`dma2` unguarded must name that dependency, which belongs in §4's contract.

## 2. MCO1 and MCO2

| | silicon (RM0433 Rev 9) | ArduPilot writes | the twin |
|---|---|---|---|
| `MCO1[2:0]` (`RCC_CFGR` 24:22, p391) | 000 hsi_ck (reset), 001 lse_ck, 010 hse_ck, 011 pll1_q_ck, 100 hsi48_ck, others reserved. "It is highly recommended to configure these bits only after reset, before enabling the external oscillators and the PLLs" | 010 on every HSE build, 000 on HSI builds (`stm32h7_mcuconf.h` 113–121, 300–301). **C2 right** (R5: `CFGR` = `0x08908800`) | v0.1.0 allows 000 only (`GuardedSTM32H7_RCC.cs:1569`) |
| `MCO1PRE[3:0]` (21:18, p392) | 0000 "prescaler disabled", 0001–1111 ÷1–÷15 | 4 | acknowledged, any value |
| `MCO2[2:0]` (31:29, p391) | 000 sys_ck (reset), 001 pll2_p_ck, 010 hse_ck, 011 pll1_p_ck, 100 csi_ck, 101 lsi_ck, others reserved | 000 | allows 000 only |
| `MCO2PRE[3:0]` (28:25, p391) | as `MCO1PRE` | 4 | acknowledged, any value |
| where the clock goes | §8.5.4 p345: on the MCO1/MCO2 pins, whose "GPIO port … has to be programmed in alternate function mode"; DS12117 Rev 10 Table 9: PA8 AF0 `MCO1` (p89), PC9 AF0 `MCO2` (p92) | Sentinel-03's hwdef has PA8 as `TIM1_CH1` (AF1) and no PC9 at all (Aethelgard `3ac0c729` fixture). **C3 right, read from the hwdef**; not measured from a pin trace | no MCO pin is driven; no clock leaves the chip in Renode |

- **The write order (C1 right).** ChibiOS `hal_lld.c` (in the pinned ArduPilot image) writes `RCC->CFGR = cfgr`, `MCO1` included, at line 290, and starts the HSE at lines 295–297. The records agree: 4417's `r5-1-tvitim` refuses `MCO1` at PC `0x081088B8`, then `TVI-RCC-HSE` at `0x081088C0`.
- So ArduPilot selects the HSE for MCO1 before the HSE runs, which is exactly the order p391 recommends.
- **The work order's planted case, "MCO1 selecting a source that isn't running", refuses ArduPilot at its first `CFGR` write** if it fires at the select.

**What silicon and twin differ on.** Silicon drives a clock on PA8 or PC9 only when the pin is in AF0. With the pin elsewhere, the selection is unobservable on both sides, running source or not. The real gap is a pin in AF0 carrying `MCOx`: silicon puts a clock out, the twin puts none.

**Leans (ruling Q1):**
- (a) `MCO1`: allow 000–100, each with its p391 line; 101–111 reserved, `unmodeled`. `MCO2`: allow 000–101, 110–111 reserved. Behaviour: "selects the clock for the MCOx pin; no pin is driven in the twin".
- (b) **The refusal moves to where the twin differs: a pin entering AF0 on PA8 or PC9 while `MCOxPRE` ≠ 0000**, `unmodeled` (the twin drives no clock on the pin).
  - Whether 0000 ("prescaler disabled") stops the output is not stated on p391–p392; it is a bench row. Until then, 0000 counts as live.
  - This rule sits in the GPIO guard, asking the RCC guard. The fence names "the RCC, USART and DMA guards", so **the GPIO guard joining the fence is a ruling.**
  - The alternative keeps the rule in the RCC guard by asking the GPIO guards' `WhichSignal` at each `CFGR` write. That misses a pin moved to AF0 after the write.
- (c) **The planted cases become:** PA8 in AF0 with `MCO1` live; a reserved `MCO1` value. Each is planted with a mutant.
  - "A source that isn't running" passes at the select, as p391 recommends.
  - It is refused if that pin is in AF0, by (b), whatever the source.

## 3. USART6

- **Why the query misses it.** `QueryKernelClock`'s table (`GuardedSTM32H7_RCC.cs:1340-1352`) has `usart1`, `usart2` and `usart3`, and no `usart6`, `uart4`, `uart5`, `uart7` or `uart8`. So `USART6EN` (`RCC_APB2ENR` bit 5, p469) is allowed 0 only, and the USART guard's `Clocked()` returns true for a port with no rule (L546–L551: F11's quiet rule).
- **The fix is one row on the same query every USART uses.** USART1 and USART6 share `USART16SEL` (`RCC_D2CCIP2R` 5:3, p417: "USART1 and 6 kernel clock source selection"). So `usart6` gets `UsartMux` with enable `0x0F0` bit 5, "§8.7.47 p469". `USART6EN` then becomes "modeled by the guard", as `USART1EN` is.
- **DMA (p605, the DMAMUX1 request table):** `usart6_rx_dma` is request 71, `usart6_tx_dma` is 72.
  - R5's platform wires `usart6 ReceiveDmaRequest -> dmamux1@71` (`platform.repl` L144). **U2 right.**
  - **Lean:** 71 joins `RaisedToMemory`, since the USART guard raises it where the platform wires it, as 41, 43 and 45 do. 72 joins `RaisedFromMemory` under the same `stock, wrong` acknowledgement as 42 and 46 (Q5 (c): an unpaced memory-to-peripheral stream).
  - **Ruling Q2:** 72 extends an acknowledged-by-value row, the class the audit's F6/F7 criticises. `TVI-WO-1309` adds the non-failing record for it. Is extending it here acceptable until then?
- **UART4, UART5, UART7, UART8** sit on `USART234578SEL` (p417), with enables on `RCC_APB1LENR` bits 19 and 20 (p463), 30 and 31 (p462). They are refused today, which is honest, not a silent pass.
  - **Lean (ruling Q3): add the four rows too.** It is the same table, four lines, and the adversarial pass names "a special case instead of the query every USART uses".
  - Their DMA requests (63, 64, 65, 66, 79, 80, 81, 82, by p604–p605) stay refused until a consumer row names one.

## 4. Packaging and the subset contract

**Today** (verified at `tools/tviburi-release/src/main.rs:710-717`, `verify` L724-797):
- The tarball holds four members: `MANIFEST`, `Tviburi.cs`, `TviburiRelease.cs.template` and `LEDGER.jsonl`.
- The ten restate files are bound only by `source` lines. `witnessed.sh` takes the whole `MANIFEST`; `tviburi-check` takes any named set.

**The ten files are not independent.**

| file | names another file's variable |
|---|---|
| `rcc` | re-registers all 58 stock names on `tviburiRcc`. Twenty-eight are instances other files cancel: adc3, adcM1S2, gpioPortA–K, dma1/2, timer1/8, i2c1–3, usart1–3/6, uart4/5/7/8. Restated alone, it un-cancels a consumer's own `@none` (E39, 4417 §4) |
| `gpio` | 24 routes to `tviburiTimer1` and 23 to `tviburiTimer8` |
| `dmamux` | `tviburiDma1`/`2` (2 each) and `tviburiAdc12`/`tviburiAdc3` (1 each) |
| the other seven | only `tviburiRcc` |

**Lean (ruling Q4): ship the ten as tarball members, and make each one independent, so that "a subset" means "fewer files", never an edited file.**
- **Packaging.**
  - The ten become members, each with a `file <sha256> <name>` line. That is `MANIFEST` format 3, since a format-2 reader would not know to bind them.
  - `verify` checks each.
  - `consumer-verify.sh` and the release notes name them.
- **Independence.**
  - `rcc` keeps the RCC's own registrations and the registrations of names no other restate file declares.
  - Each other file carries its instances' `tviburiRcc` registration; most already do.
  - The TIM1/TIM8 pin routes move from `gpio` into `timer`.
  - `dmamux` routes to `dma1`/`dma2` by an explicit two-line binding the contract names. **Second choice:** the release ships `dmamux` in two forms.
- **The subset contract, one section of the release notes, generated from the `MANIFEST`:**
  - A consumer may leave out any of these units: `timer`, `dma`, `usart`, `i2c`, `adc`, `flash`, `pwr`, and `spi2` (by not retyping it). `rcc`, `gpio` and `dmamux` are always restated.
  - Each unit left out names what goes quiet with it, from §5's live-rule list:
    - leaving `dma` out turns off `TVI-DMAMUX-LIVE` and `-PAIR`, and the USART guard's IDLE assumes p654's suspension (§1);
    - leaving `pwr` out runs the flash guard at VOS1 and turns off `TVI-RCC-VOS`/`-DBP`.
  - `tviburi-check` takes the expected set (§5) and fails a run with fewer, as F11 says.
  - `witnessed.sh` becomes a thin call of the same check, so the two cannot disagree.

## 5. F11: the live-rule set

**What a witness carries today** (`Refusal.cs` L125):
- every witness: `guard`, `model_version`, `mode`;
- GPIO adds `external` and `package`; ADC and PWR add `revision`.

**Neighbours are found by name at each access** (`TryGetByName`, `GetPeripheralsOfType`). Rules that go quiet without one:

| without | quiet |
|---|---|
| a DMAMUX guard | `TVI-DMAMUX-PAIR` (`GuardedSTM32DMA.cs:751`) |
| a DMA guard | `TVI-DMAMUX-LIVE` (`GuardedSTM32H7_DMAMUX.cs:432-438`); `TVI-DMA-SHARED` across controllers |
| a PWR guard | `TVI-RCC-VOS`, `TVI-RCC-DBP`; the flash guard judges at VOS1 |
| a USART kernel-clock rule | the USART guard receives at all times |
| `package` | GPIO's unbonded-pin rule |

**The witness is emitted at registration** (`RUL-12` amended), before later neighbours exist. So a witness cannot yet say which neighbours are guards.

**Ruling Q5, the options:**
- **(a) A `live` field on each `end` record,** a snapshot taken when the machine first starts, from which point the platform is whole. `tviburi-check --expect` reads it.
- (b) The witness moves to machine start. That changes `RUL-12`'s measured timing, and a construction failure's refusal moves with it.
- (c) A new record kind. Aethelgard's reader (`4417` d1) refuses an unknown kind, so it is a coordinated change.

**Lean: (a).** The `live` field lists each neighbour lookup as `<rule-or-neighbour>=guard|stock|none`, plus `package` and `revision`.
- `tviburi-check` takes `--expect <instance>=<set>`, generated from the `MANIFEST` and the units the consumer restated, and fails a run whose `live` set is smaller, naming each missing item.
- An `end` with no `live` field fails under `--expect`; without `--expect`, the check is today's.
- The planted mutant: a run with `dma` left out, checked against the full set, fails, naming `TVI-DMAMUX-LIVE`.
- Whether Aethelgard's reader tolerates an extra field on `end` is its own check (4417 d1 ported `tviburi-check`'s contract, which ignores extra fields, L301 test). Aethelgard's FEEDBACK must confirm it.

## 6. F14: stdin on a held pipe

**Every launch site holds Renode's stdin at `/dev/null`.**
- About 20 copies, in 4 groups:
  - `scripts/tviburi-spike:53`;
  - `tests/spike.sh` (six);
  - the ten per-guard harnesses;
  - `tests/1301/replay-1301.sh:161` (the budget job) and `tests/1300/replay-1300.sh:47`.
- No two share a function. `spike/` has more, none in CI.

**The A/B.** This is the budget job's own boot: its fixture, the HSI ELF built in CI's way (`a799dfb6…`, byte for byte, 23 s), main `89dc35e`'s release, recorded mode, and `ACCEPT_EXTERNAL`. It ran 4 boots a side, interleaved, with the order alternating:

| stdin | peak tree VmRSS, KiB | spread |
|---|---|---|
| `/dev/null` (today) | 1,048,740 · 997,004 · 1,076,180 · 1,078,380 | 81,376 KiB |
| held pipe carrying `quit\n` | 587,448 · 591,192 · 584,212 · 590,848 | **6,980 KiB** |

- The pipe takes **about 470 MiB** off the peak (median 1,062,460 against 589,148 KiB). F14's prediction of 50–300 MiB was **wrong**.
- The spread falls from 81 MiB to under 7 MiB, so that prediction was **right**.
- Every boot reached `AETHELGARD-BOOT-END`, and the wall is the same (11.1–12.1 s).

**What this means:**
- The budget's 32 MiB step sits far outside a 7 MiB spread, so the planted-64-MiB self-test can no longer hide in the noise.
- The 1.5 GiB consumer cap was raised on `/dev/null` figures. On the pipe, this boot peaks at 0.56 GiB.
- **Lean (for Scotty): the cap can return to 1 GiB**, with about 45 % headroom on this boot. The armed 12 s run (4417's R5, already on a pipe) peaked at about 0.72 GiB `VmHWM`.
- The fix is one shared function in `tests/ci/common.sh` and `tests/spike.sh`, used by every site. The per-guard harnesses then call it.
- **Re-plant:** keep the 64 MiB plant, with the self-test's window (32–128 MiB) unchanged, and add a refusal when the within-side spread exceeds the budget (F14's last clause).

## 7. F8: an enforcing ArduPilot boot in CI

- **HSI:** the budget job's fixture, with the ELF built in CI. It boots from the built tarball, enforcing, judged by `tviburi-check` over the restated set. No new input.
- **HSE:** Tviburi has no Sentinel-03 input.
  - `ffec68c5` is Aethelgard's generator output at `294e1071` (its `ardupilot-image` job, run 46270076486).
  - Built here from Aethelgard `main`'s committed fixture `crates/aethelgard-hwdef/tests/fixtures/sentinel-03.hwdef.dat` (`3ac0c729`), the ELF is **`fc09d3d6…`, not `ffec68c5`**. My 60 % prediction was wrong.
  - The 4417 R5 capture is armed DShot for 12 s (50–100 s wall). The timer guard refuses DShot there (§4 of 4417), so it can't be a pass case.
- **Lean (ruling Q6):**
  - A new fixture `tests/1300d/fixtures/aet-<commit>-sentinel-03/`: the generated `sentinel-03.hwdef.dat` and Aethelgard's build script, vendored at the commit whose ELF we pin, as `aet-1c32c8ea` does for Sentinel-02.
  - Plus a **5 s unarmed foreign capture** of Sentinel-03 (argv and scratch, with Aethelgard's sensor models as today; the DShot models absent, since unarmed boots don't start DShot) made with Aethelgard `main`'s CLI.
  - The HSE boot then declares `hseFrequency` 16 MHz and a stand-in VBAT level, as the armed replay does.
  - **Does the ELF have to be `ffec68c5` exactly, or a vendored hwdef's own ELF, pinned by its hash?** I lean to the latter, pinned, with its Aethelgard commit named.
- **Where:**
  - In `ci`, one new step in the `budget` job, which already builds the release and the HSI ELF. It boots enforcing (the budget's own boots stay recorded) and runs `tviburi-check`. It adds about 1 min.
  - In `release.yml`, the same script against the release job's tarball.
  - A planted would-refuse in each of three guards, not GPIO alone, fails the job. That is its self-test, with a mutant.
- **It replaces** `ci-memory.sh:121`'s GPIO-only grep as the claim behind "arms with 0 records".

## 8. Questions for the ruling

- **Q1 (MCO):** the refusal at a pin in AF0 carrying `MCOx`, in the GPIO guard (the fence widened to it), not at the select. Or the RCC-side alternative, with its gap named.
- **Q2 (request 72):** acknowledged unpaced like 42 and 46, until `TVI-WO-1309`'s record.
- **Q3 (UART4/5/7/8):** into the query with USART6, or USART6 alone.
- **Q4 (packaging):** ten members and format 3; independent files; the units in §4; `witnessed.sh` reduced to the check.
- **Q5 (F11):** a `live` field on `end`, snapshotted at machine start, or (b) or (c).
- **Q6 (F8):** a vendored Sentinel-03 hwdef with a new unarmed 5 s capture, pinned by its own ELF hash.
- **Q7 (the image):** CI and the release stay on `1e0ab105`.
  - The assemblies equal Aethelgard `main`'s `5072d92f`.
  - `5072d92f` carries Tviburi v0.1.0 at `/opt/renode/tviburi`, the audit's F26 loop.
  - `tviburi-release`'s pin check against Aethelgard's image passes on either.
- **Q8 (the 600-line rule against "one PR for (1) and (2)"):** (2) comes to about 1,100 lines (§9). **Lean: three PRs, each green alone**, then the release in its own PR:
  - **2a**, the HSE rows and the restatement: MCO, USART6 and its DMA, packaging and the subset contract;
  - **2b**, the live set: F11, with `tviburi-check --expect`;
  - **2c**, CI: F14 everywhere, the budget re-measured and re-planted, and F8's two boots.
  - Or one PR over 600 lines, if the architect prefers the work order's wording.
- **Q9 (MAVLink):** no Tviburi change. The finding goes to Aethelgard's FEEDBACK as §1 states it. §4's contract names the dependency.
- **For Scotty:** whether the consumer's cap returns toward 1 GiB (§6).

## 9. Size of (2), estimated

| piece | lines |
|---|---|
| RCC: MCO rows; usart6 (and uart4/5/7/8) rows; ledger text | ~60 |
| GPIO: the MCO pin rule | ~40 |
| DMA: 71, 72 | ~10 |
| Release: ten members, format 3, `verify`, tests | ~150 |
| Restate independence (the awk generators), the contract section | ~120 |
| F11: `live` on `end` in `Refusal.cs` and each guard's set; `tviburi-check --expect` and tests | ~250 |
| F14: one shared launch function and about 20 call sites; budget re-plant and spread refusal | ~150 |
| F8: the fixture, a boot script, two workflow steps, the plants | ~250 |
| Planted cases and mutants | ~100 |
| **Total** | **~1,130** |

## 10. Predictions, graded

| # | result |
|---|---|
| C1 | **right:** `CFGR` (`MCO1`) before `HSEON` (`hal_lld.c` 290, 295–297; PCs `…88B8`, `…88C0`) |
| C2 | **right:** `0x08908800` |
| C3 | **right**, from the hwdef (not a pin trace) |
| U1 | not run (it needs the build) |
| U2 | **right:** `ReceiveDmaRequest -> dmamux1@71` |
| M1 | **right:** 523 B exactly |
| M2 | **right:** the consumer's model, p654 |
| M3 | (i) right (347 B); **(ii) wrong** (719 B: the offset alone does not restore it); (iii) right (8,238 B, 7,360) |
| M4 | **right:** the trace above |
| M5 | not contradicted; no change |
| P1, P2 | P2 **right** (three files; the rcc file's 28 names); P1 not built |
| F8 | HSI: not run enforcing yet. HSE ELF from the committed fixture: **wrong** (`fc09d3d6`) |
| F11 | not built |
| F14 | drop **wrong** (about 470 MiB, not 50–300); spread **right** (7 MiB) |
