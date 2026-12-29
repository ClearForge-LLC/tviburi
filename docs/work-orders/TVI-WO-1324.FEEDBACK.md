# TVI-WO-1324 FEEDBACK

**What this closes.** What #147's review left, and helpers that print like a check:
1. t_mutstale's nested keep (1323's F2).
2. Three gaps in the pipe lint.
3. `kept.tsv`'s format.
4. A diagnostic that `tests/mutants.sh` counted as a check.

None of these moved a verdict before this WO. Each was a way the suite could say something it didn't mean.

Built on `wo/tvi-1324-keep-lint` from `43c09e3`, with main `bdb15c5` (#150) and `737912e` (#149) merged. Item 4 was ruled (a) on 2026-12-29 at 02:05Z, after the WO's flag-and-stop.

## Item 4's stop, and the survey

The WO says to stop if a `FAIL `-printing helper's line is read by a test's expectation. I surveyed every `print`, `echo` and `printf` of `FAIL ` or `ok ` under `tests/`, `bench/`, `scripts/` and `tools/`. Three hit the stop:
- **`tests/1201/runner-class.sh:22`, `listed_planted`:** seven `budgetlisted-step-*` checks read its `FAIL planted-256-MiB:` line (`tests/spike.sh:224-232`).
- **`tests/1201/test-budget.sh:41`:** `budgetlisted-load-missing` and `-load-syntax` read its `FAIL runner-class.sh did not load`.
- **`tools/tviburi-release` `verify`** (outside `tests/`): t_verify reads about 15 of its `FAIL` lines by text.

In all three, spike captures the line, so it never reaches the log the verdict counts. Each is its suite's or its tool's own reporter.

The one true case was **`tests/1309/baselines.py:123`**:
- Its diagnostics ran inside `rcc.sh`'s `baselines` check eval, and t_sub relays every `^(ok|FAIL) ` line, so each was counted as a FAIL.
- The only row that names it is `S5-12-lckrUnread`, which expects `rcc-baselines` unlabelled. The check's own FAIL kills that row too.

**Ruled (a):**
- Rename only baselines.py's diagnostics.
- Leave the three reporters and their expectations alone.
- A lint refuses a new print outside an allowlist of reporter sites.

(b), renaming them too and rewriting nine checks, was refused.

## What was built

1. **t_mutstale's nested runs drop `TVIBURI_KEEP`.**
   - The nested call is one line, `nested() { env -u TVIBURI_MUTANTS -u TVIBURI_KEEP … "$src/tests/mutants.sh" "$t"; }`, and t_mutstale evals it from `$src/tests/spike.sh`. So a mutant of it reaches the test, and two copies became one.
   - Under a planted `local -x TVIBURI_KEEP`, the new check `nokeep` requires that the definition was found and that nothing was kept.
   - `live-row`, which is never killed, would otherwise be kept.
2. **The lint (`bare()`).**
   - A listing is any grep with an `r`/`R` flag and an `l` flag, so `-Irl`, `-lr` and `-R -l` are caught.
   - grep's words are now read as words:
     - a quoted word is read whole, with escaped quotes;
     - `>&` belongs to its word;
     - an option that takes an argument (`e f m A B C d D`) takes it, bundled or not.
   - So a `-q` inside a pattern (`-x 'a -q'`, `-e -q`) is not a `-q`.
   - `grep -ec x` is a pattern, not a count, so it is no longer exempt, while `--count` is now exempt.
   - The plant gained nine lines. The lint flags exactly its 22 unsafe lines and is silent on the tree.
3. **`kept.tsv`.**
   - Columns are `status run id path bytes`; the run is the nested work's name (`mutants.XXXXXX`).
   - A gzip that cannot write is a `failed` line, with no `.gz`.
   - **Both caps stay on the size before gzip, by choice.** A compressed size is known only after compressing. The raw size bounds the time gzip spends and is the size a reader unpacks to. The WO rules out changing the caps; the mutants.sh comment now says this.
   - New checks: `run` (every line names its run, and each kept line's file is `DIR/<run>/<id>/<path>.gz`) and `failed` (a console set to mode 000).
4. **Helpers that print like a check.**
   - baselines.py's diagnostics now print as `  baselines: …`. On a tree with S5-12's edit, rcc.sh prints those two diagnostics under the prefix and a single FAIL, the check's own. Before, it printed three FAILs.
   - **`tests/reporters.tsv`** lists the 44 reporter print lines under `tests/`, by path and exact text, never by line number:
     - spike's own (check, labelled, t_sub);
     - each guard suite's `check()` and sitting.sh's case dispatch;
     - the CI scripts' verdict lines;
     - `listed_planted` and test-budget.sh:41;
     - boots.sh check's two per-board lines;
     - t_labelrecord's planted log.
   - The new spike test **`reporters`** has two checks:
     - `prints` refuses any print not listed, and any entry no longer in its file;
     - `printplant`:
       - a listed site passes;
       - a helper's twelve prints are each refused: Python, shell and Rust; each quote; a first or later argument; after a `\n`. Two greps beside them pass.
       - a new print in a listed file is refused, by name;
       - a listed line appearing twice is refused;
       - an entry for no line is refused.

### Mutants

There are 14 new rows, 1324-01 to 14, and every one is killed by its own label:

| Rows | Killed by |
|---|---|
| 01 | mutstale:nokeep |
| 02 to 06 | pipes:lintplant (listing, -ec, --count, quoted words, -e's argument) |
| 07 | keep:run |
| 08 | keep:failed |
| 09 | keep:total |
| 10 and 13 | reporters:prints |
| 11, 12 and 14 | reporters:printplant |

- The new lint stranded 1323-05/08/09/10. Each is re-anchored with its property kept, and all are killed by `pipes:lintplant`.
- All 36 rows of 1322-1324 were killed on 9f5683f. After the later fixes, the 17 lint and print rows, 1324-01 and S5-12 (still killed by `rcc-baselines`) were run again. The gate runs every row.
- Every anchor in `tests/mutants.tsv` occurs exactly once.

## Misses of mine

1. **1324-01 was ALIVE.** I put the `-u` in t_mutstale's body. mutants.sh runs the harness's own spike.sh, so a mutant there never reaches the run; I had a note on exactly this trap. The fix is the `nested()` read from `$src`.
2. **My survey missed `tests/1300/boots.sh:84` and `:100`** (Python `print('FAIL …')`). The survey regex wrote the quote as `\x27` inside an ERE, which ERE does not read as a quote. The lint's own pattern found them, and I posted the miss before listing them.
3. **The adversarial pass found that my first `prints()` missed most print forms**, the f-string among them, which is how baselines.py would likely be written today. It also missed a single-space `ok `, and let one entry hide an identical second line. All are fixed and planted (S1-S3 below).
4. **My first token reader lost two forms the old `bare()` caught:** `>&2 -q` and an escaped quote (S4). Both are fixed and planted.
5. **`tests/ci/route.sh` passed with four mutant rows stranded.** A script that counts every anchor caught them. Route does not scan every row's anchor, so that scan was mine to run.

## Findings

- **F1. `bare()` listings still unread:** `--recursive`, `--files-with-matches`, `-rL`, `egrep -rl` and `git grep -l`. None is in the tree.
- **F2. `bare()` over-flags (it fails safe):**
  - the `r`/`l` lookaheads are not tokenized, so `grep -x 'a -r -l' f | grep -q .` is flagged;
  - `grep -- -q` and `grep a\ -q` are flagged too.
- **F3. Backtracking is quadratic, not catastrophic.** A line of 20000 `grep ` words took 5.2 s; every other pathological line tried took about 0.01 s. A grep error exits 2, which fails the check (`[ $? = 1 ]`).
- **F4. A line grep cannot see what a print prints from a heredoc or a variable** (`echo "$F x"`). t_reporters' own plants rely on that.
- **F5. A reused `TVIBURI_KEEP` holding an old four-column `kept.tsv`** sums the wrong column, so the total cap is off. CI's directory is fresh per job.
- **F6. The mode-000 plant assumes the run is not root.** As root, gzip would succeed and `failed` would fail (closed).
- **F7. Live acceptance of 1323's upload** is still the next red shard of any PR. Its artifact's `kept.tsv` now carries the run column.

## Adversarial pass

A fresh subagent (Opus), read-only, ran on `43c09e3..29e8a9c`, with experiments on extracted functions and planted trees.
- **No blockers.**
- **Fixed in 478e350:**
  - S1: print forms;
  - S2: `ok ` with one space;
  - S3: entries counted;
  - S4: `>&` and escaped quotes;
  - `|| true` on `bare()`'s own read under set -e, which was missing before this WO.
- **Recorded:** F1 to F6.
- **Clean:**
  - each lint mutant changes the plant list and leaves the tree at rc 1;
  - `keep()` on a planted work dir: five columns, `failed … 19`, the 40 MiB file skipped, the `.gz` paths;
  - nothing else reads `kept.tsv`;
  - no expectation reads baselines.py's lines;
  - `prints` fails closed, never matches itself, and reads no file as binary;
  - no function-name collision;
  - route, scheduling and the inventory are unaffected.

## Gate

The full pre-push gate ran once on `39c998d`, under the suite lock, from 02:42:12Z to 07:05:12Z on an Intel Core Ultra 7 265K. Every step passed:

| Step | rc | Time | Result |
|---|---|---|---|
| `tests/ci/route.sh` | 0 | 20 s | 778 tracked files, 151 documentation, 0 failures |
| `tests/ci/shard.sh 1 1` | 0 | 15291 s | 628 cases and 1206 mutants, both exit 0; 1834 of 1834 planned recorded |
| test-budget | 0 | 172 s | ALL PASS; `planted-256-MiB` refused by `budget` |
| ci-memory | 0 | 161 s | medians main 757576 KiB, branch 759322 KiB (+1.7 MiB); one branch boot outside its window, left out, as the script does |
| build-release, then ci-enforcing | 0 | 135 s | ENFORCING PASS; the plant refused in three guards (34 instances, 0 problems) |
| pages-check (#149's CI step) | 0 | 1 s | PAGES PASS, in `capped-run` (memory.max 8 GiB, swap 0) |

- None of the shard, ci-memory or enforcing logs has a bash `ignored null byte` warning.
- **The keep** (the gate sets `TVIBURI_KEEP`, as CI does):
  - 1202 lines, all `kept`, totalling 5301374 bytes before gzip;
  - every line has the five columns;
  - all come from t_mutverdict's 28 nested runs (24 ids, among them #149's `plainrow`);
  - t_mutstale kept nothing. 1323's gate kept 9 of its files.
- Main `737912e` (#149) was merged after the passes, as ruled at 02:45Z, with no conflicts. One comment changed with it: #149's verdict comment in `tests/mutants.sh` named baselines.py as a helper that "may begin `FAIL `", and now says that was until this WO (`39c998d`). Before the gate, the nine tests this WO touches passed on the merged tree (41 ok).

## Reduction pass (diff)

A fresh subagent, read-only, ran on `43c09e3..29e8a9c`.
- **Applied:** the comment on baselines.py's print, which restated `tests/reporters.tsv`'s header.
- **Kept:** `--exclude='*.md'` in `prints` (docs are not prints).
- **Reported, not removed:**
  - the regex fragments `bare()` repeats. Eight anchored rows sit on them, and the definition must stay one line;
  - the `[ -n "$own" ] && [ "$(wc -l <<<"$own")" = 1 ]` guard, written four times; a helper would be a new layer;
  - the 14 identical `check()` entries in `tests/reporters.tsv`, keyed by path.
- `keep()`'s three printfs became one, and t_mutstale's two nested calls became one `nested()`.

Reduction pass (diff): −0 net lines (a trailing comment) · 1 duplicate removed · 0 dead paths removed · 0 protected kept · 3 findings above (reported only)

## Release notes

- A failed shard's `kept.tsv` names each line's run, and lists a file gzip could not write as `failed`.
- t_mutstale's nested runs keep nothing in a failed shard's artifact.
- The pipe lint reads grep's words: it catches more listings and no longer flags a `-q` inside a pattern.
- A line under `tests/` that prints `FAIL ` or `ok ` must be a listed reporter (`tests/reporters.tsv`), so a helper's diagnostic can no longer count as a check.
