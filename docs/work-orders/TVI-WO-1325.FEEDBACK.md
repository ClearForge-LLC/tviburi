# TVI-WO-1325 FEEDBACK: one home for the guards' page facts, and the readers read only live code

Builder `tvi1312`. Branch `wo/tvi-1325-pages-home`, from `dfa97e0`. Each claim below was written after its run.

## Step 0: the equivalence proof (posted 12-29 04:23Z and 04:25Z, before any deletion)

The 1316 index (`tests/ci/pages.tsv`, its field excerpts, keyed by class, register and field) was compared with `tests/1319/pages.tsv` (keyed by file, register, field and bits), on `dfa97e0`. Both number held lines from 1. Checked on DMA_HIFCR CDMEIF4: both give 25701, and 1319's sha256 is over that line.

| 1319 `how` | index mark | rows | page | heading line |
|---|---|---|---|---|
| name | `-` | 1751 | agree | agree |
| name | `no-heading` | 27 | agree | agree |
| form | `-` | 3 | agree | agree |
| form | `no-heading` | 40 | agree | agree |
| width | `no-heading` | 12 | agree | both: no heading |
| form | `no-heading` | 1 | agree | **differs** |
| total | | 1834 = 1834 | 1834 | 1833 |

- **The one difference: SPI_SR `SR` (31:0), the whole-register row at `GuardedSTM32H7_SPI.cs:948`, p2224.**
  - The index has lines 87297-87307: the address offset, reset value and bit diagram, from its ruled hand range row.
  - 1319 has line 87309, `Bits 31:16 CTSIZE[15:0]`, the first heading whose bits overlap 31:0.
  - **Ruled (a), 12-29 04:50Z:** the index's range is the fact. 1319's line is one field's heading, not the register's. The index is unchanged.
