# TVI-WO-1319 predictions (tvi1311), before any measurement

These are written on main 004066d, before step 0 runs. The method is TVI-WO-1316 stage 2's heading rule (tvi1312's
`field-headings.pl`, read at 14982e0, which is not on main). Each guard's Fields row R(register, offset, section,
field, msb, lsb, kind, class, text, page) is checked for a field heading on its cited page. A heading is `Bit N NAME`, or
`Bits A:B[, …] NAME`. The page is the range between the held text's `N/3329` footers.

| | Prediction |
|---|---|
| P1 | 1,834 field rows over 11 guards, unchanged since 9f18fee (1315 and 1318 changed texts, not rows) |
| P2 | Rows with no heading on the cited page but one on a neighbouring page: 112 ± 5 (about 110 on the next page, 2 on the page before). This is the step 0 count, inside 80-140, so no stop |
| P3 | By guard, those rows fall as 1316 found for its 192: the Timer most (about 70), then GPIO and DMA (about 15 each), PWR (about 8), I2C and SPI (a few each) |
| P4 | The rows that are found on neither page by the rule (about 37 of 1316's 149 "none", once the 112 are taken out) are all found by reading. They are split fields or other spellings, under a heading on the cited page or a neighbour. None is on no page, so there is no stop |
| P5 | Every correction is a page number only: no rule's text, value or kind moves. Each lands in the guard's generator (`tests/13xx/fields.py`, the 1302 data TSV, or the RCC allowlist) and its regenerated Fields block |
| P6 | Changed lines: 300-600, regenerated blocks included. A page edit changes one line in the generator, or the data TSV, and one in the `.cs` |
| P7 | The check: a committed, text-free table of each row's heading page (the row key, the page, and the sha256 of the heading line), regenerated from the held text on Furnace. A CI test fails when a guard row's page differs from the table's. A planted wrong page fails it. One mutant |
| P8 | The release hash moves; one "For the next release's notes" line |
