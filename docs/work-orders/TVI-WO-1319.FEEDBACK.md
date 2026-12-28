# TVI-WO-1319 FEEDBACK: the guards' citation pages corrected

**Builder:** tvi1311. **Branch:** `wo/tvi-1319-citations`, from main 004066d, rebased onto 8e85fb3 and merged with 26f1899 (Amendment 1).

**Commits, in order:**
1. The predictions (fd85b50).
2. The 152 corrections (c6d3d24).
3. The check (`tests/1319/`).
4. The plant fix (the bit is 5).
5. Mutants 1319-01 and 1319-02.
6. The adversarial-pass fixes.
7. The reduction.

## Step 0 and the stop

- **The stop (18:53Z):** step 0 stopped on both of the WO's conditions, posted on the bus. The count was outside 80-140, and 12 rows' fields appear on no page.
- **Why the count changed:** `citations.sh` counts citations by form only and has no heading check, so step 0 ported TVI-WO-1316 stage 2's heading rule (tvi1312's `field-headings.pl`, read at their local 14982e0). That rule looks one page either side of the cited page.
  - It credits 12 rows to another register's heading on the same page: DMA_LIFCR's six reserved rows matched DMA_HISR's at p660; DMA_HIFCR CFEIF4-7; TIMx_CCMR2 CC3S and CC4S.
  - It cannot reach 6 rows that are three pages out.
- **The measure:** the search is bounded to each row's own § (from its body heading to the next section heading), preferring the cited page where a field is headed twice (ADC_CR at p1003 and p1008). Its result: 1,630 rows on the cited page, 148 headed on another, and 56 not found by name. Of the 56:
  - 43 are headed under another form, 4 of them on another page;
  - 1 is on its cited page as "Bits 23: 22";
  - 12 are headed on no page.
- **Ruled 19:20Z (Amendment 1):**
  - Q1, yes: build to the section rule's 152, and the band is re-set.
  - Q2, yes: the 12 TIMx `Res31_16` rows keep their page and are accepted by key.
  - Score P2 and P3 as missed.

## The predictions, scored

| | Predicted | Measured | Score |
|---|---|---|---|
| P1 | 1,834 field rows over 11 guards | 1,834 | ✔ |
| P2 | 112 ± 5 rows headed on a neighbouring page, inside 80-140 | 152 by the section rule (148 by name on another page, plus 4 under another form). The ±1 window rule gives 111, but it credits 12 rows to a neighbouring register's heading and cannot reach 6 rows three pages out | ✘ (cause: the window rule) |
| P3 | Timer about 70, GPIO and DMA about 15 each, PWR about 8, I2C and SPI a few | Timer 120, DMA 30, SPI 1, GPIO 1 (AFRL). PWR and I2C rows are headed on their cited page under a wider form | ✘ |
| P4 | The rows found on no page by name are all found by reading; none is on no page | 44 found under another form. **12 are on no page:** the TIMx `Res31_16` rows of 12 registers the manual draws 16 bits wide. That is the WO's stop | ✘ |
| P5 | Page numbers only, through each guard's generator, regenerated | Page numbers only (the adversarial pass checked every changed line: one numeric token each). The Timer goes through its data TSV, and DMA through `tests/1303/fields.py` (one new `later` argument: HIFCR's CFEIF[7:4] are headed on p662). SPI and GPIO have no generator, so their rows are edited in place | ✔ (SPI and GPIO in place) |
| P6 | 300-600 changed lines, regenerated blocks included | Without the two tables (`tests/1319/pages.tsv`, 1,836 lines; `spike/1319/CORRECTIONS.tsv`, 155): +476 −277. A page edit is a line out and a line in, so 152 corrections are about 600 of those, in the guards and the TSV | ✘ (753, above) |
| P7 | A text-free table regenerated on Furnace; a CI test against it; a plant fails it; one mutant | As predicted, with two mutants: one for the page compare and one for the width key. The plant names its row | ✔ |
| P8 | The release hash moves; one release-notes line | Release sha256:310f69fb…8be9 on 58ea3f8; the line is below | ✔ |

## The corrections

Every row is in `spike/1319/CORRECTIONS.tsv`: the key, the old and new page, how its heading was found (148 by name, 4 by form), the heading's held-text line, and that line's sha256. It holds no held text. By register:

