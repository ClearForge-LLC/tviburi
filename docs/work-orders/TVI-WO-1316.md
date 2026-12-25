# TVI-WO-1316: the suite and the release prove invariants 2 and 3 (the audit's F17 and F19, F18's lean, 1312's F9, R1 and F33)

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` after `TVI-WO-1312`'s #113 merges, named in the kickoff.
**Branch:** `wo/tvi-1316-inv23`.
**Author:** Claude (architect) · **Builder:** `tvi1312`, strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-25. **Cadence:** measure first and post the table on the bus, then go straight on to the build (no stop unless a flag-and-stop condition hits, (architect, 2026-12-25T07:00Z)), then the build in stages (`docs/process.md` §3), ending in **one PR**.

**Why now.** `1312` made CI and the release prove what they claim about mutants, routing and verification. Two invariants are still claimed and not checked:
- **Invariant 2, citations (audit F19, `docs/reviews/2026-11-30-fable-audit.md:52`; `docs/roadmap.md:117`):**
  - about 2,450 page citations, and one 14-line excerpt checkable from the repository (`tests/1203/rm0433-rev9-p2184.txt`);
  - its tie to the held text runs only on Furnace (`tests/1203/rm0433-p2184.sh`);
  - `tests/ci/citations.tsv` is about document names, not pages.
- **Invariant 3, identity (audit F17, `:50`):**
  - work-order prose is a release source. The three `docs/work-orders/*.rm0433.md` homes of the A-rows are read by the release (`HOMES`, `tools/tviburi-release/src/main.rs:355-361` on `main`, `:357-363` once #113 merges: re-read at your base) and route as code (`READ_DOCS`, `tools/tviburi-route/src/main.rs:24-30`). The audit's `:25` and `:589-590` have moved. A typo fix there moves the release hash;
  - the MANIFEST does not name the tools image the release was built and tested in. (The restate files ship since `1300d`.)
- **F18's lean** (`spike/1312/RESULTS.md:59-63`; ruled out of 1312, `TVI-WO-1312.FEEDBACK.md:40`, on #113):
  - amend `RUL-14` to say what is true (R3 below);
  - move the seven generator compares into the pinned image;
  - port `tests/mutants.sh`'s two inline Python snippets into `tviburi-route` (~60 lines; `RESULTS.md:54`).
- **From `TVI-WO-1312.FEEDBACK.md` (on #113):**
  - **F9** (`:71-76`): six sub-suite cases make two checks that share a label or have a non-slug one, so their eight mutant rows are test-level;
  - **R1** (`:80`): the map from suite to file is stated twice in `tests/spike.sh`, in the `*_CASES` lines and the `t_sub` lines;
  - **F33** (`:237-241`): two no-verdict classes still read as kills. One is an awk or bash syntax error in a mutated script. The other is an OOM-killed container; clean runs print `renode-exit=137` on purpose, so that line can't be the sign.
- **Held from `TVI-WO-1310c`'s review, and left with `TVI-WO-1310d`.** Its fence owns two of them (`tools/tviburi-budget`, `tests/1201/test-budget.sh`), and its builder wrote the third's record. Line numbers are at #116's head `646d4f3`; none is on `main` yet:
  - `tests/1201/test-budget.sh:40` sources `runner-class.sh` unguarded;
  - `verdict(&boots, NOT_JUDGED, model)` at `tools/tviburi-budget/src/main.rs:274` has no test or mutant;
  - `TVI-WO-1310.FEEDBACK.md:402` is stale: it says each script reads the model with its own `sed`, which #116's review replaced with `runner_cpu` (`:416`, `:449`).

  This work order does not touch them.

**Grounds:**
- northstar invariants 2 and 3;
- `RUL-09` (e) and (f), `RUL-10`, `RUL-14`, `RUL-15`;
- the audit's F17-F19 and its response;
- `TVI-WO-1312.FEEDBACK.md` and `spike/1312/RESULTS.md` (the F18 table, `:50-57`);
- the held RM0433 Rev 9 text on Furnace (`~/.cache/aet-held/rm0433-rev9.txt`, sha256 `8e02c0c0…`, `tests/1203/rm0433-p2184.sh:9`).

## Architect's rulings (ruled 2026-12-25)

- **(R1)** The excerpt-hash check runs on Furnace as **recorded evidence**: a committed log, pinned by its sha256. CI checks that the log exists and matches the index. It is not a CI gate, because Furnace isn't CI (`RUL-15`).
- **(R2)** F17 moves the release hash and the MANIFEST format (`RUL-09` (e)). That is admitted for **the next release only**, with its notes saying so. No old release is re-tagged.
- **(R3) Ruled (architect, 2026-12-25):** the `RUL-14` amendment below is a draft. **The architect writes it into `docs/architecture.md` in the docs PR that follows this work order's merge, scoped to the test harness, effective from that merge.** Step 0's Python inventory (below) is its input. Don't edit `architecture.md` yourself.

> **What this is.**
> - **(0) Measure first,** with predictions in `spike/1316/PREDICTIONS.md` committed before any measurement:
>   - **Citations:**
>     - every form in a released source (`p373`, `pp. 662-664`, `p371-372`, `Table 7 p131`, `§8.5.10`), counted, with the number of distinct pages;
>     - whether the held text's page boundaries can be found mechanically (page footers, as `rm0433-p2184.sh` uses line numbers);
>     - how many ledger and bench rows carry one phrase that pins the reading.
>   - **F17:** every release source that is prose, the A-rows in the three homes, and the release hash before and after the A-rows move.
>   - **The seven compares** (`t_allowlist`, `tests/spike.sh:476-480`; the six `regen` checks in `tests/1302`-`1307`): wall time on the host and in the image, and whether each output is byte-identical.
>   - **F33:** plant each class on the current harness (a mutated script that does not parse, a container killed for memory), and say what sign each leaves that no clean run prints.
>   - **The Python inventory (R3):** every committed Python file, and every inline Python program, each classed against the draft's (a) and (b) below, with where it runs and what it decides. At least:
>     - the generators `tests/1300/allowlist.py` and `tests/130[2-7]/fields.py`;
>     - `tests/1309/baselines.py`. It decides a case, so it is outside (a) and is to port;
>     - the extractors `tests/130[5-7]/extract.py` and `tests/1301/ds12117-*.py`;
>     - the Renode-monitor scripts `tests/1301/checks.py`, `tests/1309/clocks.py` and `tests/1309/reach.py`;
>     - the inline programs: `fixture()` at `tests/spike.sh:129`, `mutants.sh`'s two snippets, and the ~55 predicates;
>     - the 42 `.py` files under `spike/`.
>     - A file that fits neither (a) nor (b) is listed as such. The architect widens or narrows the draft when writing it.
>   - **Post one table on the bus** (finding, reproduction, fix, cost, what a consumer must change), with the inventory and a staging. **Then go on.** No stop, unless a flag-and-stop condition hits.
> - **(1) Build to the ruling:**
>   - **The citation index:**
>     - one row per cited page: the held text's line range, and the sha256 of those lines;
>     - one excerpt row per ledger row: its page and line range, and the sha256 of the lines;
>     - **no RM0433 text is committed** beyond what is there today.
>   - **CI** (Rust, in `tviburi-release`) refuses a page citation in a released source with no index row, an excerpt outside its page, and a log that is missing, fails its pin, or doesn't cover the index at its current sha256.
>   - **Furnace:** a thin harness under `tests/ci/` runs the same tool against the held text and writes the log (R1).
>   - **F17:**
>     - the A-rows move to a new `model/acknowledged.tsv`, each citing its origin. The three `.rm0433.md` files stay as records, and leave `HOMES` and `READ_DOCS`;
>     - the MANIFEST names the image digest (format 4, R2).
>   - **The seven generator compares run in the pinned image.**
>   - **`mutants.sh`'s two snippets** (the stale scan and the apply) become `tviburi-route` subcommands.
>   - **F9:** label the six cases' checks, and `mutants.sh` reports a multi-check case with no usable label as `needlabel`.
>   - **R1:** one suite table in `tests/spike.sh` that the router parses, in one commit that converts every row. It lands after #116 merges, because #116 also edits `tests/spike.sh`.
>   - **F33:** both classes read `BROKEN`, each with a plant and a mutant.
>
> It is NOT a new release, a change to any guard's behaviour, the budget judge, or `release.yml`'s path or artifact name (`RUL-09` (f): a stop).

## Exit gate

- Every page citation in a released source is indexed and checked in CI. The excerpt hashes are checked on Furnace, with the log committed and pinned (R1).
- Work-order prose is out of the release's identity: an edit to a `.rm0433.md` file leaves the release hash unchanged. The planted edit proves it.
- The seven generator compares run in the pinned image.
- `mutants.sh`'s two snippets are ported into `tviburi-route`.
- The sub-suite checks are labelled, and none of the eight F9 rows is test-level.
- F33's two classes read `BROKEN`, each with its plant.
- Step 0's Python inventory is in FEEDBACK, each file classed, for the architect's amendment (R3).
- `ci/rebuild-tags.sh` still rebuilds v0.1.0-v0.3.0 to their published digests (R2).
- Each new check has a mutant, killed by the check its row names.
- `docs/work-orders/TVI-WO-1316.FEEDBACK.md`, with every prediction scored, a "For the next release's notes" list (the new hash and format 4, R2), and the cost of the index for a future PR that adds a citation. The full CI is green.

## Fences

- **Fence, as ruled:** `tools/tviburi-release`, `tools/tviburi-route`, `tests/ci/*`, `tests/mutants.sh`, `.github/workflows/ci.yml` (of the three new Tviburi work orders, only this one edits it), `spike/1316/`, `docs/work-orders/TVI-WO-1316*`.
- **What the exit gate also needs, per RULING (P1) below:**
  - `tests/spike.sh`'s harness: `t_allowlist`, the suite table (R1), the dispatch. Not the cases' expectations;
  - the `regen` line in each of `tests/1302/timer.sh`-`tests/1307/adc.sh`, in one commit;
  - `tests/1300/rcc.sh` and `tests/1301/gpio.sh`: the labels of the six F9 cases' checks only. `TVI-WO-1314` also edits `rcc.sh` and lands first; merge `main` before this edit;
  - a new `model/acknowledged.tsv`, and no `.cs` file.
- **Not:** the guards, `model/Refusal.cs`, `tools/tviburi-budget` and `tests/1201` (`1310d`), `bench/` (`TVI-WO-1314`), `release.yml`'s path and artifact name, the steering documents.

## Flag-and-stop conditions

- A generator's output in the image differs from the host's.
- The index would need RM0433 text committed beyond a hash.
- A change that would alter a published release's bytes or tag (R2), or a file outside the fence.

## RULING (R3): the draft of `RUL-14`'s amendment, written into `architecture.md` after this work order merges

> **Amended (dated by the architect in the docs PR that follows `TVI-WO-1316`'s merge, and effective from that merge; `TVI-WO-1316`; audit F18; 1312's F18 table). Scope: the test harness.**
> - **(a) Python 3 is the test harness's language for two things only:**
>   - the generators that write a guard's allow-list table from a held-source TSV (`tests/1300/allowlist.py`, `tests/130[2-7]/fields.py`), which run and are compared **in the pinned tools image** (Python 3.13.5);
>   - the inline predicates a case evaluates over a run's output, which run on the host and check the interpreter's version at each suite's start.
>     - **They decide a test case's verdict.** `spike/1312/RESULTS.md` classes them VERDICT, and this amendment says so; (b) does not cover them, because a test case's verdict is not a run's status.
>     - **This is an exception to `RUL-15`,** named here: the run they read is made in the pinned image, and only the predicate over its output runs on the host.
> - **(b) Nothing that decides a release, a run's status or a mutant's kill is Python.** Those programs are Rust (`tviburi-release`, `tviburi-check`, `tviburi-route`, `tviburi-budget`).
>   - **A run's status** is what the consumer's entry point reports for a guarded run (invariant 8, `RUL-12`): the runner's exit code, and `tviburi-check`'s verdict over the run's records.
> - **(c) Harnesses are bash, not POSIX shell.** `tests/spike.sh` is not thin. A harness grows by calling a Rust program, not by adding logic of its own.
> - **(d)** A new Python file outside (a) is a finding in its work order's FEEDBACK.
>
> **Why:** `RUL-14`'s reason is "one more thing to pin and audit". (a) pins the generators, the path that makes the guards' rules, to the image. It leaves the predicates on the host, where porting about 55 arbitrary expressions would cost an evaluator or 55 hand ports (`spike/1312/RESULTS.md:53`). (b) keeps every release, every run's status and every mutant's kill in the language the ruling chose. (c) corrects "POSIX shell": `tests/spike.sh` uses bash arrays and `<<<`, so it is not POSIX shell.

**(P1) Ruled (architect, 2026-12-25T07:00Z): the fence is widened as listed here.** Ordering: 1316's one commit across `tests/1302`–`1307` lands, and 1315 then merges main. Whichever of the two merges second indexes the other's page citations and re-runs the Furnace log. The exit gate as written reaches files outside the fence the scoping gave. The generator compares sit in `t_allowlist` and in six sub-suites, F9's labels in `rcc.sh` and `gpio.sh`, R1's table in `tests/spike.sh`, and F17's A-rows need a home outside `docs/`. The additions above are the narrowest that meet the gate. **The overlap:** `TVI-WO-1315` owns `tests/1302/` and `tests/1303/`. This work order changes one line in each, in one commit, and 1315 merges `main` after it.

## Hot files (shared with `TVI-WO-1315` and the sitting work orders)

- `tests/mutants.tsv`: append only, with ids `1316-01`, `1316-02`, …, with one exception. **F9 changes exactly eight existing rows: C04, C19, H02 and S6b-47 to S6b-51.** Their `expect` column moves from the test to the label their case's check gets, because the exit gate (F9: none of the eight is test-level) needs it. The F33 and `needlabel` changes alter no other row.
- New spike cases go in this work order's own sub-suite file (`tests/1316/`), plus one `*_CASES` line. R1's table conversion is one commit, after #116 merges. 1314 and 1315 merge `main` after it.
- `tests/ci/times.tsv`: append only.
- `model/bench-checks.tsv`: not touched.
- `tools/tviburi-release/src/main.rs`: `TVI-WO-1314`'s "refuted, ruled" verdict commit lands first. Merge `main` before this work order's own change there.
- The citation index: whichever of 1315 and 1316 merges second indexes the other's new page citations, and reruns the Furnace log.

## Working conditions

- **The owner's direction (Scotty, 2026-12-25):** more builders, and larger per-builder chunks ending in one PR. Quality is not traded: the adversarial pass, the reduction pass, mutants and CI all stand.
- **The builders beside this one:**
  - Tviburi: `tvi1300d` (`1310d`), `tvi1313` (`TVI-WO-1314`), `tvi1311` (`TVI-WO-1315`);
  - Aethelgard: `aet3310`, `aet4415`, `aet4419`, `aet5100`, `aet1325`, `aetslc`, `aetver`;
  - Farfield: `far1107`, `far2100`, `far1111`.
- **Furnace:**
  - every container through `~/bin/capped-run`, at nice 10, one at a time;
  - none started while the host has under 16 GiB available;
  - full gates staggered under the suite lock (`flock -o`).
- **The bus:** `~/.cache/aet-bus/<session>.md`, with notes for the architect to `architect.md`. The table is a note there.
- **Push:** mint the token, `chmod 0600` it, push with `gh-write`, then revoke it. Never merge.
