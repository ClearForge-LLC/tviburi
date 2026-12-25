# TVI-WO-1313 FEEDBACK: the Nucleo bench kit

Branch `wo/tvi-1313-bench-kit`. Built by tvi1313 on 2026-12-24.

## What was built

- **`bench/` holds the kit's source:**
  - `bench/fw/bench.rs`: the bench-only variants. It is built with rustc alone, like `firmware/*.rs`, and includes `firmware/supply.rs`, `firmware/pins.rs` and `firmware/link.x` as they are.
  - `bench/rows.tsv`: one line per step of a `model/bench-checks.tsv` row.
  - `bench/run.sh`: bash plus probe-rs.
  - `bench/build.sh` and `bench/elf.sh`: build the ELFs in the pinned image, by `capped-run`.
  - `bench/twin.sh`: runs each row's ELF on the twin with every guard recorded.
  - `bench/selftest.sh`: the self-test.
  - `bench/README.md` and `bench/.gitignore`.
- **ELFs are not committed.** `rows.tsv` carries each one's sha256. The build reproduces them byte for byte, so the self-test refuses a tree whose ELFs differ.
- **One CI step**, in `.github/workflows/ci.yml`'s `enforcing` job (lines 147-150). It runs `bench/selftest.sh` in the image the job already pulled. It is tvi1312's ground, and I told them on the bus.
- **The delivered kit** is in `/home/forge/bench-kit/`: `run.sh`, `rows.tsv`, `README.md`, `KIT-COMMIT` and `elf/` (ELFs plus `SHA256SUMS`).
  - Group 1 was delivered at 18:53Z (commit 4d781c0).
  - It was replaced whole at 19:03Z (242c7b3), after the first advisor review: SR2 after the read-back, the fault handler in F2/F3, a pause before ADEN, probe-rs's argument order, and one sha256 per result line. 242c7b3 is the kit that ran on silicon at 19:17Z.
  - Group 2 is added as listed below.

### run.sh

- **Modes:** `ROW...`, `--group N [--unattended] [--allow-erase]`, and `--list`.
- **Each step:**
  1. Checks the ELF's sha256 against `rows.tsv`. A mismatch is REFUSED, and the step is unclear.
  2. Runs `probe-rs download --chip C --verify ELF`.
  3. Zeroes the marker and capture words with `probe-rs write --chip C b32 0x20000100 0 ...`.
  4. For a scope row, prints where to probe and waits for the scope.
  5. Runs `probe-rs reset --chip C`.
  6. Asks for the power cycle or RESET press, if the row has one.
  7. Waits the settle time.
  8. For a scope row, asks its y/n questions.
  9. Reads the marker first, then the row's words (`probe-rs read --chip C b32 ADDR 1`).
- **Argument order:** `--chip` comes straight after the subcommand. That is the grammar Scotty's 18:50Z note verified on t9o777.
- **Errors:** probe-rs's last stderr line goes into the step's note.
- **Output:** one result line per row, in bench-checks.tsv's result format (id, board, date, firmware sha256, read-back, verdict), plus a `#` line saying why. All of it goes to `results-<date>.tsv`.
- **Verdict:**
  - A failed requirement (the marker, the reset that happened, an observation the row needs) gives unclear.
  - If confirms and refutes both hold, the step is unclear.
  - Otherwise the row refutes if any step refutes, and confirms if every step confirms.
  - Anything else is unclear.
  - No answer, end of input, or `skip` gives unclear, never a guess. Nothing assumes a tty.
- **Unattended:** `--unattended` skips and lists every row that needs a hand (a power cycle, RESET, or an observation). That means P2, P5, and all of Group 2. F2 and F3 run only with `--allow-erase` (Scotty, 18:52Z). The exit code is 0 only if every row that ran confirms.
- **Shared runs:** a step whose ELF, actions, settle time, reads and questions match an earlier step of another row in the same invocation reuses that read-back, unless the step has a power cycle or RESET in it. That is how R1+B6 and R2+B7 are one run each, as the work order asks.

## Group 1: the 20 rows (and X1, a diagnostic)

**Self-test** on Furnace, commit 8d91c72 (Groups 1-3): 117 checks ok, 0 failures, loadavg 14.27 18.58 19.98. The FLAGs it prints are each a rows.tsv twin entry stated on purpose:
- D2: another rule, unfinished.
- R1, R2: TVI-SPI-KERNEL.
- R11, R14: TVI-GPIO-MCO.
- P4, R12: their 10 s soak is not run to its end on the twin.

The route inventory passes (class=code).

**On the twin, every guard recorded, the first would-refuse is the row's rule for 19 of the 20 rows.** F3, P2 steps 2 and 3 pass, as their rows predict.

**The exception is D2.** The twin's first would-refuse is TVI-DMA-DONE, not the row's TVI-DMA-EN, and its run never reaches the marker.
- The twin completes the M2M transfer at the EN write and leaves EN = 1. The firmware's wait for EN = 0, before the PAR write, never ends.
- `rows.tsv` records this (`refuses:TVI-DMA-DONE,unfinished`), and the self-test prints it as a FLAG.
- **The acceptance's "the right refusal each time" is therefore met for 19 rows, not 20.** That is a twin finding for tvi1311, not a kit defect. On silicon the wait ends when the transfer does (from the row's own text).

**Variants the kit uses from `firmware/` as they are** (B1 and B3 used spi1-modf and spi1-iolock until the silicon run below):