| Guard | Register | Old page | New page | Rows |
|---|---|---|---|---|
| STM32DMA | DMA_HIFCR | 661 | 662 | 4 |
| STM32DMA | DMA_LIFCR | 660 | 661 | 26 |
| STM32H7_SPI | SPI_RXCRC | 2229 | 2230 | 1 |
| STM32_GPIOPort | GPIOx_AFRL | 545 | 546 | 1 |
| STM32_Timer | TIMx_AF1 | 1619 | 1620 | 7 |
| STM32_Timer | TIMx_AF1 | 1619 | 1621 | 1 |
| STM32_Timer | TIMx_AF2 | 1621 | 1622 | 5 |
| STM32_Timer | TIMx_BDTR | 1612 | 1613 | 3 |
| STM32_Timer | TIMx_BDTR | 1612 | 1614 | 5 |
| STM32_Timer | TIMx_BDTR | 1612 | 1615 | 3 |
| STM32_Timer | TIMx_CCER | 1605 | 1606 | 17 |
| STM32_Timer | TIMx_CCER | 1605 | 1607 | 4 |
| STM32_Timer | TIMx_CCMR1 | 1601 | 1602 | 2 |
| STM32_Timer | TIMx_CCMR1 | 1601 | 1603 | 3 |
| STM32_Timer | TIMx_CCMR2 | 1604 | 1605 | 11 |
| STM32_Timer | TIMx_CR1 | 1588 | 1589 | 5 |
| STM32_Timer | TIMx_CR2 | 1589 | 1590 | 9 |
| STM32_Timer | TIMx_CR2 | 1589 | 1591 | 7 |
| STM32_Timer | TIMx_CR2 | 1589 | 1592 | 3 |
| STM32_Timer | TIMx_DCR | 1615 | 1616 | 3 |
| STM32_Timer | TIMx_DIER | 1594 | 1595 | 14 |
| STM32_Timer | TIMx_EGR | 1598 | 1599 | 2 |
| STM32_Timer | TIMx_SMCR | 1592 | 1593 | 6 |
| STM32_Timer | TIMx_SMCR | 1592 | 1594 | 2 |
| STM32_Timer | TIMx_SR | 1596 | 1597 | 8 |

**Cross-check:** TVI-WO-1206's R6 named six of these by hand (UIE p1595, TI1S p1591, CC1S p1603, LIFCR p661, OPM p1589, UG p1599). All six agree.

**Unresolvable by heading (Amendment 1, Q2):** the 12 TIMx `Res31_16` rows, on CR1, DIER, EGR, PSC, ARR, RCR, CCR1-4, DCR and CCR6. Each register is drawn 16 bits wide, and its section's highest heading is bit 15 (for example p1609, "Bits 15:0 PSC[15:0]"). So the guard's reserved upper half has no heading. Each keeps the register's page, and the check accepts exactly these 12 keys, as "width".

## The check

- **`tests/1319/pages.py regen HELD MODEL`** gives every row its page by the section rule:
  - name: TVI-WO-1316's rule;
  - form: a heading in the section whose bits overlap the row's;
  - width: the 12 ruled keys only.

  It writes `tests/1319/pages.tsv`: per row, the key, the page, how it was found, the heading's line number and that line's sha256. The header carries the held text's sha256. It exits non-zero on:
  - a section the held text does not head;
  - a row headed on no page that is not ruled;
  - a heading where the footers skip a page.
- **`tests/1319/pages.sh` (suite `pages`, in the pinned image):**
  - `table`: every guard row has one table row, and its page agrees.
  - `plant`: DMA_LIFCR CTCIF0 back at its old p660 fails, naming the row and p661.
  - `width`: a table that marks a row not ruled as "width" fails.
- **`tests/1319/pages-held.sh`** regenerates the table from the held text on Furnace and compares it byte for byte.
- **Mutants:** 1319-01 (the page compare) is killed by `pages-plant`, and 1319-02 (the width key) by `pages-width`.

## Adversarial pass

A fresh subagent recomputed all 152 corrections from their held lines. Every page and sha256 agrees, and each heading sits under its own register's body heading.
- **Checked and held:**
  - CCMR1 and CCMR2: input and output modes are separate sections, and only the output sections are cited.
  - Section detection on all 196 cited sections: the last occurrence is always the body heading.
  - The 44 "form" rows: no false overlap.
  - Every changed model and TSV line is a page token only.
- **Fixed:**
  - The `table` and `plant` cases pinned "1834 rows". A row another WO adds would have read as a page failure, so they now accept any count. `check` names a missing or extra row itself.
  - The held text has no footers for p105 or p354-356, so a heading there would have been silently mis-paged. `regen` now refuses it; a line in the gap was shown to fire. That path runs only where the held text is, so it has no CI mutant.
