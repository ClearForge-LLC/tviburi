# TVI-WO-1316 stage 2: results, each prediction scored

Measured 2026-12-25, 14:10Z to 14:40Z, by `tvi1312` on Furnace, against `PREDICTIONS-2.md` (`68f1fda`), on `b3b452e`. The
release was built at `b3b452e` with `ci/release.sh tree` in the pinned image (`sha256:99f4abc8…88aecc5b`, format 3, 54 sources).
No held text is quoted here: only counts, page and line numbers, and the guards' own text.

P21 to P25 are the build's to score.

| # | Predicted | Measured | Score |
|---|---|---|---|
| P14 | 54-57 sources; 3,000-3,250 page citations on 520-580 pages | 54 sources; 3,063 citations, as step 0 counted on `9f18fee`: RM0433 646, DS12117 98, no document named 2,319 | Hit |
| P15 | Only RM0433 and DS12117 are cited, both held; at most 6 files cite both; Q2's file rule then needs a default per file | Only RM0433 and DS12117 are named before a page citation, and both are held (DS12117 Rev 10, sha256 `e6909c52…`). **7 files cite both:** `0100b.rm0433.md`, `bench-checks.tsv`, the GPIO, ADC, PWR and RCC guards, and `tviburi-nucleo-h753zi.repl`. **The line rule misattributes:** 22 of the citations it gives DS12117 are on pages past DS12117's last (357). For example, `ADC.cs:58` "DS12117 p167, p273): DEEPPWD resets to 1 (p1003)" makes p1003 a DS12117 page. A clause rule (the name stops at a bracket, `;`, `: ` or `. `) puts none past 357. But it moves 58 citations from DS12117 to the file's default, and some of those are DS12117's: `ADC.cs:821` (`"DS12117 Rev 10 " + (… "Table 173 p272" : "Table 76 p166")`), and `PWR.cs:178` (`… p210; Table 112 p210`) | **Miss.** No rule over the prose as it stands names every citation's document. The text is in guard `.cs` files, outside the fence (Q8) |
| P16 | DS12117's footer is mechanical, and bounds every cited page | `N/357` beside `DS12117 Rev 10`, LF line ends. 357 footers in order, no gap. Every DS12117 page cited by the clause rule is in 1-357 | Hit |
| P17 | Every RM0433 page cited is in 1-3329; the gap pages cited are 355 and 356 | All are in 1-3329. Gaps: 105 and 354-356, as step 0 found. Cited: 355 and 356 (RM0433 by name), and 356 (no name) | Hit |
| P18 | 1,800-1,900 field rows; at least 90% find their heading on the cited page | 1,834 field rows. On the cited page: exact name 1,191, indexed name 60 (`CDMEIF4` under `Bits 24, 18, 8, 2 CDMEIF[7:4]`), reserved 391 (`Res7_6` under `Reserved`). That is **1,642 (89.5%)**. The other 192: 43 find their bits under another name, and 149 find nothing. Of the 192, 110 find their heading on the **next** page (the register's description runs past the page cited), 2 on the page before, and about 60 on neither (split fields such as `OC3M` at bit 16, and other spellings). By guard: Timer 134, GPIO 20, DMA 20, PWR 10, I2C 4, SPI 2 | **Miss** (89.5% against 90%). The finding is the 110: their excerpt would be outside the page cited, which the work order's check refuses (Q9) |
| P19 | At most half of the bench rows' citations are found by a mechanical rule | 62 bench rows and 155 page citations. 11 rows (18%) quote a phrase; the rest name a page and, often, a field in brackets (`(EN)`) | Hit |
| P20 | 520-580 page rows, 1,850-1,960 excerpt rows | 537 cited pages (RM0433 by the clause rule plus unnamed, DS12117 by name), plus 1,834 field rows and 62 bench rows | Pending Q8 and Q9 |

## Reproduction

- `measure/by-file.sh SOURCES OUT`: P14, P15. It is step 0's counter, per file.
- `measure/doc-rules.pl $(cat SOURCES)`: P15. The line rule against the clause rule.
- `measure/field-headings.pl HELD FIELDS.tsv`: P18. Set `OFF=1`, `-1` or `2` to look at a neighbouring page.
- **P16 and P17:** awk over each held text for `N/357` and `N/3329` footers, in order.