| Row | ELF |
|---|---|
| R3 | rcc-pll |
| R9 | rcc-divr |
| T1 | timer-lock2 |
| T2 | timer-lockfrozen |
| D1 | dma-tcm |
| F5 | flash-lockedcr |

**Bench variants, and why no `firmware/` variant runs the row as written:**

| Row | Bench variant | Why not firmware/ |
|---|---|---|
| B1, B3 | b1, b3 | spi1.rs's modf and iolock, with SPI1 made ready first (PLL1RDY, the enable read back): as they are, every SPI1 write was lost on silicon (below). |
| B2 | b2 | spi1.rs has no variant that captures CFG2 before and after the SSIOP write. |
| B4 | b4 | The same, for CFG1 around MBR. |
| B5 | b5 | spi1.rs's `unenabled` never sets SPI1EN; the row sets it after the CFG2 write and reads CFG2. |
| R10 | r10 | Captures PLLCKSELR and CFGR before the HSION clear, and CR three times after it. HSE in bypass. The Nucleo's HSE is the ST-LINK's 8 MHz MCO; the crystal X3 is not fitted (UM2407 Rev 6 §7.5.1 p26). The RCC guard acknowledges HSEBYP by name (p384). |
| R13 | r13 | Captures PLLCKSELR around the PLLSRC write. |
| D2 | d2 | dma.rs's `en` is P2M; the row needs M2M of 0xFFFF bytes with PAR moved mid-transfer. FCR is 0x21, as dma.rs writes it. With 0x25 (DMDIS) the twin refuses TVI-DMA-FIELD first. Silicon sets DMDIS itself in M2M (from memory, not checked). |
| F2, F3 | f2, f3 | flash.rs's `wrhlow` stops at START2; the rows erase, program and read back. |
| F4 | f4 | flash.rs's `badkey` would lock up on silicon (a bus fault with no handler). The bench variant installs a vector table that records CFSR, HFSR, BFAR and the stacked PC, and steps past the fault. |
| A1 | a1 | adc.rs's `kernel` neither calibrates nor waits for PLL2RDY. |
| P2 step 1 | p2a | The same writes as pwr.rs `second`, plus an RCC_RSR capture, so step 1 proves its power-on (PORRSTF). |
| P2 steps 2, 3 | p2r | |
| P5 | p5 | pwr.rs's `invalid` makes one write. The row needs RSR at boot (a power-on, not a stale flag) and CR3 around both writes. |

**`firmware/` is unchanged.** No variant needed it changed.

**"Then halt" cannot be done as written.** probe-rs 0.32 has no halt subcommand; attaching halts, and `read` resumes the core after it. The firmware therefore captures what the row reads at its moment into DTCM words (C0..C7). The probe reads them after the done-marker.

### Group 1 on silicon (t9o777, kit 242c7b3, 19:17-19:22Z, the architect's run)

- **Ran:** 18 of 20, unattended with `--allow-erase`, in about 8 minutes, with no hangs.
- **Skipped:** P2 and P5, which need Scotty at the board.
- **Confirm (13):** B4, B5, R3, R9, R13, T1, T2, D1, D2, F3, F4, F5, A1.
  - **B4's and B5's confirms must not be recorded.** See the next point: B4 confirms if no write takes at all, and B5's run had no kernel clock, so the missing bus enable it tests is confounded.
- **Unclear (3): B1, B2, B3, a kit defect.** Every SPI1 write read back 0, while SR read its reset value 0x1002.
  - spi1.rs (modf, iolock) and my b2/b4, copied from its "modeled" path, all write SPI1 straight after PLL1ON and SPI1EN, with no wait for PLL1RDY and no read-back of the enable (RM0433 p372 b)).
  - **Fixed:**
    - B1-B4 make SPI1 ready first. B1 and B3 become bench variants: spi1.rs's modf and iolock, with SPI1 made ready first.
    - B5 starts PLL1 first, so only the bus enable is missing.
    - Each row now requires proof that its writes took: B1 SSM, B2 CFG2 before, B3 IOLOCK, B4 SPE, B5 a write after the enable.
  - **X1** (a diagnostic, not a bench-checks row) tells the two causes apart on silicon. If SPI1 ignores writes until its kernel clock runs, the twin's SPI guard and spi1.rs are both wrong about silicon. That would be a finding for tvi1311.
- **Refute (1), where the kit read correctly and silicon disagrees with the prediction:**
  - **F2:** WRHIGHFREQ = 01 at 200 MHz programmed correctly: WORDS_WRONG = 0, no SR2 error bits on erase, program or read, FAULTS = 0. The architect's sentence, to be recorded with it: "One part at room temperature: margin, not a spec. The guard stays: it judges against RM0433's table, never against one sample."

- **R10: refutes,** with the proof, on 6d55870 at about 20:08Z (architect, 20:10Z). The earlier 242c7b3 run was ruled unrun (19:36Z) because it never captured PLLCKSELR.
  - Read-back: `CR_BEFORE=0x03074025 PLLCKSELR_BEFORE=0x02020200 CFGR_BEFORE=0x00000012 CR_AFTER=0x03074000 CR_1MS=0x03074000 CR_7MS=0x03074000 CFGR_AFTER=0x00000012`.
  - The premise is proved: PLLSRC = 00 (HSI), PLL1ON and PLL1RDY, and SWS = HSE.
  - The HSION clear took effect: HSIRDY = 0 at about 60 µs, 1.3 ms and 7 ms.
  - **PLL1RDY still read 1 at 7 ms with its reference stopped,** so it is a silent loss of clock. The RUL-18 consequence is the architect's (bus, 20:10Z).

