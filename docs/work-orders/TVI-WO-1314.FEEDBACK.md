# TVI-WO-1314 FEEDBACK: the 2026-12-25 sitting into the twin

Branch `wo/tvi-1314-sitting`, base `main` 3cb8a1f8. Items 1-4 in full, and item 5's part that the 11:10Z ruling kept in this
PR. Everything else in item 5 goes to TVI-WO-1314b (the section at the end).

## What this PR carries

- **Item 1 (R-c), SPI123SEL's never-ran switch.** On revision V, with the PWR guard present, the mux leaves a `pll1_q_ck` that
  has never run since power-on for `per_ck` on `hsi_ker_ck` once `per_ck` runs. `pll1qRan` is kept across `machine Reset`, and
  the what-if never sets it. Every other mux, input and target keeps p371-372's rule. The adversarial pass narrowed it to
  `hsi_ker_ck`, the measured source (below). Each of `NeverRanSwitch`'s terms now has a case that kills its mutant (review
  2026-12-26T20:45Z). rcc `nrsfrom` covers the input: SPI123SEL leaves a never-run `pll1_q_ck` for `per_ck`, moves to a running
  `pll2_p_ck`, PLL2 stops, then 100 again, and the mux stays on `pll2_p_ck` (BS26). rcc `nrsto` covers the target: with
  `pll1_q_ck` never run and PLL2 running, 001 leaves the mux on `pll1_q_ck` (BS27).
