# TVI-WO-1314: the first silicon sitting, into the twin and the ledger, and the second sitting's kit

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` after `TVI-WO-1313`'s #114 merges, named in the kickoff.
**Branch:** `wo/tvi-1314-sitting`.
**Author:** Claude (architect) · **Builder:** `tvi1313`, strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2, and Phase 4's first round trip (roadmap Phase 4: "carry it into a guarded model, and record what the round trip took"). Written 2026-12-25.
**Cadence:** predictions first. Post the table on the bus and go straight on, with no stop unless a flag-and-stop condition hits (architect, 2026-12-25T07:00Z). Then one PR. The `tools/tviburi-release` commits wait for #113 and land before any later source change there.

**Why now.** The first sitting at the Nucleo ran on 2026-12-25, about 01:11Z to 05:51Z (`TVI-WO-1313.FEEDBACK.md`, "The sitting", on #114). It ran 21 rows: 12 confirm, 6 refute, 3 unclear.
- **Every row in `model/bench-checks.tsv` still reads `unrun`** (54 rows on `main` `2a1b1d9`).
- **Three refutes show the twin is wrong:** R2/B7, P1 and P5/P2.
- **Three refutes show the twin is right and only need a ruling recorded:** P4, R12 and F2. But the release refuses any `refutes` (`tools/tviburi-release/src/main.rs:656`; `model/bench-checks.tsv:7`).
- **Three rows came back unclear because of the kit:** P2, G1 and F1. They need a redesign before the next sitting.

**Grounds:**
- `RUL-09` (e) and (f), `RUL-13`, `RUL-15`, `RUL-18` and its amendments, `RUL-19`; invariants 1, 2 and 8;
- `TVI-WO-1313.FEEDBACK.md` on #114 ("The sitting", Group 2, Group 3 and "Findings for others");
- `TVI-WO-1311.FEEDBACK.md` F13 (lines 112-130; the recommendation is at 125-126);
- `TVI-WO-1309.FEEDBACK.md` 1309-F18 and its ruling;
- `TVI-WO-1308.measure.md` §3 (Q5, Q6, Q7) and `TVI-WO-1308.FEEDBACK.md` (Q6).

## The evidence, and who holds it

- **The results file is on t9o777** (user `claude`, `~/bench-kit/results-2026-12-25.tsv`), sha256 `d38c3a358224a272eb97d870fa539c9ac5daa48d5724d45919a10aa1764c1166`.
- **The architect relays its bytes. The builder doesn't fetch it.**
  - The builder commits it as `bench/results/2026-12-25.tsv` and checks its sha256 against the value above. A mismatch is a stop.
  - The three logs under `~/bench-runs/` (`sitting-p1-cycles.log`, `sitting-f1-fault-registers.log`, `sitting-p4-registers.log`) are committed only if the architect relays them. Nothing judged here rests on them. F1's live registers are evidence, not a result.
- **The rows measured before the sitting are in a second file,** `results-2026-12-24.tsv` (the 2026-12-24 unattended runs: Group 1, B1-B5, X1, R10, P3 and D3; 1313 FEEDBACK, the table under "Every unattended row has run").
  - This includes F2 and R10, which (R-d) and (R-e) name, and D2.
  - Its sha256 isn't recorded in the repository. See RULING 5.
  - Until it is ruled and relayed, every row that depends on it stays `unrun`.
- **The PR doesn't wait for the next sitting.**

## The architect's rulings (ruled 2026-12-25)

- **(R-a) Field evidence.** One sitting on one board (NUCLEO-H753ZI, rev V) at room temperature is admissible field evidence, by the precedent at `model/GuardedSTM32H7_RCC.cs:1906`.
  - That row's precedent is "by the architect's ruling, 2026-11-27T00:10Z, on field evidence": ArduPilot flies PLL3 there on silicon.
  - `:1897` (`TVI-WO-1300c` Q1) is a second such precedent.
  - **Each corrected rule cites the results file by sha256 and its row id,** in the rule's citation, beside RM0433's page. For example: `bench/results/2026-12-25.tsv sha256 d38c3a35… row P1`.
- **(R-b) P1's band.** The PWR guard holds `PWR_D3CR.VOSRDY` at 0 for a band after a VOS write, modeled from the measured range plus a stated margin.
  - It is not "at once", and it is not "tens of µs".
  - The band and its margin are written in the rule, with their source.
  - The measured range is 1039-1050 SysTick cycles at 64 MHz (HSI), about 16.2-16.4 µs, 10 of 10 power-ons.
  - **The kit's 1024-cycle refute line is a kit threshold, not a twin fact.** Nothing in the twin uses it.
  - The margin's number is RULING 6.
- **(R-c) R2's reach.** Only the measured mux changes. The other six muxes keep their behaviour, and each gets a new `unrun` bench row for the next sitting. No unmeasured generalisation.
  - **The drafter's reading, for the architect to confirm at kickoff:** "the measured mux" is `RCC_D2CCIP1R.SPI123SEL` (`SpiMux`). The measured switch is from `pll1_q_ck`, which never ran since power-on, to `per_ck` (on HSI, CKPERSEL = 00).
  - The six that keep their behaviour are `CKPERSEL`, `I2C123SEL`, `USART16SEL`, `USART234578SEL`, `RNGSEL` and `ADCSEL` (`GuardedSTM32H7_RCC.cs:155`).
  - `SPI123SEL`'s other targets also keep their behaviour.
- **(R-d) R10.** RM0433 contradicts itself here (the bit text, p384-386, against §8.5.2, p340-342). If silicon follows §8.5.2, `TVI-RCC-OSC`'s `unmodeled` band becomes a `predicted-fault` under `RUL-18`, citing the sitting. If the sitting didn't measure R10 directly, R10 stays `unmodeled` with an `unrun` row. The builder checks which, and says so.
  - **The drafter's check:** the 2026-12-25 sitting did not run R10. R10 refuted on 2026-12-24 at about 20:08Z, kit 6d55870 (`TVI-WO-1311.FEEDBACK.md` F13; 1313 FEEDBACK line 113).
  - **So under (R-d) as written, R10 stays `unmodeled`** unless RULING 5 admits the 2026-12-24 file.
  - If it is admitted, only HSION's case becomes `predicted-fault`, because only HSION was measured. CSION's and HSEON's cases stay `unmodeled` and each gets an `unrun` row (R-c's principle).
- **(R-e) P4, R12 and F2 need no twin change.**
  - Add a verdict, **`refuted, ruled`**, that names the ruling. A refuted-and-ruled row passes the release check. An unruled `refutes` still fails.
  - Each case gets a plant (see Build, item 4).
  - This edits `tools/tviburi-release`, so it waits for #113 to merge and lands before any later source change there.
  - P4's and R12's refutes text already says "the kind stays, with the result recorded". The architect's sentence on F2 is quoted in 1313 FEEDBACK line 111.
- **(R-f) Re-pointed rows ship `unrun`.** They are never re-judged from the old line (the B5 precedent, 1313 FEEDBACK line 123). The old line stays in the committed results file, and the corrected rule cites it.
- **(R-g) The kit's defects are fixed in the kit for the next sitting. Nothing is judged now.**
  - **P2's terms:** see Build, item 5.
  - **G1:** its precondition is made reachable, or the row is restated.
  - **F1:** its row is redesigned so the fault record doesn't depend on the flash wait states under test. Use ITCM code, a RAM vector table, or a debugger read before the power cycle as a kit step.
  - **B5's re-run:** see Build, item 5.
- **(R-h) Also in scope:**
  - **`TVI-RCC-CLOCK`'s USART branch, and its bench row.**
    - The branch is already built (`TVI-WO-1300b`, #47; `GuardedSTM32H7_RCC.cs:84-85`). Roadmap line 105 is stale.
    - Roadmap line 146 gave the row the id R11, but `1300c`'s VCOL row took R11.
    - The row gets a fresh id. R15 is used, and R16 was used and dropped in #110, so the id is R17.
    - Its firmware exists (`firmware/rcc.rs` `usart-lost`). Its TX must be probed on PB6, not PA9: PA9 is USB VBUS on this board (1313 FEEDBACK line 241).
  - **RMVF surviving `machine Reset`:** already on `main`.
    - 1309-F18 was ruled and built in #104 (`GuardedSTM32H7_RCC.cs:1400`; the v0.3.0 notes in `TVI-WO-1309.FEEDBACK.md`).
    - **Nothing to build.** The builder confirms `rcc-rmvf` still passes and says so.
  - **The `MASTER`-drop row, `unrun`.** 1313 FEEDBACK lines 130-135 give four sequences and say they don't settle the rule. Add one row to the SPI guard's rows, with those four sequences as its steps and a fifth that separates them.
    - Its rule column names the twin's current behaviour (MASTER kept), in the style of P1's row.
    - Nothing in the twin changes on it.
  - **U1 (a)-(c) over the VCP.** The host changes its own baud and parity with `stty` (1313 FEEDBACK line 282). It goes into the kit as a Group 3 row. U1 (d) is RULING 3.

## What this is

> **(1) Predictions, then a short measurement, then a stop.**
> - **Commit `spike/1314/PREDICTIONS.md` before you measure.** For each correction below, predict which existing cases change their verdict or their read-back on `main`:
>   - `tests/1300/rcc.sh` and `tests/1308/pwr.sh`;
>   - CI's ArduPilot boots and the `gen-*` cases;
>   - `bench/selftest.sh`'s twin entries.
>   - `rcc.sh`'s `stuck` case is R2's firmware. It expects `TVI-SPI-KERNEL` today (`tests/1300/rcc.sh:137-140`), and it flips.
> - **Commit the results file,** check its sha256, and decode every line you will record. List each one with its row, verdict, kit commit and ELF sha256.
> - **Measure on `main`.** Run each case your table names, plus the three rows' twin runs.
> - **Answer from the results file:**
>   - Did P1's lines capture ACTVOSRDY's count, and was VOSRDY 0 at the first read (`VOSRDY_FIRST`)?
>   - Did any line read `PWR_CSR1` before the first `PWR_CR3` write? P5's kit captures `CSR1` only after its writes (`bench/rows.tsv`, P5).
>   - Which P2 step read which value?
>   - Is B5's `fbc2047` line a fresh run, or the `6d55870` read-back judged again?
> - **Stop** with one table: correction, rule, the cases and boots that change, the consumer-visible effect, and the lines it adds. Name the stage's commits (one per item) within about 2,500 changed lines.
>
> **(2) Build to the stop's ruling, one PR.**
>
> It is NOT:
> - a change to D2's twin (the DMA bundle, RULING 2);
> - a change to any guard but PWR and RCC;
> - an edit to `firmware/` or `model/Refusal.cs`;
> - a release;
> - the next sitting.

## Build

**1. The RCC guard: R2/B7.**
- **The false refusal:** `QueryKernelClock` refuses with "the mux has not switched" when the mux's input differs from its selector (`GuardedSTM32H7_RCC.cs:279-283`).
- **The state behind it is set in `Settle`** (`:1261-1271`). It switches a mux only when both inputs run (`:1266`).
- **On rev V, `SPI123SEL` switched to `per_ck` with `pll1_q_ck` never having run:** SCK on D13 at about 250 kHz, that is 64 MHz / 256 (MBR = 111).
- **The fix:** for `SpiMux` only, a mux whose current input has never run since power-on switches to `per_ck` once `per_ck` runs.
  - "Never ran" is a per-source flag, set the first time `Running` holds. It survives `machine Reset`, which models a system reset (1309-F18's ruling). So a case where the old source ran before a reset still refuses, as it does today. That case is unmeasured.
- **The cases:** `stuck` changes to a pass, and its expectation is corrected. Add:
  - a case where `pll1_q_ck` ran, then stopped, before the `per_ck` write (the old refusal stands);
  - a case for each of the six other muxes, showing its behaviour unchanged.
- **The rows:**
  - **R2 and B7 are re-pointed to the order that still refuses:** the new source off. From reset, `SPI123SEL = 001` (`pll2_p_ck`), with PLL2 and PLL1 never started, then SPI1's start. They ship `unrun` (R-f).
  - The rule's text and its row in `Fields` cite the results file and the row ids R2 and B7 (R-a).
  - **Six new `unrun` rows,** one per other mux, each its own never-ran switch, with a kit step and a twin entry (R-c).

**2. The PWR guard: P1.**
- **The band:** `PWR_D3CR.VOSRDY` reads 0 from a VOS write that changes the scale until the band ends, then 1. The band is in virtual time. Its number and margin come from RULING 6, once ruled.
- **Its reach is the measured transition:** Scale 3 to Scale 1, LDO, sys_ck 64 MHz HSI. Any other VOS change is put to the stop with what the twin would do. Don't generalise it silently.
- **The row texts and the header** (`GuardedSTM32H7_PWR.cs:21-23`, `:768`) drop "at once" and cite the results file and row P1.
- **ACTVOSRDY:** if P1's lines show its count within the kit's 511-cycle confirm line, its "at once" stands and the row says so. If they don't, state it at the stop.
- **The row:** P1 is re-pointed to the band and ships `unrun`. The kit's P1 thresholds become the band's.
- **The cases:**
  - a read of VOSRDY once, at once after the write, gets 0;
  - a poll ends inside the band's end;
  - `ap`, `order` and `gen` still pass.

**3. The PWR guard: P5/P2.**
- **What silicon read:**
  - `PWR_CR3` read 0x42 after 0x03 (P5);
  - 0x42 after 0x06 (P2);
  - 0x46 after power-on;
  - 0x42 after a RESET press.
- **The corrections:**
  - **Bit 6 on rev V reads 1 whatever is written.** The guard serves it as written today (`WriteCr3`, `cr3 = word & Cr3Writable`). Its `Res6` row (`:749`) acknowledges ArduPilot's clear, which silicon does not take. Rev Y is not measured and stays as it is.
  - **`SCUEN` reads 0 after the first lower-byte write,** legal or not, and stays 0 across `machine Reset`.
  - **After the illegal pair (0x03), `ACTVOSRDY` reads 1.** The guard serves `written && !locked` (`:520`), so 0 today.
    - What `ACTVOSRDY` reads before any write was not captured, unless the decode above finds it. If it wasn't captured, the power-on value stays as modeled, with a new `unrun` row.
  - **The refusal stands (`TVI-PWR-SUPPLY`, `predicted-fault`).** Whether silicon locks after the illegal pair is not measured: the 0x02 that followed reads 0x42 either way. So the lock stays as modeled, with a new `unrun` row (item 5).
- **The trap:** the once-only comparison (`low != (cr3 & 0xFF)`) must compare what was first written, not the value now served.
  - If it compares the served value, ArduPilot's second write (0x01000002, after 0x02) refuses.
  - So would 0x06 written again, which silicon ignores and which changes nothing (`RUL-18`, amended 2026-11-23).
  - `pwr.sh`'s `same` and `ap` cases are the guard. Keep them passing.
- **The header** (`:11-17`) and the p308 text change to "ignored, with SCUEN cleared; ACTVOSRDY unchanged" for rev V, citing the results file and rows P5 and P2.
- **The rows:** P5 and P2 are re-pointed and ship `unrun`.

**4. `tools/tviburi-release`, after #113: the verdict `refuted, ruled`.**
- **The form:** `refuted, ruled <YYYY-MM-DD> <work order id> (<ruling id>)`, with the result columns filled as for `confirms`.
- **The reader accepts it only if** the named work order's file in the release's source names that row id under that ruling. A bare `refutes` still fails, as at `main.rs:656` today.
- **The plants:**
  - a bare `refutes` fails;
  - `refuted, ruled` with no ruling named fails;
  - a ruling that does not name the row fails;
  - a good one passes.
- **P4 and R12 are recorded with it,** naming (R-e). So is F2, if RULING 5 is ruled.
- **The header of `bench-checks.tsv`** (lines 6-7) says what the new verdict means.
- **This is a value a reader must handle** (`RUL-09` (e)). It goes in FEEDBACK's notes for the next release. The version is the architect's to choose.

**5. The ledger, and the kit for the next sitting (`bench/`, after #114).**
- **Record every sitting result** in `bench-checks.tsv` from the committed file:
  - each row that confirmed (R1, B6, R4-R8, U3, I2, R11, R14, G3), with its probe-point substitution in the read-back (U3 at Zio D1 = PB6; G3's PA8 by a jumper);
  - P4 and R12 as `refuted, ruled`.
  - Rows re-pointed here stay `unrun`.
  - The unclear rows (P2, G1, F1) stay `unrun`. Their lines stay in the file.
- **A pin check** in `bench/selftest.sh`:
  - the committed results file's sha256 equals its pin;
  - every run row's five result columns equal a line of a pinned results file.
  - The plant: one byte changed in a recorded read-back fails it.
- **The kit's fixes (R-g):**
  - **P2:** judge the supply bits (`&0x07`), and make the second write differ in a bit the read-back can show.
    - On this board, with SCUEN cleared after any first write, LDOEN/BYPASS may be the only bits that can show it.
    - Don't use BYPASS = 1 on an LDO-supplied Nucleo unless UM2407 shows that it's safe (from memory: it may cut the core supply).
    - If no safe bit shows a taken write, restate the row to say so.
  - **The new P5 lock row:** the same constraint applies.
  - **G1:** either route MOSI on its AF while PA5 sits on AF6, so EOT can be met with SCK unrouted, or make the stall itself the datum (EOT 0 with CTSIZE unchanged). Say which, and why.
  - **F1:** as (R-g).
  - **B5:** re-run, unless the decode shows the `fbc2047` line was a fresh run. If it was, B5 is recorded, but only once the 2026-12-24 file is admitted.
- **New kit rows, each with a twin self-test entry:**
  - the six mux rows;
  - R17 (the USART branch);
  - the MASTER-drop row;
  - U1 (a)-(c);
  - the new PWR rows;
  - and, if R10 changes, CSION's and HSEON's rows.
- **The kit's twin self-test passes.**

## Acceptance (the exit gate)

- **Each refuted rule is ruled again and built:**
  - R2/B7, P1 and P5/P2 corrected;
  - P4, R12 (and F2, if admitted) recorded as `refuted, ruled`;
  - R10 as (R-d) decides.
- **Every sitting result is recorded,** and `bench/results/2026-12-25.tsv` (sha256 above) is committed and pinned.
- **The release check passes** on the branch, with the new verdict and its four plants.
- **The next sitting's kit passes its twin self-test.**
- **Each new guard and check has its killed mutant,** killed by the check it names (1312's F24):
  - the never-ran flag;
  - the band;
  - bit 6;
  - SCUEN;
  - ACTVOSRDY after the pair;
  - the once-only comparison;
  - the reader's `refuted, ruled`;
  - the pin check;
  - R10's kind, if built.
- **`docs/work-orders/TVI-WO-1314.FEEDBACK.md`:**
  - every prediction scored;
  - each result's line cited;
  - each correction's consumer-visible effect (for example, the generated `per_ck` boards' order no longer refuses);
  - what was deferred, and where.
- **The full CI is green.**

## Fences

- **Fence:**
  - `model/GuardedSTM32H7_PWR.cs`, `model/GuardedSTM32H7_RCC.cs` and their restates (`model/stm32h7-pwr-restate.*`, `model/stm32h7-rcc-restate.*`);
  - `tests/1300/rcc.sh`, `tests/1308/pwr.sh`;
  - in `model/bench-checks.tsv`: the existing rows' result columns, the re-pointed rows, the header's verdict lines, and the new rows this order names, appended;
  - `tools/tviburi-release`'s bench reader, after #113;
  - `bench/`, after #114;
  - `spike/1314/`;
  - `docs/work-orders/TVI-WO-1314*`.
- **Hot files:**
  - **`tests/mutants.tsv`:** append only, ids prefixed `BS`.
  - **New spike cases** go in their own sub-suite file, `tests/1314/sitting.sh`, plus one `SITTING_CASES` line in `tests/spike.sh`.
  - No `ci.yml` edit. No `model/Refusal.cs` edit.
- **Not:**
  - `firmware/` (tvi1311);
  - every other guard;
  - the DMA guard and D2 (tvi1311, after #117);
  - `tests/spike.sh`'s harness (tvi1312, after #113);
  - the steering documents, `README.md` and `docs/reviews/`.
- **The kit's ELF hashes are coupled to `firmware/`** (1313 FEEDBACK line 320). Whichever PR merges second refreshes `rows.tsv`'s sha256 column (ruled 2026-12-24T19:19Z).

## Flag-and-stop conditions

- After (1), always.
- The relayed results file's sha256 is not `d38c3a35…1164`.
- A line in the results file doesn't say what 1313 FEEDBACK reports for its row.
- A correction would change a case or boot that your table didn't predict.
- Bit 6's or SCUEN's fix makes ArduPilot's or a `gen-*` boot refuse, or changes what it reads.
- A change outside the fence, or a `firmware/` change a kit row would need.

## Where it runs

- **Furnace:** `~/bin/capped-run`, `nice 10`, one container at a time, and none started below a 16 GiB floor (`docs/process.md` §9).
- **The bus:** `~/.cache/aet-bus/tvi1313.md`, with notes to `architect.md`. Read the architect's notes; don't only watch GitHub (`docs/process.md` §10).
- **Push:** mint, `0600`, `gh-write`, revoke. One PR, left unmerged. The builder never merges.
- **Beside it:**
  - tvi1300d (`TVI-WO-1310d`);
  - tvi1311 (the DMA and DShot bundle, after #117);
  - tvi1312 (the invariant-proofs bundle, after #113);
  - Aethelgard's and Farfield's builders.
- **The owner's direction** (Scotty, 2026-12-25): more builders, and larger per-builder chunks ending in one PR. Quality is not traded: the adversarial pass, the reduction pass, mutants, CI.

## The architect's rulings on the open items (architect, 2026-12-25T07:00Z)

Each paragraph below was the drafter's proposal. **All six are accepted as written and bind the builder,** with one condition on RULING 5, given in it.

**RULING 1: R1/R2's rule column** (1313 FEEDBACK lines 205, 223 and 254).
- **The facts:** for R1's and R2's firmware, the twin's first would-refuse is `TVI-SPI-KERNEL`, not `TVI-RCC-KERNEL`. `TVI-RCC-KERNEL` is reached only from the monitor, for a peripheral with no guard (`GuardedSTM32H7_RCC.cs:91-92`, `:97-99`).
- **Options:**
  - (a) Keep `TVI-RCC-KERNEL` in R1's and R2's rule column. Make `rows.tsv`'s `refuses:TVI-SPI-KERNEL` a declared, checked expectation, no longer a FLAG.
  - (b) Re-point the column to `TVI-SPI-KERNEL`.
- **Ruled: (a).** Both rules answer from one query (`QueryKernelClock`), so silicon's answer is the same for both. R1 and R2 are `TVI-RCC-KERNEL`'s only rows, and a `PredictedFaults` rule with no row stops the release. (b) would therefore need new rows for a monitor-only path.

**RULING 2: D2's twin.**
- **The facts:**
  - The twin completes the memory-to-memory transfer at the EN write and never clears EN.
  - Silicon clears EN at the end of the transfer (1313 FEEDBACK lines 59-62). D2 confirmed on silicon on 2026-12-24.
- **Ruled:** it belongs to the DMA bundle (tvi1311, after #117), not to this work order. That bundle models EN cleared at an M2M transfer's end, citing RM0433 §15.5.5 p665 (to verify) and D2's line.
- Until then, `rows.tsv` keeps `refuses:TVI-DMA-DONE,unfinished`.
- D2's row records `confirms` once the 2026-12-24 file is admitted.

**RULING 3: U1.**
- **Ruled:** U1 keeps (a)-(c), built here over the VCP.
- **(d) (`RXINV`) moves to a new row, U5, `unrun`.** Its procedure is a loopback between two of the board's own USARTs, with one jumper wire and `TXINV = 1` on the sender.
- The sender's inversion is proven first by the scope (the idle line reads low). That way, two ignored inversion bits can't pass as a confirm.
- No new equipment.

**RULING 4: U2.**
- **Ruled:** U2 stays `unrun` and is not built here. It needs TX and RX captured with their baud and framing (1313 FEEDBACK line 281).
- Whether to buy a logic analyser is the owner's decision. The architect puts it to Scotty with the two-channel scope as the alternative, but only if the scope's single-shot memory is shown to hold a 115200 frame (from memory, not checked).

**RULING 5: the 2026-12-24 results file.**
- **Ruled:** admit `results-2026-12-24.tsv` under (R-a) on the same terms as the 2026-12-25 file. The architect relays it with its sha256, written into this order, and it is committed as `bench/results/2026-12-24.tsv`.
- **That records:** Group 1's confirms; B1-B5, X1, P3 and D3; F2 as `refuted, ruled`; D2's confirm; and R10 under (R-d).
- **Excluded:** 1313 FEEDBACK line 102 says B4's and B5's 242c7b3 confirms must not be recorded. Only their later lines count.
- **The condition:** the architect relays the file's bytes and sha256 on the bus before you commit it. If they haven't arrived by the time you open the PR, those rows stay `unrun` and R10 stays `unmodeled`, and the file is a follow-up. Don't wait for it.

**RULING 6: P1's margin.**
- **The measured maximum:** 1050 cycles, 16.41 µs.
- **Ruled:** hold VOSRDY at 0 for **20.5 µs** after the VOS write, then 1. That is the measured maximum plus a stated **25 % margin.**
  - The margin is stated, not derived. It covers the HSI's frequency tolerance (DS12117's figure is not checked) and the fact of one part at one temperature.
- **Why the upper edge, not the lower:** a twin that reads "not ready" longer than silicon only delays a firmware that polls. A twin that reads "ready" sooner would pass a firmware that reads once and that silicon would fail (invariant 1's direction).
- **The cost:** a firmware that waits a fixed 12-20 µs and reads once sees 0 where silicon might give 1. The rule's text names this as a limit.