**The rerun on 6d55870 (20:06Z, `--unattended B1 B2 B3 B4 B5 X1 R10`):**
- B1, B2, B4 confirm. B2 reads `CFG2_AFTER=0x04400000`, so the ready-first fix works.
- B3, B5 and X1 were unclear. **All three were the kit's fault, not the chip's.** Each read-back shows its CFG2 write took: SSM (bit 26) is there every time. But MASTER (bit 22) was dropped in three sequences, and the kit's exact values assumed it would stay:
  - **B5:** `CFG2_AT_ENABLE=0` (the write made before SPI1EN was ignored, as the row predicts), but `CFG2_ENABLED=0x04000000`. Its requirement now judges SSM, which proves the write took. The ELF is unchanged, so the same read-back would now confirm.
    - This terms change came after the result was seen. **The architect should re-run B5 rather than re-judge the old line.**
  - **X1:** `CFG2_NO_KERNEL=0x04000000`, `CFG2_KERNEL=0x04400000`. With SPI1EN read back, **a write takes with no kernel clock**, as the twin takes it. So the B1-B3 zeros at 242c7b3 came from writing before the enable read back, not from a missing kernel clock.
    - X1 now judges SSM, and its ELF is back to the one that ran (7ece66f).
    - The D2CKRDY leg I drafted after the advisor's review is dropped. A wait on D2CKRDY in spi1_ready could hang, since R10 read D2CKRDY = 0 while running.
  - **B3:** `CFG2=0x00000000 CR1=0x00010000`. IOLOCK took, and SSM is 0, but MASTER from the first write was gone too, so a lost write could not be told from a held lock.
    - The first write now carries AFCNTR (bit 31). IOLOCK locks CFG2[31:16], so AFCNTR = 1 in the final read proves the first write took. A firmware read of CFG2 between the writes would be the honest proof, but the twin refuses it (TVI-SPI-MODF: CFG2 read with MASTER on hardware SS), and that is exactly the state in which silicon dropped MASTER (`CFG2_FIRST`).
    - The row judges SSM only. Its ELF changed; re-run it.
- **For tvi1311, a silicon finding: MASTER is dropped.** On rev V:
  - MASTER was kept after CR1.SSI = 1 then MASTER|SSM (B2).
  - It was kept when SSM was already 1 (X1, second write).
  - It was lost from a first MASTER|SSM write with SSI = 0 (B5, X1 first write).
  - It was lost from MASTER with SSM = 0 (B3), with SPE = 0 throughout. **That is not the MODF the twin models** (MODF needs SPE = 1).
  - Four points don't settle the rule. A row is worth adding.

**Every unattended row has run** on t9o777 (the architect, 20:50Z; `results-2026-12-24.tsv` keeps every line, and nothing is overwritten):