- **Item 2 (P5/P2), the rev V CR3 read-back.** Bit 6 reads 1; SCUEN reads 0 once the lower byte is written; ACTVOSRDY reads 1
  after the illegal pair. The guard judges the bytes as written. The 10:22Z ruling (2026-12-25) adds `Shown`
  (`model/GuardedSTM32H7_PWR.cs:585-588`). The ruling: "On rev V, a write whose lower byte equals the read-back's lower byte
  counts as unchanged. Compare against `ReadBack(Cr3Offset)` as well as the stored value, in one helper used by the once-only
  test and the locked test. Writing back what silicon shows is not a new supply configuration (RM0433 p308: bit 6 reads 1,
  SCUEN 0)." And: "Still refused: a byte that is neither the first-written nor the read-back one (P2's case)."
- **Item 3 (P1), the VOSRDY band.** After a Scale 3 to Scale 1 write, with the LDO on and sys_ck on the 64 MHz HSI, VOSRDY
  reads 0 and the old scale stays in force for 20.5 µs of virtual time (RULING 6). The 08:40Z fence widening (2026-12-25, ruled
  (a)): "`firmware/flash.rs` `vos1()`: add the VOSRDY poll after the VOS write and before any clock raise. Cite RM0433's page
  for the VOSRDY wait (the same page the band rule cites)." The ruling also says: "This is a firmware defect the twin found."
  The poll is at `firmware/flash.rs:91-92`. Also widened: the 21 µs wait in `tests/1309/scale1.resc` (which `supply.resc` includes; `supply.resc`
  itself is unchanged), and case 34 re-pointed.
- **Item 4, `refuted, ruled`.** The release reader takes the verdict when `model/bench-rulings.tsv` holds exactly one ruling
  for the row, with a date and the closed disposition set (`kind-stays`). A ruling for a row that is not `refuted, ruled` is
  refused. `bench-rulings.tsv` is a release source (MANIFEST `source` line).
- **Item 5, this PR's part (11:10Z):**
  - R1 and R2 as `ruled:TVI-SPI-KERNEL@2` (RULING 1's form: checked, not flagged);
  - R2 and B7 re-pointed to `bench-s001` (SPI123SEL = 001, `pll2_p_ck`, PLL2 never started), with case 34 and the conditions
    tuple;
  - P1, P2 and P5 re-pointed, and P2 restated: it cannot confirm;
  - **P6, the lock row (ruled 11:45Z to stay here, as R-g's P5 lock row):** CR3 = 0x01000002 after 0x03, `bench-p6`. It sets
    USB33DEN, a safe bit, and reads it back. Listed beside P2's restatement;
  - the `rows.tsv` sha refresh (only `bench-p6` and `bench-s001` are new; every other ELF's sha is unchanged);
  - the results pin check and its plants;
  - the twin verdicts re-pinned;
  - **the results file and the ledger (06:20Z, 2026-12-26).** `bench/results/2026-12-25.tsv` is committed as relayed: 13,322
    bytes, sha256 `d38c3a358224a272eb97d870fa539c9ac5daa48d5724d45919a10aa1764c1166`, pinned in `bench/selftest.sh`. Each run
    row's result columns in `bench-checks.tsv` are its line, verdict as written:
    - confirms: R1, B6, R4-R8, U3, I2, R11, R14 and G3. U3's read-back ends `; TX probed at Zio D1 = PB6 (CN12 has no header
      pins fitted)`, and G3's `; PA8 reached by a jumper in the CN12 pin 23 hole` (1313 FEEDBACK lines 220-221);
    - `refuted, ruled`: P4 and R12, each with its row in `model/bench-rulings.tsv` (below);
    - `unrun`: the re-pointed rows (R2, B7, P1, P2, P5), the unclear ones (P2, G1, F1), and every row the sitting did not run.
      Their lines stay in the file. Every firmware sha256 in the file equals `rows.tsv`'s;
  - **the pin check moved to `bench/pincheck.sh`,** so a spike case can run it. `bench/selftest.sh` runs it on the committed
    tree, and its plants are now on a copy of the committed file (R14's read-back, the file's bytes, an unpinned file). The
    new case `sitting pinned` runs it on the committed tree and on one byte changed in R14's read-back (mutant BS25);
  - **the plants that used R1, R12 and R14 as empty rows moved,** since those rows now hold results: sitting's `ruled-r1r12`
    and `ruled-r12r1` became `ruled-b1b2` and `ruled-b2b1`. `ruled-pair` gives R1 its ruling beside the committed P4 and R12,
    so R1's ruling must still not count for R12, whose id it begins. gate7's fast mutants caught a first version on B1 and B2,
    which has no such prefix: BS15-wholeField went ALIVE. Spike's `adv-bench` anchors on R15 (`(HSION)`) instead of R14
    (`(MCO2)`).
- **The twin's log race (ruled 21:30Z, the fence widened to `bench/twin.sh` and the self-test plant).** A defect in my
  TVI-WO-1313 kit (#114). The twin's script switched `logFile` from `run-log.txt` to `read-log.txt` right after `RunFor`.
  Renode logs asynchronously, so records still queued at the switch went to the second file, and the judge reads rules only
  from the first. The self-test on 5ded88e (20:44Z, load 12) failed F2 step 1, `the twin's would-refuses are '-'`.
  - F2-1's two TVI-FLASH-PROG would-refuses were in `read-log.txt` and `renode.out`. Its `run-log.txt` stopped at
    "Machine started": 39 lines, against 58 in every earlier run.
  - The same run lost a last line from three more rows: D2 its TVI-DMA-DONE would-refuse (D2 is unclear either way), F5
    "Machine paused", R2 "Including script".
  - Timing-dependent. The self-test passed on the same head at 21:22Z and on main's CI, so CI's self-test could flake the
    same way.
  - The fix (b350098): one `logFile` for the whole run. The monitor logs `R-<name>` before each read and `TVIBURI-END` after
    them. The log is split at the first such marker, and the end marker must be in it. The logger keeps the order of its
    records, and `RunFor` returns before the next command, so a record made while the firmware ran comes before the marker.
  - The plant (`bench/selftest.sh`): a copy of `twin.sh` logs a would-refuse after `RunFor`, before the reads, and F3, a
    passes row, must name it. On the host, the old `twin.sh` reads F3 as `-` (the plant fails) and the new one as
    `TVI-LATE` (it passes).

## The predictions, scored (spike/1314/PREDICTIONS.md, committed 549a589 before any measurement)

Measured on the branch, one container at a time. Main's baseline first, all green: rcc 10, pwr 43, flash 39, usart 4, spike
conditions 5.

**§1, item 1. Every "changes" hit:**
- `stuck` became a pass (SPI1 runs on per_ck, the marker follows).
- `gen-s03`, both checks: a pass, with SPI1 and SPI2 running on per_ck. My doubt, whether `pll1_q_ck` ran earlier and stopped,
  did not arise.
- `kernelq` was re-pointed to 001 and keeps two records.
- R2/B7's twin entries became passes on `bench-sstuck`, and refuse again on `bench-s001`.

**§1, item 1. "Unchanged":** all held in the 9fdbb3b run (rcc 15/15, flash 39, usart 4, spike 5), and again in the full suites
below.
- Case 34 still refuses SPI123SEL = 100, since PLL1 ran first, and `spike.sh`'s `bench` check would have failed as predicted.
  Ruled 08:40Z: case 34 re-pointed to 001, with its conditions tuple.
- `tests/1300/boots.tsv`'s per_ck boards were not run: that suite is not in CI and has no PWR guard. The prediction is
  unscored.
- `I2S_CKIN`'s `refuses:TVI-RCC-FIELD`: confirmed by the ruling. It is not built here (1314b).

**§2, item 3. "Changes" hit, broader than I listed:**
- On 603021c, before the repairs:
  - flash had 13 FAILs: the `vos1()` paths, as predicted;
  - usart had 2 (lines 482 and 484 of the three I named; 506 raises no clock past Scale 3);
  - spike conditions had 4 and rcc 4 or more. These were the plants' other clock raises, which I had said "the branch run
    lists".
  - All of them were TVI-RCC-VOS at a clock raised before VOSRDY.
- After the 08:40Z repairs, every suite is green.

**§2, item 3. Misses:**
- **rcc `ackonce` and `hsesw`** (not predicted). The plant's 21 µs wait runs the emulation, so it starts the machine in
  plant-only cases. ackonce's end records then name their live links, and the flash guard (which subscribes to the RCC only at
  start) judged hsesw's SW = HSE. Restated as the started state (ruled 10:00Z). The backlog row is below.
- **"Kit P1 twin entry: unchanged; its read-backs are not judged on the twin."** The twin column (`passes`) is unchanged, but
  the self-test's pinned verdicts do judge the twin's read-backs. P1's pinned verdict moved from confirms to unclear: the twin
  reads VOS = 0x522 (1314 cycles, the band plus bench-p1's poll), two cycles past the 1312-cycle confirm. That is correct for a
  twin that models the band. The thresholds are now tested on fed values (below).
- The rest of §2's "Unchanged" held: `vos()` paths, `supply_vos1()` (no verdict moved by the 20.5 µs shift), `gen`, `byte`,
  `norcc`, `locked`, `vosearly`, `reset`, the `ledger` phrase and the 69 rows.
- ArduPilot is unchanged in rcc `ardupilot`. `ci-enforcing.sh`'s HSI and HSE boots are in the gate below.

**§3, item 2:**
- All nine predicted read-backs, as predicted (c629f9a, pwr 45/45). Every "unchanged" case held.
- PW01, PW09 and PW16 kept their anchors.
- **Miss: P3's twin entry** (`passes` became a TVI-PWR-SUPPLY would-refuse). bench-p3 sets USB33DEN by read-modify-write, and
  the rev V read-back gave the write a lower byte of 0x42. Flagged at 10:08Z and fixed by the 10:22Z ruling (`Shown`).
- **Miss: P5's verdict**, which went from confirms to refutes. That is the correction itself: the twin now reads what silicon
  read. P5 is re-pointed, and confirms again.
- **The predictions' ArduPilot claim** ("plain stores"): verified in the pinned image. ChibiOS
  `os/hal/ports/STM32/STM32H7xx/hal_lld.c:106` and `:112` store the lower byte 0x02 both times, with no `|=`. So the RMW
  refusal never reached ArduPilot (condition 4 of item 2's flag is not met).

**§4, item 4:** no case changed, since no row is `refutes`; the release hash changes (a new source). Both hit.

**§5, the ledger and the kit.** Most of the new rows went to 1314b (11:10Z). The bench check's B9 change went with B9, and
`usart.sh:302` with U6. P6 is §5's "lock after the pair", built rather than `unrun`. Miss: the conditions tuple in
`tests/spike.sh` had to follow case 34. Your 11:10Z list carries it.

**The questions that need the results file:** the 12-25 file arrived on 2026-12-26 at 06:20Z. Its verdicts are the ones the
WO names: line 193's twelve confirms, P4 and R12 refuted (line 185), and P2, G1 and F1 unclear (line 196). So no prediction
moves. The ACTVOSRDY questions are decoded below.

## The evidence, as it stands

- **Item 2 (10:22Z):** the twin refuses the read-modify-write without `Shown`. The 12-24 P3 line, with its USB33RDY read, was
  never relayed. So the fix rests on RM0433 (Rev 9 §6.8.4 p308: a write that leaves the supply configuration as it reads is not
  a second configuration), not on a silicon measurement. Still refused: a lower byte that is neither the first-written nor the
  read-back one, which is P2.
- **`vos1()`:** the committed firmware raised the clock before VOSRDY. No silicon ELF took that path: of the kit's ELFs, only
  `flash-lockedcr` is built from `firmware/flash.rs`, and it never calls `vos1()`.
- **The results file** (06:20Z, 2026-12-26): committed and pinned (What this PR carries, item 5). The pin check passes on the
  committed tree, and its plants are on the committed file.
  - WO line 274 gave `…1164`; line 24 and the bus give `…1166`. Ruled 12:20Z: …1166. #126 corrected line 274.
  - **ACTVOSRDY's count is shown:** P1's ten runs each record `ACT=0x0000002B`, 43 cycles at 64 MHz, within the kit's 511-cycle
    confirm line. So its "at once" stands (WO line 138), as P1's row says.
  - **ACTVOSRDY's power-on value is not captured:** no run reads PWR_CSR1 before a write (P1 reads it after CR3 = 0x02; P2 and
    P5 after their writes). It stays as modeled, and its row is 1314b's (WO line 157).
- **The 12-24 file is not admitted in this PR** (06:20Z). RULING 5 stays conditional and goes to TVI-WO-1314b, with the file's
  sha256 `c1ce8239…ae5f`. So F2 stays `unrun`.
- **The rulings, quoted:**
  - **(R-e) P4 and R12:** "Architect, 2026-12-26T06:20Z: P4 and R12 are `refuted, ruled`, disposition `kind-stays`. The rule
    and its kind stand, and the result is recorded (TVI-WO-1314 (R-e))." Their two `model/bench-rulings.tsv` rows carry it.
  - **(R-d) R10:** the 12-25 sitting did not run R10, and the 12-24 file is not admitted here. So `TVI-RCC-OSC` is unchanged
    (`unmodeled`), and R10 stays `unrun`.
  - **(R-h) RMVF surviving `machine Reset`:** already on `main` (#104), and `rcc-rmvf` still passes. CI on 7a914c9 (run
    51902267705): shard 1, `ok   rmvf: …` then `RAN rcc-rmvf`; S6b-18-rccRmvf, S6b-19-rccRmvfCover, S6b-20-rccRmvfTrack and
    S7-10-rmvfReset each `killed … by: rcc-rmvf` (shards 4, 5, 7 and 3).

## Consumer effects

- **Relaxed:** a board whose SPI123SEL leaves a never-run `pll1_q_ck` for `per_ck` on `hsi_ker_ck` (rev V, PWR guard) now
  passes. That covers sentinel-03 and the generated per_ck boards (Aethelgard `gen-s03`). With no PWR guard, on rev Y, or with
  per_ck on CSI or HSE, the old refusal stands.
- **Stricter:** firmware that raises the clock within 20.5 µs of a Scale 3 to Scale 1 write, without polling VOSRDY, now
  refuses TVI-RCC-VOS (predicted-fault). ArduPilot polls, and is unaffected.
- **Read-backs:** on rev V, CR3 reads bit 6 as 1 and SCUEN as 0, and CSR1 reads ACTVOSRDY 1 after the illegal pair. Firmware
  that compares CR3 with what it wrote will see that, as on silicon.
- **Release note, RUL-09 (e):**
  - a consumer must change: firmware without the VOSRDY poll now refuses. So the next release bumps the minor, v0.3.0 to
    v0.4.0.
  - The ledger gains the verdict `refuted, ruled` and the source `model/bench-rulings.tsv`. The MANIFEST gains one `source` line.

## Gates

The full gate ran on c15f7c6, one container at a time under Tviburi's suite lock, 12:00-15:41Z, load 13-26 (CI's jobs as
written):
- `tests/ci/route.sh origin/main`: `inventory: 699 tracked files, 130 documentation, 0 failures`, class=code, budget=yes.
- `tests/ci/shard.sh 1 1`: 1599 of 1599 recorded. 994 mutants killed, 1 ALIVE; 2 case FAILs (fixes below).
- `tests/1201/test-budget.sh origin/main`: ALL PASS.
- `tests/1301/ci-memory.sh origin/main HEAD`: medians −0.8 MiB, but `pinned` FAILed. **Main's** boot 4 ended without its
  background-GC-off line, and main's boots 3 and 5 fell outside their window. That is main-side load noise (1310-F7), not this
  change: the rerun below passed.
- Enforcing: build-release `sha256:4e168afbe54fb6b5e9169eaea98a689cc029e556574c15d3cf4ed6173d7f9d44`, then
  `ci-enforcing.sh`: ENFORCING PASS (HSI, HSE, the planted refusal in three guards).
- `bench/selftest.sh`: 136 ok, 0 failures, including the 29 pinned twin verdicts.

The gate found three regressions of mine, fixed in efe029e:
1. **rcc `ledger`** pins each RCC bench row's (rule, bit). R2's bit is now `SPI123SEL = 001`. My full rcc run had been on the
   band head, before the kit re-point.
2. **spike `mutverdict`'s `silent` plant** inserts its case before `CASES="second `, and pwr.sh's new cases had gone in front
   of `second`. `second` is first again.
3. **PW21-vos00 (VOS 00 read as Scale 1) went ALIVE: the band masked it.** Under the mutant, VOS 00 from Scale 3 starts a
   band, which holds Scale 3 through flashvos3's clock raise, so the refusal is unchanged. `flashvos3` now also reads D3CR at
   once after VOS 00 from Scale 3 (0x2000, no band). That check kills PW21 (its log's first FAIL). As in 1311's C23/C30, a new
   behaviour stranded an old mutant, and the case changed, not the row.

Rerun on efe029e, 15:46-15:51Z, load 14-18: rcc-ledger, pwr-flashvos3, pwr-second and mutverdict: ALL PASS. PW21 killed by
pwr-flashvos3. ci-memory: PASS, medians +0.8 MiB.

Main moved four times before the push. Each time I merged and ran the gate again. Every merge's conflicts were appends
(tests/mutants.tsv, model/bench-checks.tsv), resolved as main's lines then this branch's. Each changed file's delta against
main equals this branch's, and every mutant row is anchored once.
- **de0ece7**, after b3b452e (#123). Gate3, 15:55-20:03Z, load 10.5-18.6: route 707/131/0 failures; shard 1 of 1, ALL
  MUTANTS KILLED, 1618 of 1618 recorded; test-budget ALL PASS; ci-memory PASS (−0.1 MiB); ENFORCING PASS
  (sha256:4e168afb…9d44); selftest 0 failures.
- **5ded88e**, after 5e4ae0e (#124-#127, image pin 7db85923). Gate4: route 715/134/0 and 164 suite cases (harness, dshot, rcc,
  pwr, sitting, mutverdict) passed. The selftest then failed F2 on the twin's log race (What this PR carries, last item).
  Fixed in b350098 (ruled 21:30Z).
- **d5775f5**, after f6fd92f (#122). Gate5 on b62153c: route 726/135/0; selftest 0 failures with the late-record plant;
  the 68 1315 and BS mutants ALL KILLED. Stopped in its shard at 23:18Z, when main's pin moved again.
- **1fcdd68**, after 269365b (#128, image pin 8fa6db49; #129). Gate6, 23:32Z-04:04Z, load 8.5-19.7, green:
  - route 729/136/0 failures;
  - the selftest (with the late-record plant), then the 68 fast mutants;
  - shard 1 of 1: cases exit 0, ALL MUTANTS KILLED, 1685 of 1685 recorded;
  - test-budget ALL PASS;
  - ci-memory PASS (+0.8 MiB);
  - ENFORCING PASS (release sha256:6fd9ee9dcc50a86842063fa781665c8defbe8e1bb2ce0662281f07a67dd29731);
  - selftest 0 failures, the plant ok.
- **The 06:20Z review round** (2026-12-26: the results file, the ledger, BS25), then **7fae9fb** after 004066d (#131, #132).
  - Gate7 on 7fae9fb, 15:03-15:15Z: route, the sitting cases plus `adv-bench` and `mutverdict`, and the selftest passed. Of
    the 25 BS mutants, 24 were killed and BS15 was ALIVE (What this PR carries, item 5). Fixed in 8361df1.
  - **Gate8 on 8361df1, 15:16-19:18Z, load 7.8-19.9:**
    - route 731/136/0 failures;
    - the fast pass (the sitting cases plus `adv-bench` and `mutverdict`; the selftest; BS01-25 ALL KILLED);
    - shard 1 of 1: ALL MUTANTS KILLED, 1687 of 1687 recorded, but cases exit 1 on one case, `timer-registrations` (below);
    - test-budget ALL PASS;
    - ci-memory PASS (+3.0 MiB);
    - ENFORCING PASS (release sha256:a79e7146641f094af4401d5b14c2a46e9d5de5842148d032e5dc1f825537e74a);
    - selftest 0 failures.
  - **`timer-registrations` is main's flake (roadmap: "cause unknown"), and this is its cause.** The case's own files passed
    (renode-exit=0, CHECK PASS, all three console lines). The check pipes `console registrations` into `grep -q` under
    `set -o pipefail`. When `grep -q` exits at its first match, `monitor-output`'s `tr | sed` can still be writing, takes SIGPIPE
    and exits 141, and pipefail fails the check. On this run's own console file (12,991 bytes), the pipeline exited 141 in 16 of
    200 tries. regdiag's lines never reach the shard log, because `t_sub` keeps only a suite's ok and FAIL lines. Rerun on 8361df1,
    19:29Z: `timer-registrations` passes. This PR does not touch `tests/1302` or the timer guard. A fix (`grep -q` reading a
    variable, not a pipe, wherever pipefail is set) is a main row, not this WO's.
- **The review round (2026-12-26T20:45Z), gate9 on 7bf64d7, 20:24-20:36Z, load 6.2-16.1:**
  - route 732/137/0 failures;
  - every rcc case through spike (94, `nrsfrom` and `nrsto` included): ALL PASS;
  - BS01-27: ALL MUTANTS KILLED (BS26 by `rcc-nrsfrom`, BS27 by `rcc-nrsto`).
  - Only `tests/1300/rcc.sh`, `tests/mutants.tsv` and this file changed since gate8.
- **64fbc9b, after 4fe8f68 (#135).** `tests/mutants.tsv` is main's file with the branch's rows appended (1071 rows, each
  anchored once). Gate10, 20:43-20:48Z, load 14.0-17.5:
  - route 738/138/0 failures;
  - `mutverdict`, `budgetrow` (#135's spike change), `rcc-nrsfrom` and `rcc-nrsto`: ALL PASS;
  - BS01-27 and 1317-01..07: ALL MUTANTS KILLED (34).

Before the gate, on 0e1d2f8-ec98582:
- the adversarial pass's cases (21 checks) pass;
- these 17 mutants are killed, each by its named check: BS01-03, BS14-18, BS21-24, and S7-06/08/16/17/18.
- BS25 (bench/pincheck.sh's read-back compare made `True`): `sitting pinned` passes and `pinned-plant` fails, on the host
  (before the 92ea53f commit, on the same tree).
Earlier, the pin check's three hand mutants were each killed by its plant on the host (sha, read-back, unpinned).

## Adversarial pass (a fresh Opus, read-only, on origin/main..222a3c4)

Each finding taken has a test or a mutant:
1. **Item 1 relaxed an unmeasured path.** The switch fired for per_ck on any running source; R-c measured per_ck on
   hsi_ker_ck. Narrowed, with the new rcc case `percsi` (CSI, CKPERSEL = 01) and mutant BS21. Item 1's fix bullet does not name
   CKPERSEL; the architect confirmed the narrowing at 12:20Z.
2. **P1 could not refute "no band".** A first read of VOSRDY 1 was unclear. It now refutes (rows.tsv steps 1-10, and
   bench-checks.tsv). The thresholds are judged on fed values at no boots (`bench/selftest.sh`): 0x520 confirms, 0x521 meets
   neither, and 0x600, VOSRDY 1 at once and ACTVOSRDY at 1024 refute. The check fails with the new term removed (run on the
   host).
3. **The band's reach and epoch had no mutant.** New case `pwr bandreach`: Scale 3 to 2 and Scale 2 to 1 give no band, and a
   band cut short by a Reset and restarted is not ended by the first band's end. Mutants BS22-BS24.
4. **The refusal texts said `ACTVOSRDY = 0` where rev V reads 1** (TVI-PWR-VOS, TVI-RCC-VOS, the LDOEN Fields text). They now
   say the guard's ACTVOSRDY is 0 and that CSR1 reads 1 on rev V. No check matched those texts.
5. **`exit 1` inside rcc `othermux`'s eval'd check** would have ended rcc.sh with no verdict. It now reports a miss.
6. **My regression, found while checking the passes' edits:** item 4's rewrite of the release reader's verdict match had left
   S7-06, 08, 16, 17 and 18 with no anchor, which would have been STALE in CI. The match keeps main's text now (`let run =
   is_date;` keeps `run(date)`). BS14 and BS18, rows this PR added, are re-anchored. The all-rows anchor check (995 rows, each
   anchor exactly once, six columns) is clean, and those ten mutants are rerun in the gate.
7. **Not taken:**
   - case 34's conditions tuple (finding 7) is in the 11:10Z list;
   - a mutant on `m.Def == SpiMux` would be equivalent: no other modelled mux has both `pll1_q_ck` and `per_ck`;
   - `ruled:` tied to a ruling record is a backlog item (below).

Reduction pass (diff): −5 net · 0 duplicates removed · 1 dead path removed (`Advance`, a one-caller helper, inlined with BS02's
anchor kept; its stale comment fixed) · 3 protected kept (PW01's anchor line, which folding `Shown` into the else-if would
rewrite; the rule headers' citations, which the WO requires; both R1/R12 directions of the whole-field plants) · 1 finding below
(a shared `container()` helper for the `tests/13xx` suites). Redone over the adversarial hunks: `let run = is_date` exists for
S7-16's anchor, and the `ruled:` whitelist I drafted was dropped rather than added (a second home for RULING 1's rows).

## Backlog (not built)

- **`Flash.cs` FindRccAtStart should subscribe at construction** (ruled 10:00Z). Evidence: rcc `hsesw`, whose flash guard
  judged SW = HSE only once a plant started the machine.
- **`ruled:RULE` in rows.tsv names no ruling record.** Any row can use it to silence its FLAG. Tying it to
  `bench-rulings.tsv` (or to a RULING id) would close that.
- **The pin check takes anything after `"; "` in a ledger read-back** as matching. It should state what may follow.
- **A shared `container()` helper** for the `tests/13xx` suites' per-case recipe (reduction finding, out of this diff).
- **P1's kit leaves 1313-1535 cycles as "neither"** (06:20Z, a finding). `bench/rows.tsv` P1 confirms at 0x520 (1312 cycles,
  the band) and refutes at 0x600 (1536, 24 µs); a count between them is unclear. A count past the 1312-cycle band arguably
  refutes, since the twin would then read ready before silicon. Silicon's 1039-1050 cycles sit well inside, so no verdict moves.
  Moving the refute line to 0x521 is the next sitting's kit change (1314b), with its fed-value case in the self-test.
- **The pin check doesn't check that bench ids are unique** (review 2026-12-26T20:45Z). Two results lines or two ledger rows
  with the same id are both read.
- **A pin can name a file outside `bench/results`** (same review). The check hashes whatever path the selftest line names.
- **Any results line for an id counts** (same review). This matters once the 12-24 file is admitted: RULING 5 excluded its
  B4 and B5 lines, and the check would still match a ledger row against them.

## Deferred

- The 12-24 file (sha256 `c1ce8239…ae5f`) and RULING 5: TVI-WO-1314b (06:20Z). F2 and R10 stay `unrun` until then.
- Everything in the TVI-WO-1314b section below.

## TVI-WO-1314b: the kit for the next sitting (ruled 2026-12-25T11:10Z)

These rows were split out at 11:10Z: none of them is judged before a sitting, and none is scheduled. Each line gives the row's
source and what is known about building it. Nothing below is built in this PR.

- **R17, `TVI-RCC-CLOCK`'s USART branch** (WO (R-h); roadmap line 146's id R11 was taken by 1300c's VCOL row, R16 was dropped in
  #110). `firmware/rcc.rs` `usart-lost` exists but ends at its own access: no marker, no continuous traffic. The kit needs a
  `bench/fw/bench.rs` path in R5's pattern (`bench-ssel`): USART1 on `rcc_pclk2` with TX on PB6 (not pins.rs's PA9, USB VBUS on
  this board: 1313 FEEDBACK line 241), TDR fed on TXE for 12 SysTick wraps, then `USART16SEL = 100` (`csi_ker_ck`, CSI off),
  8 more wraps; BEFORE and AFTER count the bytes, and the scope on PB6 backs them.
- **RNGSEL, the never-ran switch** (11:10Z). `RngMux` resets to `hsi48_ck`, off at reset (`GuardedSTM32H7_RCC.cs:1560`, `RngMux`), so the
  switch is reachable: from reset, LSION, `RNGSEL = 11` (`lsi_ck`), RNGEN, then RNG_SR.DRDY. RNG has no guard, so the twin's
  run passes with no would-refuse; the rule is reached only from the monitor's query, and the row must say so. To check
  before building: RNG's clock-error detection against `lsi_ck` (from memory, the RNG clock must exceed AHB/32; CED = 1 may be
  needed, or DRDY stays 0 whatever the mux does).
- **ADCSEL, the never-ran switch** (11:10Z). `AdcMux` resets to `pll2_p_ck`, off at reset (`:1564`, `AdcMux`): from reset, PLL2 never
  started, `ADCSEL = 10` (`per_ck` on HSI), CKMODE = 00; A1's firmware (`bench-a1`) adapted. ADCAL completing refutes (the mux
  left `pll2_p_ck`); ADCAL stuck at 1 confirms.
- **USART234578SEL, the reachable sibling** (11:10Z): `USART234578SEL = 010` (`pll3_q_ck`, PLL3 never started), USART3 (the
  VCP), as U3 does for USART16SEL; the host listens.
- **No row for CKPERSEL, I2C123SEL or USART16SEL** (11:10Z): their reset inputs (`hsi_ker_ck`, `rcc_pclk1`, `rcc_pclk2`) run from
  reset, and a mux leaves its reset input only by a switch that needs both inputs running (RM0433 Rev 9 §8.5.10 p371), so a
  never-ran switch can't be reached (`GuardedSTM32H7_RCC.cs:1549-1564`, the `MuxDef`s, at the PR head). R8, I2 and U3 already are their reachable siblings.
- **SPI123SEL's switch from a never-run `pll1_q_ck` to `pll2_p_ck` and to `pll3_p_ck`** (WO item 1, rows): PLL1 never started,
  PLL2 (or PLL3) started with DIVP enabled, then `SPI123SEL = 001` (`010`) and SPI1's start, as `bench-s001`. The twin keeps
  the old refusal. **`I2S_CKIN`:** restated `unrun`, group 4: the bench has no external clock on its pin. Its twin entry would
  be `refuses:TVI-RCC-FIELD` (011 is outside the allow-list, unmodeled; PREDICTIONS §1).
- **B9, the MASTER drop** (WO (R-h); 1313 FEEDBACK lines 130-135): the four sequences as steps, and a fifth that separates
  them. Proposed: SSM = 0 with PA4 pulled high, then MASTER. If MASTER stays, the drop follows the effective SS level at the
  write; if it goes, MASTER needs SSM = 1 and SSI = 1. Its rule column names the twin's behaviour (MASTER kept). It needs the
  fenced change to `tests/spike.sh`'s `bench` check: compare only SPI rows whose rule is in the guard's `PredictedFaults`.
- **G1, F1 and B5's re-run** (WO (R-g)).
- **U1 (a)-(c) over the VCP** (1313 FEEDBACK line 282): a group 3 row; `bench/run.sh` needs the host's baud and parity changed
  mid-row (`stty`), and its stand-in in `bench/selftest.sh`.
- **U6** (RULING 3): `RXINV` by a loopback between two of the board's USARTs, one jumper, `TXINV = 1` on the sender, the
  sender's inversion proven first by the scope. With it, `tests/1305/usart.sh:302` gains U6.
- **`NeverRanSwitch`'s two unkilled terms are no longer a 1314b row.** The review (2026-12-26T20:45Z) made them blocking, and
  this PR built them: rcc `nrsfrom` and `nrsto`, mutants BS26 and BS27 (What this PR carries, item 1). Before that, every case
  in rcc.sh and spike's `conditions` passed with either term removed (run on 92ea53f, 06:13-06:36Z, load 14-23).
- **The PWR kit rows for items 2 and 3** (06:20Z: under the 11:10Z split they are the next sitting's, not this PR's):
  - **every VOS transition but Scale 3 to Scale 1** (WO line 133): Scale 3 to 2, 2 to 1, 1 to 3, and VOS 00 (Scale 0's
    selection path). The twin keeps today's VOSRDY at once for them (`pwr bandreach`);
  - **ACTVOSRDY's count:** shown, 43 cycles in each of P1's ten runs (above). No row (WO line 138);
  - **ACTVOSRDY's power-on value** (WO line 157): not captured, so it stays as modeled. A row that reads PWR_CSR1 first thing
    from power-on;
  - **the lock after the illegal pair** (WO line 158): this is P6, which the 11:45Z ruling kept in this PR (built, `unrun`, a
    twin entry), confirmed 2026-12-26T06:55Z. Listed here so 1314b doesn't build it twice.

