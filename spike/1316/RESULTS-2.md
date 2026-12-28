# TVI-WO-1316 stage 2: results, each prediction scored

Measured 2026-12-25, 14:10Z to 14:40Z, by `tvi1312` on Furnace, against `PREDICTIONS-2.md` (`68f1fda`), on `b3b452e`. The
release was built at `b3b452e` with `ci/release.sh tree` in the pinned image (`sha256:99f4abc8…88aecc5b`, format 3, 54 sources).
No held text is quoted here: only counts, page and line numbers, and the guards' own text.

P21 to P25 were scored during the build, and P26 to P28 on 2026-12-28 after #136 (`tests/1319`, 152 page corrections) merged. Every miss was posted on the bus before it was corrected.

| # | Predicted | Measured | Score |
|---|---|---|---|
| P14 | 54-57 sources; 3,000-3,250 page citations on 520-580 pages | 54 sources; 3,063 citations, as step 0 counted on `9f18fee`: RM0433 646, DS12117 98, no document named 2,319 | Hit |
| P15 | Only RM0433 and DS12117 are cited, both held; at most 6 files cite both; Q2's file rule then needs a default per file | Only RM0433 and DS12117 are named before a page citation, and both are held (DS12117 Rev 10, sha256 `e6909c52…`). **7 files cite both:** `0100b.rm0433.md`, `bench-checks.tsv`, the GPIO, ADC, PWR and RCC guards, and `tviburi-nucleo-h753zi.repl`. **The line rule misattributes:** 22 of the citations it gives DS12117 are on pages past DS12117's last (357). For example, `ADC.cs:58` "DS12117 p167, p273): DEEPPWD resets to 1 (p1003)" makes p1003 a DS12117 page. A clause rule (the name stops at a bracket, `;`, `: ` or `. `) puts none past 357. But it moves 58 citations from DS12117 to the file's default, and some of those are DS12117's: `ADC.cs:821` (`"DS12117 Rev 10 " + (… "Table 173 p272" : "Table 76 p166")`), and `PWR.cs:178` (`… p210; Table 112 p210`) | **Miss.** No rule over the prose as it stands names every citation's document. The text is in guard `.cs` files, outside the fence (Q8) |
| P16 | DS12117's footer is mechanical, and bounds every cited page | `N/357` beside `DS12117 Rev 10`, LF line ends. 357 footers in order, no gap. Every DS12117 page cited by the clause rule is in 1-357 | Hit |
| P17 | Every RM0433 page cited is in 1-3329; the gap pages cited are 355 and 356 | All are in 1-3329. Gaps: 105 and 354-356, as step 0 found. Cited: 355 and 356 (RM0433 by name), and 356 (no name) | Hit |
| P18 | 1,800-1,900 field rows; at least 90% find their heading on the cited page | 1,834 field rows. On the cited page: exact name 1,191, indexed name 60 (`CDMEIF4` under `Bits 24, 18, 8, 2 CDMEIF[7:4]`), reserved 391 (`Res7_6` under `Reserved`). That is **1,642 (89.5%)**. The other 192: 43 find their bits under another name, and 149 find nothing. Of the 192, 110 find their heading on the **next** page (the register's description runs past the page cited), 2 on the page before, and about 60 on neither (split fields such as `OC3M` at bit 16, and other spellings). By guard: Timer 134, GPIO 20, DMA 20, PWR 10, I2C 4, SPI 2 | **Miss** (89.5% against 90%). The finding is the 110: their excerpt would be outside the page cited, which the work order's check refuses (Q9) |
| P19 | At most half of the bench rows' citations are found by a mechanical rule | 62 bench rows and 155 page citations. 11 rows (18%) quote a phrase; the rest name a page and, often, a field in brackets (`(EN)`) | Hit |
| P20 | 520-580 page rows, 1,850-1,960 excerpt rows, under 250 KB, no RM0433 text; under 5 s on Furnace | 555 page rows and 1,898 excerpts, with no held text in the file. **The file is 344 KB**, mostly one 64-hex hash per excerpt. `held-pages.sh`, release build included, took 10 s; the hashing alone was not timed | **Missed** (the size; posted 12-26 05:35Z) |
| P21 | F17 leaves `LEDGER.jsonl` byte-identical; one typo in a home's prose moves the hash before F17 and not after | The ledger embeds the release hash, which moves, so it is not byte-identical. With the hashes masked, it is identical. Before F17, the typo moves the hash (`31774079…` to `d14aaf4f…`); after it, the hash stays `adca310d…`, with the same A-sets (10, 6 and 31). Held in CI since 12-28 by `t_identity`'s `id-prose` | **Missed** in the wording (posted 12-26 05:35Z) |
| P22 | `ci/rebuild-tags.sh` rebuilds v0.1.0-v0.3.0 to their published digests; the head's `verify` accepts a format 3 release | `REBUILD PASS (3 tags)`, each plant failing (12-28, head `0ce70d3`). The head's `tviburi-release verify` on the rebuilt v0.3.0 (format 3): `VERIFY PASS` | Hit |
| P23 | The new check's source and tests add no page citation to the release's sources | `pages.rs`'s first tests had nine literal citations (fixed in `d1b09a9`). On 12-28, `cites.rs`'s own doc example (`pp.` with numbers) was one too | **Missed**, twice (posted 12-26 05:35Z and 12-28) |
| P24 | `needlabel` refuses exactly the eight F9 rows | On the 12-25 table, exactly the eight (main's CI run 51862910066). On the table merged 12-28, six rows that #130 brought refuse too (C01, C02, BS01, BS03 on `rcc-stuck`; PW21, PW26 on `pwr-flashvos3`): their tests' second checks carry non-slug labels. Flagged as outside the fence | Hit on its table; the merge's six are a flag |
| P25 | The MANIFEST names the image on its own line, and `tests/spike.sh` is no source | Format 4: `image sha256:8fa6db49… tests/spike.sh IMAGE`. Of its 55 sources, none is `tests/spike.sh` or a `.md` file | Hit |
| P26 | At most 6 field excerpts `off-page` after #136 | **19**, all `ADC_CR`. §25.6.3 draws ADC_CR for revision Y (pp. 1003-1007), then for V (pp. 1008-1011); #136 cites V, and `find_field` took the first drawing. Now it takes the cited page's, else the nearest (`10a5b67`, test and mutant 1316-64): 0 | **Missed** (posted before the fix) |
| P27 | No `range` row newly required; at most 12 refused as not needed | None refused either way | Hit |
| P28 | Every field row's page equals `tests/1319/pages.tsv`'s, but possibly the 12 width and 4 form rows | After P26's fix, 1,834 of 1,834. Held to the line: all 1,754 rule-placed rows name 1319's heading line, and 67 of the 80 hand `range` rows start on it | Hit |

## Reproduction

- `measure/by-file.sh SOURCES OUT`: P14, P15. It is step 0's counter, per file.
- `measure/doc-rules.pl $(cat SOURCES)`: P15. The line rule against the clause rule.
- `measure/field-headings.pl HELD FIELDS.tsv`: P18. Set `OFF=1`, `-1` or `2` to look at a neighbouring page.
- **P16 and P17:** awk over each held text for `N/357` and `N/3329` footers, in order.
