# TVI-WO-1316 (0): predictions, before measurement

Written 2026-12-25T07:50Z by `tvi1312` on `main` at `be7fecf`. These are committed before any of the measurements below are run. Step 0 started before #113 merged (the architect's note headed 07:00Z, and the ruling headed 07:55Z, read at 07:49Z by this host's clock: "Its step 0 may start now in `spike/`"); the build waits for that merge.

## Seen before these predictions (orientation, not predictions)

- **The work order's own figures:**
  - about 2,450 page citations;
  - one 14-line excerpt (`tests/1203/rm0433-rev9-p2184.txt`);
  - 42 `.py` files under `spike/`;
  - about 55 inline predicates;
  - Python 3.13.5 in the pinned image.
- **`HOMES`:** on `main` it is at `tools/tviburi-release/src/main.rs:357-361`. It holds three homes: `TVI-WO-0100b.rm0433.md` §4, `TVI-WO-1300.rm0433.md` §8 and `TVI-WO-1206.rm0433.md` §3. `READ_DOCS` (`tools/tviburi-route/src/main.rs:26-30`) lists the same three.
  - `docs/work-orders/` holds five `.rm0433.md` files. `0100a` and `1301` are the two that are not homes.
- **F33, already known (not predictions):** both classes read `killed` today (`TVI-WO-1312.FEEDBACK.md` F33, my own finding), and clean runs print `renode-exit=137` on purpose (the work order). F33 is measured on #113's harness (`67c8d4d`'s content), since its verdict logic (F28/F30) is not on `main` yet; so is the inline-Python inventory of `tests/mutants.sh` and `tests/spike.sh`.
- **From `TVI-WO-1312`, my own work:** `tests/spike.sh`'s harness (`t_allowlist`, the `*_CASES` and `t_sub` lines, `fixture()`), `tests/mutants.sh`'s two inline Python programs, and `spike/1312/RESULTS.md`'s F18 table, which classed the predicates VERDICT.

## Predictions

| # | Item | What is run | Predicted |
|---|---|---|---|
| P1 | Citations: forms | Every page-citation form in each file the release reads (its sources, by `HOMES` and the build's file list), counted by a regex per form | The bare `p<N>` is the most common form, at 70% or more of all page citations. The ranges `pp. A-B` and `pA-B` together make up 5-15%. `Table <n> p<N>` is under 5%. `§x.y.z` (a section, with no page) appears too, and is counted apart. The total is between 2,000 and 3,000, within 20% of the work order's ~2,450. |
| P2 | Citations: distinct pages | The same scan: distinct pages cited, with each range expanded | 300 to 800 distinct pages, out of the manual's ~3,300. |
| P3 | Citations: page boundaries | The held text `~/.cache/aet-held/rm0433-rev9.txt` (sha256 `8e02c0c0…`), searched for a footer per page and for form feeds | Every page ends in a footer that holds `RM0433 Rev 9` and the page number as `<n>/<total>`. The page-number lines run 1 to total in order, with no gaps, so a page's line range is mechanical. If form feeds are present, they agree with the footers. |
| P4 | Citations: pinning phrase | Ledger rows (`model/*ledger*` and the like) and bench rows that quote a phrase of the manual beside their page | Under half of the rows carry a quoted phrase. Most carry only the page (and a register or field name). |
| P5 | F17: prose sources | The release's source list, classed prose or not | Exactly the three `HOMES` files are prose. No other `docs/` file is a release source. |
| P6 | F17: A-rows | The A-rows each home defines (`defined()`) | 10 to 40 A-rows across the three homes. |
| P7 | F17: the hash | The release built twice from a copy of `main`: once as is, and once with a one-character typo fixed in a home's prose outside its A-rows | The release hash changes. With the A-rows moved to `model/acknowledged.tsv` and the homes dropped from `HOMES`, the same typo fix leaves the hash unchanged. The move itself changes the hash once. |
| P8 | The seven compares | `t_allowlist`'s compare and the six `regen` checks (`tests/1302`-`1307`), each run on the host and in the pinned image, timed | All seven outputs are byte-identical between host and image. Each in-image run costs 1-4 s more than its host run, mostly container start. Each host run is under 2 s. |
| P9 | F33 (a): a mutated script that does not parse | A mutant made by hand that turns a harness script's `if` into a bash syntax error, and one that breaks an `awk` program, each run through `tests/mutants.sh` | Each leaves `syntax error` on stderr (bash: `syntax error near unexpected token`; awk: `awk: … syntax error`), and a clean full suite prints neither. |
| P10 | F33 (b): a container killed for memory | One case run under a `capped-run` cap set below its need | The sign that no clean run gives is a non-zero `oom_kill` in the scope's `memory.events`, or the kernel's OOM line. The harness reads neither today. |
| P11 | The Python inventory: committed files | `git ls-files '*.py'` and the files with a Python shebang, each classed | 55 to 70 committed Python files: 42 under `spike/`, the rest under `tests/`. Of those under `tests/`: 7 generators, class (a) (`tests/1300/allowlist.py`, `tests/130[2-7]/fields.py`); `tests/1309/baselines.py`, to port; the extractors (`tests/130[5-7]/extract.py`, `tests/1301/ds12117-*.py`), which fit neither (a) nor (b); and the Renode-monitor scripts (`tests/1301/checks.py`, `tests/1309/clocks.py`, `tests/1309/reach.py`), which run inside Renode, also neither. None under `tools/` or `ci/`. |
| P12 | The Python inventory: inline programs | `python3` and `python3 -c`/`- <<` uses in committed shell and workflow files | `fixture()` and `mutants.sh`'s two programs, plus 50 to 60 predicates in the sub-suites. Besides those, 2 to 8 other inline programs under `tests/` and `spike/`, and none in `.github/workflows/` or `ci/`. |
| P13 | The Python inventory: the image's interpreter | `python3 --version` in the pinned image, and on the host | Image 3.13.5. The host has its own Debian/Ubuntu 3.12 or later, so the generators' host and image runs use different interpreters. That is why P8 compares bytes. |