- **Limits, named here:**
  - **L1.** A row headed twice in its sections can carry one page, and `regen` keeps the one cited. ADC_CR is described at p1003-1007 and again at p1008-1011, and the rows cite the second, BOOST[1:0], layout. TIMx_AF1, AF2 and TISEL cite TIM1's and TIM8's sections, and their pages are TIM1's. The table doesn't record which description a page is for.
  - **L2.** SPI_SR's whole-register row (SR 31:0, form) overlaps headings on p2224-2226. It keeps p2224, the register's first page.
  - **L3.** CI compares pages only. How a row was found, the line and the sha256 are as good as the last `pages-held.sh` run on Furnace. A guard edit that adds or moves a row needs that run, and CI then fails on "no table row" until it is done.

## Reduction pass

Reduction pass (diff): −1 net · 2 duplicates removed · 0 dead paths removed · 0 protected kept · 0 findings below.
- Step 0's `spike/1319/headings.py` is gone: its rule is `pages.py`'s, in one home.
- The table header's sha256 is read from the file `regen` reads, not typed.

## Gates

**On 58ea3f8** (19:20-19:52Z, under the suite lock, nice 10, load 11-35), all passed:
- route: `class=code`, `budget=yes`; inventory 732 files, 0 failures. The stale scan: no row.
- Mutants 1319-01 and 1319-02: killed, each by its case.
- `pages`: 3 ok. `pages-held.sh`: match.
- timer, dma and gpio: 0 FAIL, including the Timer and DMA `regen` byte-for-byte checks.
- Enforcing: release sha256:310f69fb…8be9; hsi CHECK PASS, hse CHECK PASS, plant CHECK REFUSED: ENFORCING PASS.
- Bench self-test: 0 failures. `test-budget.sh`: ALL PASS. `ci-memory.sh`: PASS.

**After the adversarial fixes and the reduction:** `pages` 3 ok, both mutants killed again, `pages-held.sh` match. The main merge (26f1899) is docs only.

**#136's first CI (b7da890, run 52000281827):** red on shard 10, `mutverdict`, because its nested `oom` row read `killed oom by: pwr-second` where the case expects `BROKEN oom (the kernel…`. The cause is not this WO:
- Main's own push run 51924356315 (a1aeb76, shard 10) failed with the identical row.
- Locally, `mutverdict` passes on b7da890 and on main 26f1899, and the kernel's OOM count moves once in each.
- 1319 does not touch `mutants.sh`, `tests/1308/pwr.sh` or the case.

**Finding, out of scope:** under CI's 200M cap, pwr-second sometimes fails without the runner's `/proc/vmstat oom_kill` moving, so the row reads killed and shard 10 goes red on any head. Why the counter stays still is not shown. This is the shard-10 cause left open on 12-26 06:25Z.

After main's #135 (4fe8f685) merged, I merged it in (`tests/mutants.tsv`: main's rows, then 1319-01 and 1319-02). On da29ec8, route, the stale scan, `pages-held.sh`, `pages` (3 ok) and both mutants passed.

After #130 (TVI-WO-1314, f21c121f) merged, I merged it in. `tests/spike.sh` keeps both suite lines, `sitting` then `pages`, and `tests/mutants.tsv` takes main's rows, then 1319-01 and 1319-02. The table needed no regeneration: `pages-held.sh` regenerated it from the held text and it matches byte for byte, with #130's PWR and RCC rows included. On 6c49ddf, route, the stale scan, `pages` (3 ok), `sitting` (9 ok) and both mutants passed.

**Cost:** step 0 and its stop, 18:50-18:53Z; the build, 19:20-20:05Z; one gate, 32 min under the lock. One adversarial subagent.

## For the next release's notes

- **Citation pages:** 152 guard field rows now cite the RM0433 Rev 9 page that heads their field. They were mostly a register's first page, where the field is headed one to three pages on: Timer 120, DMA 30, SPI 1, GPIO 1 (`spike/1319/CORRECTIONS.tsv`). No rule, value, kind or text changes, but the ledger's citations move, and so does the release hash.
- **A new check:** `tests/1319/pages.sh` holds every guard row to the page its heading is on, through a text-free table regenerated on Furnace. The 12 TIMx `Res31_16` rows keep their register's page, since no heading exists for them.
