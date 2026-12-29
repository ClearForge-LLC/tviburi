# TVI-WO-1316 stage 2: predictions, committed before stage 2's measurements

Written 2026-12-25 by `tvi1312`, on `b3b452e` (main after #123). Step 0's predictions and results are `PREDICTIONS.md` and
`RESULTS.md` beside this file. Stage 2's results are scored in `RESULTS-2.md`.

**Seen before writing:** a rough per-file count of page-shaped strings, with a glob wider than the release's sources and
without step 0's trailing-character check. It is not a measurement, and nothing cites it. Seen too: `tests/1301/gpio.sh` is
not a release source (`REPLAY` and `FIXTURE` are the two `tests/1301` sources), and the image digest's one home is
`tests/spike.sh`'s `IMAGE=` line.

**Rules taken as ruled** (step 0's defaults; the architect ruled nothing otherwise):
- Q1: a `§` with no page is not a page citation.
- Q2: a citation with no document named before it on its line takes its file's document.
- Q3: a footerless page shares its neighbours' range.

| # | Prediction |
|---|---|
| P14 | A MANIFEST built at `b3b452e` names 54-57 sources. They hold 3,000-3,250 page citations by step 0's counter, on 520-580 distinct pages. |
| P15 | Every page citation's document, by the line rule and then Q2's file rule, is RM0433 or DS12117, and both are held. At most 6 source files cite both. In at least one of those, a citation with no document on its line cannot be told by its file. So Q2's file rule needs a per-file default that the check reads, and not a guess. |
| P16 | The held DS12117 text has a page footer that a mechanical rule finds. Every DS12117 page a source cites is bounded by it. |
| P17 | Every RM0433 page cited is in 1-3329. The cited pages that fall in a footer gap are exactly 355 and 356. |
| P18 | `b3b452e` has 1,800-1,900 ledger field rows. For at least 90% of them, a line on the cited page matches the manual's field heading, `Bit <n> <FIELD>` or `Bits <msb>:<lsb> <FIELD>`, as the row's bits and name give it (a `Reserved` row by its bits and `Reserved`). The misses are mostly fields whose register table sits on another page than the one cited, or whose name the guard spells differently. |
| P19 | At most half of the bench rows' citations lead to a line a mechanical rule can find. The rest need a hand-given line range in the index, which the Furnace run checks by hash. |
| P20 | The index holds 520-580 page rows and 1,850-1,960 excerpt rows, under 250 KB, and none of it is RM0433 text. The Furnace run hashes every range in under 5 s. |
| P21 | F17: moving the 47 A-rows to `model/acknowledged.tsv`, keyed by home and number, leaves `LEDGER.jsonl` byte-identical, because each `reason` string is kept. The release hash moves (format 4, the sources). After the move, a planted one-character edit in a `.rm0433.md` home leaves the hash unchanged. |
| P22 | `ci/rebuild-tags.sh` still rebuilds v0.1.0-v0.3.0 to their published digests, and the head's `verify` still accepts a format 3 release. |
| P23 | The new check's source and tests, inside `tools/tviburi-release/src`, add no page citation to the release's sources: their sample strings are built so the scanner does not read them as citations, and the scan of the head proves it. |
| P24 | `needlabel` (a row that expects a test, not a label, where the test makes several checks) refuses exactly the eight F9 rows in today's table (C04, C19, H02, S6b-47 to S6b-51), and no other. |
| P25 | The image digest can name the release without making `tests/spike.sh` a source: the release reads only its `IMAGE=` line, and the MANIFEST says so on its own line (`image <digest> tests/spike.sh IMAGE`). Default, pending the architect: no other way meets "one pinned home" without moving the pin, and moving it reaches files outside the fence (`ci/rebuild-tags.sh`, `tests/1301/ci-memory.sh`). |

**Added 2026-12-28, on `5a57e48`** (main merged at `c344e41`: #130, and #136's 152 page corrections), before the index's first
committed run. Seen before writing: the index's last run, on the 12-26 trial merge of #130, gave 1,834 field and 64 bench
excerpts, marked 154 `off-page` and 101 `no-heading`; `tests/1319/pages.tsv` has the same 1,834 field rows.

| # | Prediction |
|---|---|
| P26 | The regenerated index again has 1,834 field and 64 bench excerpts. At most 6 of the field excerpts are marked `off-page`, against 154 before #136. |
| P27 | None of the 100 `range` rows is newly required: no row is refused with "no rule finds its excerpt". At most 12 are refused as not needed, because #136 brought their heading within the rule's reach. |
| P28 | For every field row, the index's excerpt page equals `tests/1319/pages.tsv`'s page, except possibly the 12 `TIMx` `Res31_16` width rows and 1319's 4 `form` rows. Any other difference is a disagreement between the two rules. |