| Row | Verdict | Kit | ELF sha256 (first 8) |
|---|---|---|---|
| B1, B2, B4 | confirm | 6d55870 | 745366b0, e418b4ff, 44c2b2a5 |
| B3 | confirms (`CFG2=0x80000000 CR1=0x00010000`: AFCNTR from the first write, then SSM held off by IOLOCK) | fbc2047 | daff3d14 |
| B5 | confirms (`CFG2_AT_ENABLE=0`, `CFG2_ENABLED=0x04000000`) | fbc2047 | d1c0aee1 |
| X1 | confirms (`CFG2_NO_KERNEL=0x04000000`) | fbc2047 | 7ece66fb |
| R10 | refutes, with its proof | 6d55870 | 221ef5f5 |
| P3 | confirms | 6d55870 | 034398d8 |
| D3 | confirms (`RX=1 RXHEX=30`, the CPU's control byte only; `NDTR=4`, `LISR=0`; UE, TE, DMAT read back) | fbc2047 | 7c4d18b5 |
| R3, R9, R13, T1, T2, D1, D2, F3, F4, F5, A1 | confirm | 242c7b3 | unchanged since |
| F2 | refutes (ruled margin, not a spec) | 242c7b3 | unchanged since |

B3, B5 and X1 were also run on 6d55870 and came back unclear. That was the kit's fault: the exact values assumed MASTER would stay set, as described above. Those lines stay in the results file.

**The delay loop's rate is confirmed on silicon.** R14's marker read `AF7E0002` at both 12 s and 20 s, so `pause()` runs at the assumed rate, and Group 2's settle times stand.

## The sitting (2026-12-25, about 01:11Z to 05:51Z)

- **Setup:** kit 7b628b4 (the ELFs of fbc2047), probe-rs 0.32.0, one NUCLEO-H753ZI rev V, room temperature. The bench session ran the kit over SSH; Scotty handled the board and the scope.
- **No prediction was edited.**
- **Source:** the architect's report on the bus (05:58Z). I did not read the files myself; they are on t9o777 (user claude):
  - `~/bench-kit/results-2026-12-25.tsv`, sha256 `d38c3a358224a272eb97d870fa539c9ac5daa48d5724d45919a10aa1764c1166`;
  - `sitting-p1-cycles.log`, `sitting-f1-fault-registers.log` and `sitting-p4-registers.log` under `~/bench-runs/`.

**21 rows: 12 confirm, 6 refute, 3 unclear.**

| Row | Verdict | Read-back, as reported |
|---|---|---|
| R1, B6 | confirm | |
| R4, R5, R6, R7, R8 | confirm | The clock runs about 3 s, then stops. Afterwards the line rests high in R6, R7 and R8, and low in R4 and R5. |
| U3 | confirms | Probe-point substitution (below). |
| I2 | confirms | No edge; CR2 = 0x000120A0 (START stays 1); ISR = 1 (BUSY 0). Trigger on SDA only. A wire test before and a control pulse on PB9 after prove the wiring and the scope. |
| R11 | confirms | 18.06 MHz on PC9, both steps. |
| R14 | confirms | 12.94 MHz, no doubling; PLLCKSELR 0x02020200 unchanged. |
| G3 | confirms | Step 1: 64.2 MHz, from the wave spacing in the scope photo (the scope's own readout, about 41 MHz, was wrong at that speed). Step 2: 16.05 MHz. Probe-point substitution (below). |
| P1 | refutes, 10 of 10 | VOS ready in 1039-1050 SysTick cycles, about 16.2-16.4 µs at 64 MHz. |
| P5 | refutes | PWR_CR3 written 0x03, read back 0x42; ACTVOSRDY stayed 1. |
| R2, B7 | refute | SCK on D13 (PA5), about 250 kHz. |
| P4 | refutes | 725 passes; CRC_BAD = RAM_BAD = FAULTS = 0; BOOTS = 1. After: CFGR 0x1B, D1CFGR 0x48, PLL1DIVR 0x01010231, D3CR 0x6000, ACR 0x24. |
| R12 | refutes | 670 passes; CRC_BAD = FAULTS = 0; 560 of 560 bytes echoed clean; UART_ERRS = 0; D3CR 0x6000. |
| P2 | unclear | PWR_CR3 reads 0x46 after power-on and 0x42 after a RESET press. Writing 0x06 reads back 0x42, a value the row's terms don't cover. |
| G1 | unclear | The scope was quiet, as predicted, but the requirement (EOT) was not met: SR = 0x00020012, CR1 = 0x1201, CR2 = 2. |
| F1 | unclear | Its fault record stayed 0: MARK = 0xAF7E0002, STAGE = 2, BAD = 0, DONE_N = 0, CFSR = 0. |

**Rulings (architect, 05:58Z), and what each result implies.** Nothing below is built; each is ruled separately.

- **P4 and R12: did not fail on one chip, at room temperature, for 10 s.** That is all they show. They are not evidence that running out of envelope is safe, and the envelope rules stand.

- **P1 corrects the VOS timing.**
  - The PWR guard's "ACTVOSRDY and VOSRDY at once (acknowledged by name)" is about 16 µs on rev V at room temperature.
  - **Implied fault row:** the twin holds VOSRDY at 0 for a modeled time after a VOS write (about 16 µs, or a stated band). A firmware that reads VOSRDY once, without polling, then gets the same answer it would on silicon.
  - **My caution on the threshold:** the refute line of 1024 cycles (16 µs) is the kit's. The bench-checks row's prose says "a count that a firmware could not ignore (tens of us or more)", and 16 µs sits just over the kit's line but under "tens".

- **P5 and P2 correct PWR_CR3's read-back bits.**
  - On rev V, SCUEN (bit 2) reads 0 after the first write and stays 0 across a RESET press, until POR. Bit 6 stays 1 from the reset value 0x46.
  - **Against P5's prediction:** an illegal 0x03 is not taken as written (it reads 0x42), but ACTVOSRDY stays 1, where the guard models it dropping to 0.
  - **Implied twin change:** PWR_CR3 serves SCUEN = 0 after the first write, where the guard now keeps and serves what was written. The illegal-pair case keeps ACTVOSRDY as it was.
  - **Implied spec-text change:** the p308 reading "locked until a power cycle with ACTVOSRDY 0" becomes "ignored, with SCUEN cleared; ACTVOSRDY unchanged" for rev V.
  - **P2's terms compared exact words** (0x02, 0x06), so bit 6 alone failed them.
  - **P2 redesign, a recommendation:** judge the supply bits (&0x07), and make the second write differ in a bit the read-back can show. As built, both writes ask for the LDO, so a taken write cannot be told from an ignored one.

- **R2 and B7: SCK present.**
  - With SPI123SEL = 100 (per_ck) and PLL1 never started, the mux did switch. About 250 kHz is per_ck's 64 MHz HSI / 256 (MBR = 111).
  - **Implied fault-row change:** TVI-RCC-KERNEL and TVI-SPI-KERNEL refuse this order as a stuck mux (the old clock never ran). On rev V it is not stuck, so that predicted-fault is wrong for this case. The row to keep is the one where the new source is off.
  - **Implied spec-text change:** RM0433 §8.5.10 p371-372, read as "both clocks present to switch", does not hold when the old clock never ran.
  - R1 and B6 confirm as predicted.
  - The ruling owed on R1/R2's rule column (TVI-SPI-KERNEL first on the twin) is still open.

- **G1: unclear, as the kit judged it.**
  - The writes took (CR1 = 0x1201: SSI, CSTART, SPE; CR2 = 2), and PLL1 was on (the g1 path calls `pll1_on`).
  - But the transfer never started: CTSIZE stayed 2, EOT 0. So the quiet pin cannot be credited to AF6 being blank.
  - The difference from R2/B7, which do clock, is PA5 on the blank AF6 with no SPI pin routed.
  - **My inference, not shown by the row:** this H7 SPI master may need its SCK pad on the SPI's AF to progress.
  - **Redesign, a recommendation:** route MOSI on its AF while PA5 sits on AF6, so EOT can be met with SCK unrouted. Or read the stall itself (EOT 0 with CTSIZE unchanged) as the row's datum.

- **F1 stays unclear.** The kit's verdict stands.
  - **Evidence, labelled as such** (registers read live before the power cycle, not by the kit): CFSR = 0x00000101 (IACCVIOL, IBUSERR), HFSR = 0x40000002 (FORCED, VECTTBL), ICSR = 0x00000803, CFGR = 0x1B, D1CFGR = 0x48, ACR = 0. That is a forced hard fault, with a vector-table read fault.
  - The inference that the handler itself could not be fetched, so recorded nothing, fits the prediction (data fetched with too few wait states is wrong). But the row cannot show it.
  - **Row redesign, a recommendation and not built:** write the fault record from code and a vector table that do not depend on the flash wait states under test (ITCM, or a RAM vector table), or make a debugger read before the power cycle part of the kit.

- **Probe-point substitutions,** each with its proof:
  - **U3** was probed at Zio D1, because CN12 has no header pins fitted. D1 = PB6 was proven by toggling it, with a control pulse.
  - **G3's PA8** was reached by a jumper leaned into the CN12 pin 23 hole. Step 2's 16.05 MHz (HSI / 4, written only to MCO1) shows the jumper was on PA8.

**Still owed (architect):** the rulings on R1/R2's rule column, D2's twin, and U1 and U2. They stay open items.


## Group 2 (scope; best effort)

**Built and in `rows.tsv`:** R1+B6 (one run), R2+B7 (one run), R4, R5, R6, R7, R8, G1, U3, I2, G3 (two steps), R11 (two steps), R14. All are bench variants. Each prints where to probe, waits for Scotty to set the scope before it resets the board, then asks y/n questions. The answers sit in the read-back beside the registers.

**Pins, verified against UM2407 Rev 6 and DS12117 Rev 10 Table 9:**

| Signal | Pin | Where on the board |
|---|---|---|
| SPI1_SCK | PA5 | Zio D13: CN7 pin 10 (Table 18), or CN12 pin 11 (Table 22). LD1 is on PB0 by default (SB39 ON, SB47 OFF), so PA5 is free. |
| MCO1 | PA8 | CN12 pin 23, or TP4 (Tables 9 and 22). |
| MCO2 | PC9 | CN12 pin 1, or CN8 pin 4 (Tables 19 and 22). |
| USART1_TX | PB6, AF7 (p90) | CN12 pin 17. |
| I2C1_SCL | PB8, AF4 (p90) | Zio D15: CN7 pin 2. |
| I2C1_SDA | PB9, AF4 (p90) | Zio D14: CN7 pin 4. |

- **U3 deviates from `pins.rs`:** pins.rs's USART1_TX is PA9, but PA9 is USB VBUS on this board (SB23 ON by default, UM2407 Table 9), so U3 probes PB6. UM2407 Table 11 says PB6 can also reach Zio D1 or the ST-LINK through SB8 and SB9, and the probe text says so.
- **I2C1 uses PB8/PB9, not pins.rs's PB6/PB7,** because they are the Zio header's I2C pins.
- **R4-R8 run, then stop.** SPI1 sends continuously for about 3 s (12 SysTick wraps), then the loss, then about 2 s more. The firmware counts the bytes TXDR accepted after the loss: at most the FIFO if SCK stopped. Questions: "did SCK toggle for 3 s" (required) and "is it toggling now".
  - Confirms needs "not toggling" and the small count.
  - Refutes needs "toggling" and the large count.
  - A disagreement between the scope and the count is neither, so unclear.
  - After the marker, SPI1 is fed for ever, so a clock the loss did not stop stays on the scope.
- **SCK speed:** MBR = /256 on every SPI row, so any scope sees it. That gives 781 kHz on pll1_q_ck at 200 MHz, 250 kHz on per_ck from HSI, and 31 kHz on HSE.
- **R7 uses HSE in bypass,** as R10 does.

**Deviations from the rows' text, each forced:**
- **Two TXDR bytes with TSIZE = 2, not "one TXDR byte"** (R1, B6, R2, B7, G1). The twin does not implement TSIZE = 1 (TVI-SPI-FIELD, implemented values 0, 2, 4, 7 by ruling), so TVI-SPI-FIELD would come before the row's rule. With TSIZE = 0, EOT never sets, and EOT is what these rows read.
- **R1's "SR.TXC stays 0" is not judged.** TXC is 1 at reset (SPI_SR resets to 0x1002, RM0433 p2224), so the read-back records it and SCK and EOT decide.
- **R1 and R2 name TVI-RCC-KERNEL, but the twin's first would-refuse for their firmware is TVI-SPI-KERNEL.** The SPI guard asks the RCC guard's kernel-clock query at SPE. `tests/1300/rcc.sh`'s own `scar` case expects TVI-SPI-KERNEL for the same firmware. `rows.tsv` records it (`refuses:TVI-SPI-KERNEL`), and the self-test FLAGs it. bench-checks.tsv's rule column for R1 and R2 needs a ruling: it is not mine to edit.
- **OSPEEDR = very high on PA8 and PC9** (G3, R11, R14), so 16-64 MHz reaches the counter. The rows don't mention speed, and it changes no clock.
- **I2's pins are open-drain with their internal pull-ups on,** plus the two external pull-ups the work order names. TIMINGR is i2c.rs's config value (0x10C7123C). It is never clocked here, so its rate doesn't matter.

**Frequency bands are Scotty's reading (G3, R11, R14).** "About 64 MHz", "about 16 MHz", "18.000 MHz within the HSI's own tolerance" and "about 12.9 / 25.8 MHz" are asked as y/n. I did not invent a tolerance figure: DS12117's HSI accuracy was not checked.

**On the twin:** R1, B6, R2, B7, G1, U3, I2, G3, R11 and R14 run there in the self-test. R4-R8 do not: their 5 s of fed SPI is too slow there (each feed is a peripheral access), and `rows.tsv`'s twin column is `-` for them.

## Group 3 and Group 4

**F1, P4 and R12 never run unattended** (ruled 20:10Z), because each needs a power cycle after it. `--allow-envelope` is removed. They are the last section of `bench/SITTING.md`: one sheet for Scotty's sitting in run order (the owner's order, 20:35Z: P2, P5, P1, Group 2, then F1, P4 and R12; he approved those out of envelope at about 20:33Z, "Yes to the envelope rows", and run.sh records that beside each one's result), naming connectors, pins and scope settings.


**Built (bench variants):** F1, P4, R12, P1 (ten steps, one per power-on), P3 and D3.

- **F1, P4 and R12 run out of envelope.** run.sh prints a warning first; `--unattended` never runs them.
  - F1 and P4 fault into a handler that ends the run, with the fault's words, so a fault is the confirmed answer rather than a hang.
  - P4 and R12 count their boots in DTCM: a reset mid-soak shows as BOOTS 2 or more, with RSR at boot.
- **Serial (D3, R12):** run.sh opens `BENCH_TTY` (default /dev/ttyACM0) with stty, 115200 8N1 raw. It drains what is buffered, and captures from before the reset to after the settle time.
  - R12 also sends 20 lines from 1 s after the reset and compares the echo byte for byte.
  - A port it cannot open makes the row unclear.
  - The architect reported that the VCP is open to `claude` on t9o777 from 18:51Z.
- **Thresholds (P1, P3):** "small" and "a count a firmware could not ignore" became powers of two in SysTick cycles at 64 MHz, because the term grammar has only masks. Under 512 cycles (8 µs) confirms; 1024 (16 µs) or more refutes; between is unclear.
- **P1 zeroing:** a power-only step now zeroes the marker before the power cycle, so a cycle that didn't happen reads as unfinished, not as the previous boot. P2 step 3 benefits too.

**Not built: U1 and U2. They can't be done as written with this bench.**
- U1(d) needs an inverted serial source.
- U2 needs a logic analyser on TX and RX, and baud and frame captures the host's serial port can't stand in for.
- U1(a)-(c) could run through the VCP with the host changing its own baud and parity. That's a follow-up if wanted.

Group 4 (I1, D4, G2) was not built, as the work order says.

## Adversarial pass

**A fresh reviewer read run.sh, rows.tsv and bench.rs with the work order's contract**, and nothing else. It found three real defects; all were fixed, and the self-test now checks each:
1. **P1 would have run only two of its ten power-ons.** The reuse cache keyed every column but the step, so steps 3-10 would have reused step 2's read-back. Reuse now happens only across rows (R1+B6, R2+B7), never within one, and never for a step with a power cycle or RESET.
2. **`--unattended` did nothing for a row named on the command line,** so `./run.sh --unattended F2` would have erased flash. Row mode and group mode now share one skip rule.
3. **R12's echo could fail by overrun.** The firmware polled RX once per 1 KiB of CRC, at about 200 µs a step against an 87 µs byte. That would have confirmed with nothing wrong on the chip. It now polls every 16 bytes, and a wrong echo confirms only with no overrun (ORE = 0).

**Smaller fixes:**
- G3's contradictory answers (16 MHz and quiet both "y") now read unclear, not refutes.
- `skip` is matched in any case.
- A failed serial write leaves no ECHO, so the row is unclear.
- The 20 echo lines keep their newlines.

**Checked clean, by the reviewer:**
- The verdict core: a non-hex value (`unread`, unset) holds neither as `=` nor as `!=`.
- Every early return is unclear.
- Every term's name is one that is read or answered.
- Every `cap(i)` slot matches its row's address.
- The register addresses and bits in bench.rs.

**Before the reviewer:**
- An advisor review found SR2 not read after F2/F3's read-back, ADEN set too soon after ADCAL, and `--chip` after positional arguments. All three fixed in 242c7b3.
- My own pass found P5's PORRSTF possibly stale (it now captures RSR at boot and clears it) and P2 step 1 with no proof of power-on (p2a).

## Independent review (architect, 2026-12-25 07:45Z) and its fixes

Six findings, all fixed in one push. The self-test checks each (124 checks, 0 failures, against the twin's run of f344cac).

1. **HIGH: a power cycle that never happened could pass its own proof.**
   - Before: a `flash,power` step reset the board after the download, so the firmware ran, wrote its words and the marker, and only then was the power cycle asked for. Enter without a power cycle left that reset run's read-back, PORRSTF included if it was still set.
   - Now there is no reset before a power cycle. With the core halted (probe-rs `write` leaves it so), run.sh zeroes the row's words and clears RCC_RSR's flags (RMVF set, then reset: RM0433 Rev 9 p450-451), in both the `flash,power` and the power-only steps. The marker and PORRSTF it reads can only come from that power-on.
   - The self-test's stand-in now keeps what run.sh writes until a reset. With `STUB_POWER=1` a power-on happened; without it, nothing ran. Checked:
     - P5's call order: download, the words zeroed, RCC_RSR cleared, no reset, then the reads.
     - P5 answered Enter with no power cycle: MARK 0, unclear.
2. **P3 confirmed on a bit that never dropped.** Its requirement is now `MARK=AF7E0002,STILL_READY=0`. On the twin, STILL_READY is 0 and P3 still confirms.
3. **D1 confirmed on a zero the kit wrote itself.**
   - Its requirement is now `MARK=AF7E0002,LISR&28!=0`: TEIF0 (bit 3) or TCIF0 (bit 5), so the stream reached an end, an error or a transfer's end (§15.5.5 p665). EN cleared is not required. Hardware clears EN on both kinds of end, so it adds nothing to TEIF0 or TCIF0, and it would also read 0 for a stream that never started (from memory: S0CR.EN's description in §15.5.5).
   - The bit positions are from memory, as the row's text says. A stream that never ran leaves both 0, and the row is unclear.
   - On the twin, D1 still refutes: the twin's DMA reaches DTCM and writes 0x11111111, with its end flag set.
4. **Attended runs had no gate on the risky rows.**
   - F2 and F3 now need `--allow-erase` in every mode, named or in a group. The self-test runs F2 attended without the flag: skipped, nothing flashed.
   - F1, P4 and R12 (`ENVELOPE` in run.sh) are each asked y/n first. After one runs, the next row runs only once a power cycle is confirmed; otherwise the run stops, with exit 1.
   - Checked: F1 answered y, F1 answered n (never flashed, B1 runs), and F1 with no power cycle after it (B1 never flashed, exit 1).
5. **The self-test did not test the verdict rule.** Now:
   - Every row's verdict on the twin is pinned in selftest.sh (28 rows; Renode's SetSeed 1 makes the read-backs repeat). The review fixes moved none of the 28 from de12431's run.
   - `term`/`holds` are tested from run.sh's own text: a mask, `!=`, `|` (naming the alternative that held), `unread` (holds neither way), and `-`.
   - D2's check reads D2's own line.
   - The unattended exit code is pinned to 1 (2 is `die`).
   - The `write` and `reset` calls are logged, and the zero writes are asserted for a `flash,power` row (P5).
   - **The judge mutant** (confirms and refutes swapped in `judge`): tests/mutants.tsv mutates no bench file, so it was run once. Result: **killed**, by the pinned verdicts alone. 23 of the 28 rows flip (each confirm and refute swap; the five unclears stay), and the self-test exits 1. The other 124 checks pass under the mutant, so before this review nothing in the self-test caught it. Run at about 07:58Z against the twin output of f344cac, with the scratch copy of selftest.sh, in Furnace's en_US.UTF-8: superseded by the C-locale run below (N1).
6. **rows.tsv column 13** now says what the check does: the row's rule first, with later would-refuses printed and not judged.

**The delta review (09:05Z) and its fixes.**
- **N1 (blocker): the pinned check could not pass off Furnace.**
  - The cause: I wrote the pinned line by hand in R1, R10, R13 order. Furnace's en_US.UTF-8 `sort` gave that order, so the check passed here (125 checks). In C order (`R10=` before `R1=`, since `0` sorts before `=`) it never could.
  - Fixed: `LC_ALL=C sort -u`, and the line re-pinned in that order, generated by the same sort.
  - The judge mutant above is re-run against it under `LC_ALL=C`: **killed by the pinned check alone** (126 checks pass, the pin fails, exit 1), with the unmutated self-test at 127 checks, 0 failures, both under `LC_ALL=C` against the twin output of 103496c.
- **P3's and D1's requirements are now tested.** The stand-in takes an override file (ELF, address, value) in place of the twin's read-back.
  - P3 fed STILL_READY 1 is unclear, with "requirement not met".
  - D1 fed LISR 0 and DEST 0 is unclear, not a confirm.
  - One mutant each drops the requirement in rows.tsv: each **killed by its own case alone** (126 pass, 1 fails: "P3 with STILL_READY 1", "D1 with no stream end"), under `LC_ALL=C`, run once (tests/mutants.tsv mutates no bench file).
- **P2 on the twin is unclear as an artifact of the stand-in.** The twin boots p2r once, so step 2's `BOOTS=2` can never hold there. P2's judging terms are not exercised by the pinned list; its gates and call order are (P2's attended run).

**Which P2 values TVI-WO-1314 may cite.** Every P2 step's firmware captures PWR_CR3 before any write (C0, `CR3_AT_BOOT`). CR3 resets only at a power-on (p307), and the firmware left on the board from 2026-12-24 wrote it (supply_vos1) at plug-in. So C0 = 0x46 is a fresh power-on read; 0x42 means CR3 was written earlier.
- **P2 step 1** (the suspect step) counts as power-on evidence only if its C0 reads 0x46. Its "0x06 after 0x02 reads 0x42" can be cited only then: otherwise the read-back may be the plug-in firmware's 0x02, kept.
- **P2 step 2** (after RESET, PORRSTF required 0) is not power-on evidence, nor meant to be. "0x06 written after a system reset reads 0x42" is citable as is: the write is ignored after reset.
- **P2 step 3** (power-only, marker zeroed first, PORRSTF required) is power-on evidence if its requirement held. Its C0 ("0x46 after power-on") and its first write ("0x06 reads 0x42", SCUEN cleared) are citable.
- **P5** (PORRSTF met; not exposed) is citable: 0x03 then 0x02 read 0x42, and ACTVOSRDY stays 1.
- TVI-WO-1314 item 2 holds to this. Bit 6 and ACTVOSRDY rest on P5. SCUEN 0 once written rests on step 3, or on step 1 if its C0 reads 0x46. I have not seen which step read 0x46 (the report gives "0x46 after power-on, 0x42 after RESET"), so item 2 names the step only once the file is relayed.

**The 2026-12-24 P3 and D1 confirms, re-judged:** not done. The lines (P3's STILL_READY, D1's LISR and S0CR) were never relayed to me; I had only the verdicts. Asked for on the bus. Until they come, both confirms stand as recorded, unchecked against fixes 2 and 3.

**Exposure of the rows already run (finding 1).**
- Every P firmware (p2a, p2r, p1, p4, p5) reads RCC_RSR at boot and then clears it. So a skipped power cycle could pass only if PORRSTF was still set from an earlier real power-on when the reset run booted, with no P firmware booting in between.
- **2026-12-24:** no P1, P2 or P5 step ran (all needed a hand), so nothing is exposed.
- **2026-12-25,** in the owner's order (P2, P5, P1, ...):
  - **P5 and P1 step 1** each followed boots of a P firmware (P2's steps; then P5's), which had cleared PORRSTF. Their reset runs could not meet `PORRSTF set`; they met it, so a real power-on happened. Not exposed.
  - **P1 steps 2-10** are power-only, and the old kit already zeroed the marker before them. Not exposed. Their counts also differ step to step (1039-1050 cycles), so they were ten distinct runs.
  - **P2 step 1** was the sitting's first P boot. If the board's last real power-on came after the last boot of a P firmware, its reset run would have found PORRSTF set. **P2 step 1 is suspect.** P2's verdict is unclear, so no verdict changes.
- I have not seen results-2026-12-25.tsv. This rests on the run order SITTING.md gives and the architect's report. To confirm, check the file's order, and that P5's and P1 step 1's `RSR_AT_BOOT` show PORRSTF (they must, since each met its requirement).

**CI time.**
- The self-test boots the twin 40 times: 267 s of Renode on Furnace (loadavg 25-28), plus rebuilding the ELFs.
- On de12431 the step took 6 min 31 s on the runner (07:31:59-07:38:30Z). The whole `enforcing` job took 18 min 2 s, against its 60-minute timeout.
- The review's checks add no boot. They are host-only: a few more run.sh invocations against the stand-in, each paced by the rows' settle times.

## Reduction pass

Reduction pass (diff), done by me rather than a fresh subagent, given the time: +8 net lines in bench.rs, 1 duplicate removed, 4 dead paths removed, 1 protected kept, 1 finding below.
- **Duplicate removed:** two SysTick helpers (`scope::systick`, `soak::systick`) became one, with `wrapped`, `now` and `since` beside it. Two `pins_spi1()` gates became one.
- **Dead paths removed:** four SysTick starts nothing read: the u3/i2/g3/r11/r14 block, d3, and the sscar/sstuck/g1 paths. Earlier, the second CRC-32 table became `crc32 = !crc_step(!0, ..)`.
- **Protected (unlabelled; reported, not removed):** `flash_word`'s PLL setup repeats `soak::sys_pll1`. Merging them would move F2's and F3's sha256s, and those ran on silicon at 19:17Z with results recorded against those hashes. For the owner: merge it once those results are in bench-checks.tsv.
- **Lines:** the net line count rose because each shared helper carries its `cfg` path list. Copies and mechanisms fell.

## Findings for others

- **For tvi1311 / the architect: the kit's sha256s are coupled to `firmware/`.** A byte-changing edit to `firmware/{spi1,rcc,timer,dma,flash}.rs`, or to `supply.rs`, `pins.rs` or `link.x`, moves hashes, and the second PR to merge goes red in `enforcing` until `rows.tsv` is refreshed (`bench/build.sh OUT`, then its `SHA256SUMS`). Posted on the bus at 19:00Z. Ruled 19:19Z: a mismatch stays a failure, and whichever PR merges second refreshes the column.
- **For tvi1311 (the twin):** D2's EN wait never ends on the twin (see Group 1).
- **For the ruling:** R1 and R2's rule column (see Group 2).
- **From memory, not checked against a document:**
  - Silicon setting DMDIS itself in M2M (D2).
  - The Armv7-M fault registers' addresses and the stacked-PC offset (F4, F2, F3).
  - SysTick's registers (R4-R8's feed, and the timer counts of P1 and P3).
  - PWR_CR3's USB33DEN (bit 24) and USB33RDY (bit 26) positions, which the PWR guard's table agrees with.
  - The ADC's wait between ADCAL's end and ADEN (A1; the firmware now pauses there regardless).

## Costs

- Wall time: about 18:15Z-20:00Z for Groups 1-3 and the fixes.
- Each self-test is one container (capped-run, 8 GiB, swap 0). It took 2.5-6 minutes, depending on Furnace's load (loadavg 7-35 during the evening; the self-test prints it).
- One subagent: the adversarial review, about 140k tokens.
