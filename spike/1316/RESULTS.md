# TVI-WO-1316 (0): results, each prediction scored

Measured 2026-12-25, 07:52Z to 08:06Z, by `tvi1312` on Furnace (load 27 to 39, from other builders), against `spike/1316/PREDICTIONS.md` (commit `55211bf`). Containers ran through `~/bin/capped-run`, one at a time, under my containers lock.

The trees measured:
- **Citations and P5:** the 54 `source` lines of the MANIFEST that #113's `ci/release.sh all` built, on its merge base `9f18fee`. The files were read in this branch's checkout (`be7fecf`).
- **F33 and the inline Python:** #113's content, whose verdict logic (F28/F30) is not on `main` yet:
  - F33 on `fc97a3e`;
  - the inventory on `67c8d4d` merged with `be7fecf`.
- **Everything else:** `be7fecf`.

No RM0433 text is quoted here. Only counts, line numbers and hashes are.

## Scores

| # | Predicted | Measured | Score |
|---|---|---|---|
| P1 | 2,000-3,000 page citations, within 20% of ~2,450. Bare `p<N>` 70% or more, ranges 5-15%, `Table <n> p<N>` under 5%, `§` counted apart | **3,063** page citations: 2,733 bare `pN` (89%), 327 ranges (10.7%: `pN-N` 257, `pp. N-N` 41, `pN–N` 16, `ppN-N` 9, `ppN–N` 4), 2 `p.N`, 1 `ppN`. `Table N pM`: 178 (5.8%). `§x.y`: 2,711 occurrences, and 1,302 lines carry a `§` with no page | Total **miss** (3,063 is 25% over ~2,450). Bare form hit; ranges hit; `Table` **miss** (5.8%) |
| P2 | 300-800 distinct pages | 537 distinct pages across all documents. By the last document named before a citation on its line: RM0433 646 citations on 377 pages; DS12117 98 citations on 67 pages; no document on the line 2,319 citations on 442 pages | Hit. The 2,319 with no document named are a **finding for the build**: the index must decide each one's document (by its file, or by an explicit name) |
| P3 | A footer on every page, with `<n>/<total>`, in order, no gaps; form feeds agree if present | 133,612 lines, **CRLF** throughout, **no form feeds**. A footer `<n>/3329` beside `RM0433 Rev 9` ends each odd page and starts each even page: 3,325 footers, in order, with **two gaps**, page 105 and pages 354-356. Cited pages 355 and 356 fall in the second gap | **Miss** on "no gaps" and the form feeds. Page ranges are mechanical except at the four footerless pages, whose lines can be bounded only by their neighbours' footers |
| P4 | Under half of ledger and bench rows quote a phrase | Field rows 55 of 1,834 (3.0%); bench rows 13 of 54 (24%). Every field and bench row has a `citation` with a page | Hit |
| P5 | Exactly the three `HOMES` files are prose sources | The 54 sources: 36 `model/`, 8 `tools/tviburi-release/src`, 4 `tools/tviburi-release`, 1 `tools/tviburi-check/src`, 2 `tests/1301`, and the three homes. The only `.md` files are the three homes | Hit |
| P6 | 10-40 A-rows | 47: `0100b` §4 A1-A10, `1300` §8 A1-A6, `1206` §3 A1-A31. The ids repeat across homes, so an A-row is named by its home and number | **Miss** (47) |
| P7 | A one-character prose edit outside the A-rows moves the hash | As is `sha256:ecdc9f00…71baee8`; with line 10's first `the` in `TVI-WO-1206.rm0433.md` §1 made `teh`, `sha256:5edc1686…84085ad`. F17 reproduces | Hit. The after-move half is the build's planted proof |
| P8 | All seven compares byte-identical between host and image; the image adds 1-4 s each; each host run under 2 s | All seven identical; `allowlist.py check` gives "677 rows; allow-list regenerates byte for byte" on both. Host 0.01-0.03 s, image 0.22-0.33 s, so the image adds about 0.2-0.3 s each | Identical and host time hit; image cost **miss**: about a tenth of the prediction |
| P9 | Each parse-failure plant leaves `syntax error` on stderr, which no clean run prints | bash: `runner-class.sh: line 10: syntax error near unexpected token`; awk: `awk: cmd. line:1: … ^ syntax error`. **Both plants aborted their test before any check ran.** spike.sh exited 2 (bash) and 1 (awk) with no ok or FAIL line, so `tests/mutants.sh` read both **ALIVE, not killed** | The sign hit. The verdict is new: these shapes fail safe on #113's harness. F33's false kill needs a parse error inside a check's condition, giving a labelled FAIL. Step 1 plants that shape |
| P10 | The sign is a non-zero `oom_kill` in the scope's `memory.events`, or the kernel's OOM line; the harness reads neither | Run directly, with the harness's cap at 200M on `removed-console`: `capped-run` read back `memory.max=209715200`; `renode.out` ends in `Killed`; the stdout has `renode-exit=1` (the `renode-held` wrapper's exit, not 137); 2 checks FAILED. The clean run: `memory.max` 8G, `renode-exit=0`, no `Killed` | **Partial.** The scope is gone after the run, so `memory.events` went unread. The harness-side signs are `Killed` in `renode.out` and `renode-exit=1`. Whether `Killed` is unique (crash-console's `kill -9` path) is open for step 1 |
| P11 | 55-70 committed `.py` files: 42 `spike/`, the rest `tests/`; classes as listed; none under `tools/` or `ci/` | 58: 42 `spike/`, 16 `tests/`. None under `tools/`, `ci/`, `scripts/` or `.github/`, and no other file has a Python shebang. Classes as predicted. The Renode-monitor scripts are `include @…py` in Renode's own (IronPython) interpreter | Hit |
| P12 | `fixture()`, mutants.sh's two programs, 50-60 predicates, 2-8 others; none in workflows or `ci/` | 49 `-c` and 20 stdin inline programs, and 33 calls of a `.py` file. 62 rows class (a2): inline predicates and their named helpers, aggregated by site. 7 stimulus builders that decide nothing themselves (listed in the inventory). None in `.github/`, `ci/` or `tests/ci/` | Hit, except predicates **miss** (62 rows over 50-60) |
| P13 | Image 3.13.5; host 3.12 or later | Image 3.13.5; host 3.14.4 | Hit |

**A mistake in my own plant, recorded:** my first F33 (b) plant mutated `tests/spike.sh`'s container cap through `tests/mutants.sh`. It read ALIVE and ALL PASS, identical to a clean run. `mutants.sh:101` runs the clean harness (`$here/tests/spike.sh`), so such a mutant takes effect only in a test that runs the tree's own `spike.sh`. The table's five rows on `tests/spike.sh` (MV04, MV05, MV11-13) are all `mutverdict`'s, which does. P10 is from the direct run.

## The Python inventory (R3)

`python-inventory.tsv` beside this file has one row per file or program: where, runs, decides, class. Built read-only by a subagent, spot-checked:
- `mutants.sh:65` and `:94`;
- `rcc.sh:206-208`;
- `gpio.sh:208`;
- `reach.py`'s header.

| Class | Rows |
|---|---|
| (a1) generator | 14 (7 files, 7 call sites) |
| (a2) inline predicate | 62 |
| (b) violation, to port | 2: `tests/mutants.sh:65`, the stale scan (it decides which rows are STALE, counted alive and not run); `:94`, the apply (it builds the tree whose run decides the kill) |
| outside (a), to port | 2: `tests/1309/baselines.py`, and its call at `tests/1300/rcc.sh:208` (it decides the `baselines` case) |
| neither | 95: the 42 `spike/` files (no gate calls one), the extractors (`tests/130[5-7]/extract.py`, `tests/1301/ds12117-*.py`: by hand, no caller), the Renode-monitor scripts (IronPython in the container), and 7 stimulus builders |

**For the architect's amendment:** the stimulus builders fit neither (a) nor (b). They are `fixture()` (`tests/spike.sh:132`), the offset list at `:773`, `i2c.sh:104`, `i2c.sh:274` and `adc.sh:281`/`:305`. The last three run `fields.py` to build monitor write lines, and `adc.sh:305` also asserts the guard's arrays equal the manual's sets. They need a clause, or a port.

## Reproduction

- `spike/1316/measure/citations.sh SOURCES`: P1, P2.
- `spike/1316/measure/compares.sh TREE OUT`: P8, P13.
- `spike/1316/measure/prose-hash.sh TREE OUT`: P7.
- **P3:** awk over the held text: a line matching `(^|[[:space:]])[0-9]+/3329([[:space:]]|$)`, its number in order. The text stays on Furnace, sha256 `8e02c0c0…`.
- **P4:** jq over #113's `LEDGER.jsonl`: field and bench rows whose strings hold a quote opening after a space, `(` or line start, of 9 or more characters.
- **P9, P10:** three temporary table rows in a snapshot of `fc97a3e`, run through `tests/mutants.sh`. P10 was then run directly, with `tests/spike.sh:69`'s `--mem 8G` set to `200M`.