- **Every 1319 plant and mutant is refused by the index's `pages-check`, by name.** Each plant ran on a clone of `dfa97e0` through CI's step. The unplanted head gave `PAGES PASS`.
  - **The `plant` plant:** DMA_LIFCR CTCIF0 moved from p661 to p660 in the model. Refused: `field Tviburi.GuardedSTM32DMA DMA_LIFCR CTCIF0 cites p660, not p661`, plus `excerpt is on RM0433 p661, a page its row does not cite`.
  - **The `width` plant**, in index form (the CTCIF0 row marked `no-heading` with no range row). Refused: `… is marked "no-heading", where having no range row makes it "-"`.
  - **Mutant 1319-01** (the page compare: a field's heading is on the page its row cites) maps to the index's off-page refusal `if off` (1316-82). That is #154's review's correction: an earlier version of this line named 1316-40, `if *cited != want`, which checks the index's recorded page against the source's and would be silenced by a `--write` re-run. **1319-02** (the ruled-key check) maps to `if mark != must` (1316-42). Both are killed.

## Step 2: the duplicate removed

- **Removed:**
  - `tests/1319/pages.sh` (45 lines), `pages.py` (120), `pages.tsv` (1,836) and `pages-held.sh` (13);
  - the SUITES line `pages   1319/pages.sh` in `tests/spike.sh`, which took out cases `pages-table`, `pages-plant` and `pages-width`;
  - mutants `1319-01-pageCompare` and `1319-02-widthKey`.
- No index plant was added: the 1319 plants map to the index guards named above, which already hold them.
- `pages.rs`'s `find_field` comment named `tests/1319/pages.py`'s choice. It now says TVI-WO-1319's.
- `spike/1319/CORRECTIONS.tsv` still names `pages.py regen` as how its headings were found. It is a record of 1319's run, so it was left as written.
- `tests/ci/times.tsv` and `tests/ci/citations.tsv` held no `pages` row, so nothing else named the suite.

## Step 3: the readers read only live code

`lex()` gives each line of a guard source as four things:
- `code`: the line without its comments;
- `bare`: that line with each string's and char's contents blanked byte for byte, so offsets found in it index `code`. The two sources hold 765 lines with non-ASCII characters inside strings;
- `comment`: its `//` and `/* */` text, with a block tracked across lines. `///` and `/** */` are prose and are in neither;
- whether an `#if` holds it.

`live()` refuses a row a comment holds, and one under `#if`. The `MuxDef` count is read from `bare` by tokens.

| Case (WO step 3) | Plant (`a_guard_table_is_read_from_live_code_alone`) | Outcome | Mutant |
|---|---|---|---|
| `/* */` across lines | an `AfTable` row between `/*` and `*/` on their own lines | refused, commented out | 1325-01 |
| | code after a block that ends on its line | read | |
| a row under any `#if` | `AfTable` under `#if false`; `MuxDef` under `#if DEBUG … #else`; `Oscillators` under `#if X` | refused | 1325-02, -03 |
| | a row after `#endif` | read | |
| a trailing `//` after a row | `…"; // note`; an Oscillators row then `// (the HSI, ruled)` | accepted | 1325-04 |
| `new MuxDef(` in a doc comment or a string | `///`, `/** */`, `"new MuxDef("`, a verbatim `@"…""new MuxDef("` | not counted, not refused | 1325-05, -06, -07 |
| | a string holding `const string AfTable = "` | not read | |
| a target-typed `new(` in a MuxDef table | `MuxDef Y = new(…)`; `MuxDef[] T = { new(…) }`; `MuxDef[] T = new MuxDef[] { new(…) }` | counted, so refused (2 against 1 read) | 1325-08, -09 |
| | `var y = new(1)`; `MuxDef[] U = Array.Empty<MuxDef>()` | not counted | |

#149's plant `   * Y = new MuxDef(` (a `*` line with no `/*`) is live code now. It was rewritten as a real block comment and is still refused.

## Step 4: the scanner

`cites::scan` now returns its refusals, and `resolve` and the ledger reader pass each one on with its file and line.
- **Unit plants** (`a_page_past_u32_and_a_reversed_range_are_refused_by_name`):
  - a page past u32, alone or as a range's end: refused;
  - reversed ranges with `-`, with an en dash and a repeated `p`, and inside a `pp` list: refused;
  - `u32::MAX` itself, and a range to the same page: still citations.
  - Mutants 1325-10..13.
- **Pass-through:** `a_citation_takes_its_attribute_its_name_or_its_default` holds a source's refusal (`c.cs:2: …`) and a ledger row's (`LEDGER.jsonl:2: field P: …`). Mutants 1325-14 and -15.
- **Integration plants,** each on a clone of `59cbf7b` with one line of `model/GuardedSTM32DMA.cs` changed, through CI's `pages-check`:
  - `RM0433 p661-659`: `FAIL model/GuardedSTM32DMA.cs:1: a range from page 661 back to page 659: refused`;
  - `RM0433 p4294967296`: `FAIL model/GuardedSTM32DMA.cs:1: a page number, 4294967296, past the largest a page can be (4294967295): refused, never dropped`.

## The adversarial pass (a fresh Opus agent, 12-29 ~05:05Z), fixed in `5bb35d1`

The agent ran each input against `59cbf7b`. Today's sources read cleanly (168 + 168 + 6 + 7 rows). Each input it found read, skipped or panicking is now refused or accepted as stated, with a plant in `a_guard_table_s_reader_refuses_what_it_cannot_read` and a mutant. All are killed.

| Finding | Was | Now | Mutant |
|---|---|---|---|
| `const string AfTable = "PA0:2:-" + "PA1:3:-";` (a split on one line) | PA1 dropped | refused: one string per line | 1325-16 |
| `new MuxDef(…, "F", 0, 0, …)`; an LSB of 4294967295 | panic on `lsb + width - 1` | refused by name: not a field of a 32-bit register | 1325-17 |
| `new Ns.MuxDef(`, `new global::MuxDef(`, `MuxDef? Y = new(`, `List<MuxDef> L = new()`, `Add(new(…))`, `=> new(…)` | not counted, skipped | counted: every `new` of a type named `MuxDef`, and every target-typed `new(`, whose type the reader cannot see. The table-shape rules for `MuxDef X =` and `MuxDef[]` went with it | 1325-08, -09 (repurposed) |
| a raw string, an interpolated `$"{"…"}"`, or a multi-line verbatim `@"…"` holding a row | read as code | refused as a class: none is in the guard sources, and the lexer does not lex them. The verbatim handling is removed | 1325-18 |
| `////` (an ordinary comment; a doc comment is exactly `///`) holding a row | skipped | refused | 1325-19 |
| a row commented out with other spacing (`AfTable="`, `new  MuxDef(`) | skipped | comments matched by tokens: refused | 1325-20 |
| an Oscillators tuple commented out across two lines | skipped | a comment opening `(NAME, NUMBER` on a line with no live tuple is refused; so is a whole 7-tuple anywhere | 1325-24 |
| a second `Oscillators = {…}`; `if (Oscillators == null)` before it | the second unread | refused: declared twice; `==` is no declaration | 1325-22, -23 |
| `#region` inside the table | refused as `#if` | accepted | 1325-25 |
| a trailing `// was new MuxDef( with 3` after a well-formed row | refused | accepted | 1325-21 |

- **Re-anchored to the reworked code, still killed:** 1316-84, -97, -98, -99, and 1325-05, -07, -08.
- **Known limits, not fixed:**
  - Prose in a `//` comment on its own line that names `new MuxDef(` or `const string AfTable =` is refused as a commented-out row. That fails safe; write such prose in a doc comment.
  - A row inside a `///` or `/** */` doc comment is skipped, not refused, as the WO rules doc comments to be prose.
  - A whole row in a trailing comment after a live `MuxDef` or string row is accepted, as the WO's "accept a trailing comment" rule gives it.
- **Out of scope:** see the backlog row B1 below.
- **The scanner held** under: reversed ranges with `-`, an en dash, `-p` and leading zeros; inside parentheses; as a `pp` list's first item; and an overflow at either end. Over every UTF-8 tracked file in the worktree it refuses nothing. By design, and as before, it does not read `5 - 3` (spaced) or an em dash as a range.

## The reduction pass (a fresh agent, over `dfa97e0..5bb35d1`)

- **Taken:** one `refused()` and two message constants replace four copies of the two refusal strings and two copies of the excerpt-truncation closure. `live()` now returns the match offset, which removes two repeated `find(pat).unwrap_or(0)` lines, both of whose fallbacks were dead. 1325-02, -20, -21 and 1316-98 are re-anchored; all 93 index mutants are still killed.
- **Declined:** merging `scan`'s two Ok/Err handlers in `cites.rs` into one closure. It is 0 lines net and strands two mutants: taste, not reduction.
- **Kept:** `tokens()` (shared by `holds`, `opens` and `constructions`); `code` and `bare` (each needed); the Oscillators comment checks (a different shape from `live()`'s row pattern).
- **The step-2 removal** is the WO's own reduction: 2,014 lines and one suite.

Reduction pass (diff): +2 net in `pages.rs` (−2,014 with step 2) · 5 duplicates removed · 2 dead paths removed · 0 protected kept · 1 finding declined

## #154's independent review (of `1b760fe`), fixed in `401c9d0`

The review was read-only. It found two blocking bugs and five should-fixes. Each is fixed with a plant: in `a_table_s_source_is_lexed_as_csharp_reads_it` or `a_page_outside_its_document_is_refused_by_name`. Each has a mutant, killed.

| Finding | Was | Now | Mutant |
|---|---|---|---|
| B1: `#if false` / `/**` / `#endif` / a live `Y = new MuxDef(…` / `#if false` / `*/` / `#endif` | the `/**` swallowed the `#endif`: Y dropped, `Ok(1)` | under `#if`, no block comment opens: its directives stay read, and every row there is refused. The live Y is read: `Ok(2)` | 1325-26 |
| B2: `new @MuxDef(`, `new MuxD\u0065f(` | seen by neither the reader nor the count | an `@` before an identifier, or a `\u`/`\U` escape, in code outside a string: refused as a class (none in the guard sources). Inside a string, either is accepted | 1325-28, -29 |
| a char literal holding a quote, then a row: `var c = '"'; X = new MuxDef(…` | the row was read, but no plant held it (a surviving mutant) | planted | 1325-30 |
| `#if X` inside a block comment opened outside `#if` | read as comment, but no plant held it (a surviving mutant) | planted | 1325-31 |
| a `/***` banner holding a row | a doc comment: the row skipped | `/**` alone is a doc comment, as `///` alone is: the row refused. `/**/` is an empty ordinary comment | 1325-27 (1325-06 re-anchored) |
| a ledger range `RM0433 p0-4294967295` (backlog B1) | about 4e9 page pairs expanded before any bound | one `bounded()` per citation, before any expansion: refused by name | 1325-32 |
| a ledger or computed row citing page 0, or a page past its document | a panic at `Held::page` (`p - 1`, or out of range) | refused by name, such as `AfTable: PA0 …: its citation, p0-0, is past DS12117's 357 pages` | 1325-32, -33 |

- **`bounded()` is now the one home for a citation's page bound.** `resolve` uses it too, so its messages are unchanged and 1316-32 still holds. The reviewer's B1 range row is closed.
- **Known limits, ruled to stay:** each of these, written in `model/GuardedSTM32H7_RCC.cs` or `model/GuardedSTM32_GPIOPort.cs`, refuses the release's page run. They fail safe, and neither file holds one today:
  - a stray target-typed `new()` that is not a `MuxDef` makes the count refusal;
  - an interpolated `$"…"`, raw or verbatim string makes the unlexed refusal;
  - an `@`-name or a `\u` escape in code makes the refusal above.
- **Corrected (the review's nit):** 1319-01's equivalent is 1316-82 (`if off`), not 1316-40. See Step 2.

## Re-runs on `59cbf7b`

- `cargo test` (tviburi-release): 51 pass, 0 warnings.
- `held-pages.sh` on Furnace: PASS. The index is unchanged (sha `65e66a01…`, 564 pages, 2,247 excerpts), and no real source trips the new refusals. `inputs sha256` is `cd709c30…`, so the log was re-run.
- All 83 unit mutants on `pages.rs` and `cites.rs` (1316's and 1325's) killed on the host.
- The 1316 rows re-anchored to the restructured code, still killed: 1316-22, -63, -83, -84, -92, -98 and -99.
- The stale scan is clean. Read it by its output: it exits 0 either way.

## The gate

- **The full gate on `59cbf7b`** (a fresh clone, 12-29 04:56Z to 09:16Z):
  - `shard.sh 1 1`: 624 cases and 1,205 mutants, ALL MUTANTS KILLED, 1,829 of 1,829 planned recorded;
  - the aggregate: 1,829 expected, 1,829 ran, 0 failures;
  - `test-budget.sh`: ALL PASS. The planted 256 MiB was refused by `budget`.
- **The targeted runs on the final head `dd052b0`.** It is `59cbf7b` plus the adversarial and reduction passes, the log re-run, FEEDBACK and main's `52312d0` (#153, docs only):
  - `cargo test`: 52 pass;
  - all 93 index unit mutants killed on the host;
  - the stale scan is clean;
  - `held-pages --write`: PASS. The index is unchanged at `65e66a01…`, and inputs are now `33810e88…`;
  - the plants through `pages-check` on fresh clones of `dd052b0`:
    - the head: PAGES PASS;
    - 1319's page plant (CTCIF0 661 → 660): `cites p660, not p661`, the off-page refusal, and the log refusal;
    - 1319's width plant: `marked "no-heading", where having no range row makes it "-"`;
    - the reversed range: `model/GuardedSTM32DMA.cs:1: a range from page 661 back to page 659: refused`;
    - the page past u32: `… a page number, 4294967296, past the largest a page can be (4294967295): refused, never dropped`;
  - route against `52312d0`: 11 paths, class=code, budget=yes, inventory 0 failures.
- **A misstatement, caught and posted on the bus (09:20Z) before it was acted on:** at 05:07Z I wrote that no suite or harness file changed after `59cbf7b`. That was false: `tests/mutants.tsv` changed by 28 lines.
  - 1325-16..25 were added, 1325-09 was repurposed, and 1316-84, -97, -98, -99 and 1325-02, -05, -07, -08 were re-anchored.
  - All 19 are `pages.rs` `unit` rows, and the rest of the table is byte-identical to the green gate's.
  - The 05:30Z ruling sent any such change to a second full gate. Ruled (b) at 09:35Z: the 19 rows through the harness's own runner in the container.
- **The 19 changed rows through `tests/mutants.sh`,** on a fresh clone of `b86e16d`: ALL MUTANTS KILLED, each `killed … by: unit`, its expected label, rc 0. The ids:

  1316-84-oscillatorsRead, 1316-97-lineEnd, 1316-98-commentRow, 1316-99-oscComment, 1325-02-underIf, 1325-05-docComment, 1325-07-stringBlank, 1325-08-targetTyped, 1325-09-qualifiedNew, 1325-16-oneString, 1325-17-fieldWidth, 1325-18-unlexed, 1325-19-fourSlash, 1325-20-commentTokens, 1325-21-trailingAccepted, 1325-22-oscTwice, 1325-23-oscDecl, 1325-24-oscOpens, 1325-25-region.

  The command, in the clone:

  ```
  CARGO_BUILD_JOBS=6 RUST_TEST_THREADS=6 TVIBURI_SCRATCH=/scratch/forge/tvi1312-work/w1325/scr TVIBURI_MUTANTS="<the 19 ids>" flock -o ~/.cache/tvi1312-containers.lock tests/mutants.sh
  ```

- **After #154's review, on `2a0d05a`:**
  - `cargo test`: 54 pass;
  - all 101 index unit mutants killed on the host;
  - the stale scan is clean;
  - `held-pages --write`: PASS, index unchanged at `65e66a01…`, inputs `7041b4d8…`;
  - the five plants through `pages-check` on fresh clones, each as before: the head passes, and the others are refused by name;
  - route: 0 failures;
  - the 28 rows new or changed after `59cbf7b`, through `tests/mutants.sh` in the container (the same command, `TVIBURI_MUTANTS` = these ids): ALL MUTANTS KILLED, each `by: unit`. The ids: 1316-84-oscillatorsRead, 1316-97-lineEnd, 1316-98-commentRow, 1316-99-oscComment, 1325-02-underIf, 1325-05-docComment, 1325-06-docBlock, 1325-07-stringBlank, 1325-08-targetTyped, 1325-09-qualifiedNew, 1325-16-oneString, 1325-17-fieldWidth, 1325-18-unlexed, 1325-19-fourSlash, 1325-20-commentTokens, 1325-21-trailingAccepted, 1325-22-oscTwice, 1325-23-oscDecl, 1325-24-oscOpens, 1325-25-region, 1325-26-ifNoBlock, 1325-27-banner, 1325-28-atName, 1325-29-uEscape, 1325-30-charLiteral, 1325-31-blockDirective, 1325-32-ledgerBound, 1325-33-computedBound.

## Backlog

| # | Item | Input | Why it waits |
|---|---|---|---|
| B1 (closed in `401c9d0`) | `ledger_rows` expands a citation's range into page pairs (`(c.first..=c.last)`) before any page bound is checked. A huge forward range would take about 4e9 pairs of memory and time | a LEDGER.jsonl field row with `"citation": "RM0433 p0-4294967295"` | It predates this WO and was found by reading (the adversarial pass, unrun). The ledger is generated by the release from the guards' own Fields rows, and `resolve` refuses a page past the document's last only later. Fix: check `last` against the held page count before expanding, or refuse a range wider than its document |
