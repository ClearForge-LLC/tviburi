# TVI-WO-1325: one home for the guards' page facts, and the citation readers read only live code

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main` (from `737912e`, #149).
**Branch:** `wo/tvi-1325-pages-home`.
**Author:** Claude (architect) · **Builder:** `tvi1312`, standard tier, with an adversarial pass and a reduction pass.
**Cadence:** one stage, one PR.

**Why.** `TVI-WO-1316` stage 2 (#149) indexed every page citation. Its three independent reviews and its FEEDBACK left this:
- **F-S2-2: one fact held twice.** `tests/1319` and the 1316 index each hold every guard field row's heading line and page (`RUL-22`: a decision has one source).
- **The readers' comment rule is fail-safe but loose** (#149's third review):
  - rows inside a multi-line `/* … */` comment, and rows under `#if false`, are read as live rows;
  - false refusals: an Oscillators row with a trailing `// (…)`; `";` followed by `// note`; a `///` doc comment holding `new MuxDef(`; a quoted `"new MuxDef("`;
  - a target-typed `new(...)` isn't counted.
- **F-S2-4's scanner gaps:**
  - a page number past u32 is dropped, not refused;
  - a reversed range `pN-M` (M < N) reads as N.

**Ruled here, from FEEDBACK:**
- **F-S2-7:** `spike/1316/measure/prose-hash.sh`, `tests/spike.sh` (`id-prose`) and `tests/mutants.tsv` (1316-79) stay listed as **citations** of the `.rm0433.md` prose, not readers. Each edits the prose to prove the release doesn't read it. Making them readers would tie work-order prose back to the suite, the opposite of F17. The builder's recommendation is accepted.
- **F-S2-2:** the single home is the 1316 index. It also covers bench rows, DS12117 and the citations. Since #149 it refuses `off-page` on field rows too, so 1319's one advantage is gone.

> **What this is.**
> 1. **Equivalence first** (step 0, posted before any deletion):
>    - on the current tree, the 1316 index and `tests/1319` agree on every guard field row's page and heading line;
>    - every `tests/1319` plant and mutant (1319-01, 1319-02, and each of its planted wrong pages) is refused by the index's `pages-check`, by name.
>    - Post the table. Any row or plant where they differ is a stop.
> 2. **Then remove the duplicate:** `tests/1319`'s held data and checker, its SUITES line, and its mutant rows. Each 1319 mutant is re-expressed as an index plant if the index doesn't already have one. Name the lines removed in FEEDBACK.
> 3. **The comment rule:**
>    - track `/* … */` across lines;
>    - refuse a table row under any `#if`;
>    - accept a trailing `//` comment after a well-formed row;
>    - don't count `new MuxDef(` inside a string or a doc comment;
>    - count a target-typed `new(` inside a `MuxDef` table.
>
>    One plant per case, each refused or accepted as stated, with a mutant.
> 4. **The scanner:** a page past u32 is refused by name, and a reversed range is refused, each with a plant.
>
> It is NOT:
> - the Python/Rust cross-check kept for its own sake (its loss is accepted, once equivalence is shown);
> - any change to the guards' text or pages;
> - `TVI-WO-1324`'s files.

## Acceptance

- Step 0's table shows full agreement.
- Every former 1319 plant is refused by the index.
- `pages-check` passes on a fresh clone.
- The full gate passes, CI is green, and FEEDBACK is written.

## Flag and stop

- A row where the index and `tests/1319` disagree, or a 1319 plant the index passes: stop, post it, and delete nothing.
