# TVI-WO-1316 FEEDBACK

## (0) Measure (2026-12-25, 07:50Z–08:10Z; branch head `8431e12`)

The predictions are `spike/1316/PREDICTIONS.md` (`55211bf`). The measurements are `spike/1316/RESULTS.md` and `spike/1316/python-inventory.tsv`, with the commands under `spike/1316/measure/`. No ruling came on Q1–Q3, so their defaults stand: a `§` with no page is not indexed; an unnamed citation is its file's document; a page with no footer takes its neighbours' range.

## Stage 1 of 2 — S1 (the `mutants.sh` ports, F33), R1 and the 1302–1307 compares

Stage 2 (F9's labels and `needlabel`, F17, the citation index and its Furnace log) waits on TVI-WO-1314's `rcc.sh` and `tviburi-release/src/main.rs` commits reaching main, and comes as a second PR from main.

### Rulings quoted

- **Q4 (architect, 2026-12-25T10:22Z, on the bus to `tvi1312`):** "Q4: (i). Delete S7-01, S7-14 and S7-15. Their successors are appended, and FEEDBACK maps old to new. This is a ruled exception to the hot-file rule, these three rows only. Quote it in FEEDBACK."
  - S7-01-staleSkip → 1316-01-staleOnce: a row whose old text is not in its file exactly once is STALE.
  - S7-14-mutantWriteOrder → 1316-07-applyWrite: the edit is written over the file, never emptying it first.
  - S7-15-staleUnreadable → 1316-02-staleUnreadable: an unreadable file is STALE for that row alone.
- **The F33 CI risk (same note):** "accepted as you stated it. If `mutverdict` goes red for that cause alone, take the counter-file plant, and say so in FEEDBACK."
- **Q5 (architect, 2026-12-25T11:10Z):** "open the PR now with S1 and the 1302-1307 compares as TVI-WO-1316's first stage. FEEDBACK names it stage 1 of 2, and what stage 2 waits on (1314's commits on main). I'll review and merge. Stage 2 comes as a second PR from main."
- **Q6 (same note):** "R1 is done as built (935c81c). The router keeps reading the list's output. FEEDBACK corrects the 1312 R1 claim, citing `tests/ci/common.sh`'s `cases_list`. A second way to state the list is refused for the reduction pass's reason."

### Findings

- **F1 · The port is stricter than the Python it replaces** · `tools/tviburi-route` `unescape`, `stale` · limit · The table's text fields used Python's `unicode_escape`, which takes every Python escape. In practice the table holds only four: `\n` (401), `\\` (35), `\t` (14) and `\"` (6). The router takes those four. Any other escape, or a trailing backslash, makes the row STALE, in its old text or its new. A row short of fields is `tests/mutants.sh`'s own bad-row refusal (exit 2), as before. Before, a bad escape in a new text reached the apply and aborted the run. Now the scan reports it, and an apply can fail only by I/O. Equivalence was checked before the Python was deleted: both scans over all 971 rows gave the same output (empty), and all 971 mutated files were byte-identical, with their modes kept. · No decision.
- **F2 · `Killed` and exit 137 are not an OOM's sign** · `tests/spike.sh` `t_crash`, `t_crash-console`, `t_crash-runner` · limit · A clean `crash-runner` prints a bare `Killed` in its `renode.out`, and `crash.stdout` holds one too (measured 2026-12-25T09:56Z). So the harness cannot tell a kernel's kill from the cases' own. F33's sign is the kernel's count, `/proc/vmstat oom_kill`, read before and after each mutant's run. · No decision.
- **F3 · A host-wide OOM count is shared by nested runs and other jobs** · `tests/mutants.sh` `invalid()` · limit · `mutverdict`'s `oom` row is a real OOM inside every run of `mutverdict`. Without accounting, every row whose tests include `mutverdict` read BROKEN (measured: 1316-09 and 1316-10, 10:14Z). Each run now records its own rows' count in `oom-counted`, and an outer run subtracts its nested runs'. Another job's OOM on a shared Furnace still reads BROKEN, which is not a kill, so it fails safe. CI's runners are unshared. · No decision.
- **F4 · The OOM plant's CI half is unmeasured** · `tests/spike.sh` `t_mutverdict` (`oom`) · limit · On CI the row caps `pwr.sh`'s container with `podman run --memory 200m --memory-swap 200m`. Nothing in the repo used `--memory` on a runner before. If CI's rootless podman refuses it, the row reads "its container did not run", and the ruled fallback (above) applies. · Decision: ruled 10:22Z.
- **F5 · The image's awk is mawk** · `tests/mutants.sh` `invalid()` · limit · mawk's compile errors do not always say "syntax error" (`awk: line 1: missing ) near }`), and dash spells it "Syntax error". So the parse sign is one anchored form per parser, each measured: bash and dash `[Ss]yntax error` after `NAME: [eval: ][line ]N: `; mawk `awk: [FILE: ]line N: `; gawk, the host's, its caret line. The anchoring matters: a nested run's BROKEN line quotes a sign mid-line, in a file `outs()` scans. · No decision.
- **F6 · The apply's failure has no plant** · `tests/mutants.sh` (`rt … apply … || … exit 2`) · limit · Once the scan has passed a row, its apply can fail only by I/O (a full disk, a container that does not start). Nothing plants that cheaply, so the line has no mutant. Without it, `set -e` would still stop the run, unnamed. · No decision.
- **F7 · `mutverdict` and its rows weigh more than `times.tsv` says** · `tests/ci/times.tsv` · limit · Its three new plants (two parse shapes and a real OOM) take it from 26 s to 67–81 s on Furnace. `times.tsv` is append-only, so the old weights stand, and the shards' balance moves until it is re-weighed from CI's own times. The new rows' weights are measured. · No decision.
- **F8 · F9's `needlabel` waits for its labels** · `tests/mutants.sh` · process · Refusing a row with no label on any case that makes several checks, as F9 recommends, turns the eight F9 rows WRONG until their cases are labelled. So it lands in the same stage as the `rcc.sh` and `gpio.sh` labels, after TVI-WO-1314's `rcc.sh` commit reaches main. · No decision.

- **F9 · R1's premise was wrong, and the mistake was mine** · `TVI-WO-1312.FEEDBACK.md` R1; `tests/spike.sh` · process · 1312's R1 said `tools/tviburi-route` parses the `*_CASES` lines. It never did: the router reads `tests/spike.sh`'s `TVIBURI_TESTS=list` output (`tests/ci/common.sh` `cases_list`). R1 is one table, `SUITES`, from which each case's test name, its place in the acceptance group and its `t_sub` wrapper derive (`935c81c`, −23 lines). Only the order of one case moves: `afcheck`, now ahead of the RCC cases. The 586 names are otherwise the same list, in the same order. (Stage 1 then adds `harness-parse` and `harness-suites`, at the end of the acceptance group.) · Decision: ruled, Q6 (i).

- **F10 · The adversarial pass (a fresh agent, read-only, on `67bb053`) found eight; six fixed** · `tests/mutants.sh`, `tests/spike.sh`, `tools/tviburi-route` · defect, fixed unless said ·
  1. **A false kill:** bash's unclosed quote, `$(` or backtick prints only `unexpected EOF while looking for matching`, with no "syntax error", in 5.2 (the image's and the runners') and 5.3. The parse sign now holds it. Confirmed on both shells. 1316-12.
  2. **R1 dropped a missing suite silently:** with `tests/1308/pwr.sh` gone, the list gave 543 tests and exit 0. The old lines' `set -e` gave exit 2. A row whose file is missing, or whose CASES line is empty, now stops the list (exit 2, naming the suite). Plant `harness-suites`, mutant 1316-11.
  3. **A false kill:** a regen case's bare container that does not start (its podman `Error:`, or a `capped-run` refusal) reached only the sub-suite's output, which the container sign did not read. It now reads `*.sub.txt`, and `t_allowlist` keeps its whole output. Plant `regenbox`, mutant 1316-17.
  4. **Not fixed, a limit:** a stray OOM inside a nested run's window is subtracted by the outer run. On a shared host, another job's OOM during `mutverdict`'s nested rows can turn a WRONG into a kill, for the rows that expect `mutverdict` or `mutstale`. CI's runners are unshared, so the gate is not exposed. Telling a planted OOM from a stray one would need the nested run to report which of its rows it expected to OOM, a mechanism for a Furnace-only case.
  5. **A false BROKEN, which fails safe:** bash's run-time arithmetic error says "syntax error" in 5.2 ("arithmetic syntax error" in 5.3), and a real kill can pass through one (an emptied value in `$((…))`). Lines naming `error token is` are now no sign (`notparse`). mawk's `regular expression compile failed` still matches, at compile time or run time alike.
  6. **The texts crossed argv:** `capped-run` scans every argument, so a row whose text began `--memory` would have been refused at apply, on Furnace only. `apply` now takes the table and the row's id, and reads the texts itself.
  7. **Not fixed, fails safe:** a row whose file has CRLF line ends, or whose path is absolute, reads STALE or ALIVE where the Python matched or wrote elsewhere. No row has either today: all 978 rows unescape identically, and no mutated file holds a CR.
  8. **Coverage:** each parser's alternative is now held by `harness-parse` (bash, dash, mawk, gawk, run-time), with mutants 1316-12 to 16, rather than by plants alone. Still without a mutant: the nested OOM accounting (equivalent inside a nested run), the use of `notparse` in `invalid()`, and `capped-run`'s refusal lines (no `capped-run` on CI).

- **Reduction pass (diff): −12 net in the router · 3 removed: `io_name` cut to the one name anything reads, the short-row branch (unreachable behind `mutants.sh`'s bad-row check) and a stale comment · 1 duplicate removed earlier in the stage (R1's two copies of the suite map, −23) · 0 protected kept · 2 findings below.** By a fresh agent, read-only.
  - **Kept, documentation:** the `SUITES` table's third column (each row's work order and guard) is read by nothing. It says what each suite is, at the one place a new suite is added.
  - **For a later pass:** the seven compares repeat one recipe, `container -v "$src:/repo:ro,Z" "$IMAGE" python3 -I /repo/…`. A shared helper would be a new layer, not a removal, and the six sub-suites each define their own `container()`.

### S1's evidence (Furnace, under the suite lock)

- CI shard 7 of 11 on `8bafe18`, from a shared clone (10:22:11Z–10:43:41Z, load 16–22): 53 cases pass, and 90 of 90 mutants are killed by their expected checks, so neither new sign misfired. Its record is 143 of 143 planned. The OOM count moved 17 to 19 over the shard, and nothing read BROKEN.
- On `e07585d`, 10:43:41Z–10:45:13Z: `tests/ci/route.sh` passes, inventory 0 failures. `allowlist`, the six `regen` cases (now in the image) and `mutverdict` pass, and TM31, DM33, US29 and AD44 are killed by their `regen` cases.
- On the stage's final tree (`daf7574`'s, since squashed, whose `tests/` and `tools/` are this PR's head's; 11:10:36Z–11:18:47Z, load 17–19): `route.sh` passes (17 router tests, inventory 0 failures). `mutstale`, `mutverdict` (parsecond, awkparse, regenbox and oom each BROKEN by its own sign) and `harness-parse` pass. 1316-01 to 1316-17 and MV01 are each killed by their own expected check. An earlier run on the same rows read 1316-07 STALE (the `apply` rewrite moved its anchor, re-anchored) and failed `mutverdict` on the plant order, so its `mutverdict` kills were vacuous. Both were fixed and the rows rerun. Every 1316 row's anchor was once in its file. That check covered only the 1316 rows, and MV08 went STALE on CI (F11).
- Not run here: `test-budget.sh`, which was red on this host for the 1310c-F1 reason (ruled 07:55Z: CI judges). CI's eleven shards are the full gate.

### The review of #123 (architect, 2026-12-25T12:05Z), fixed in one push

- **Confirmed by the review:**
  - The port's equivalence over all 1003 rows (CRLF is better: CRs are kept).
  - Table hygiene, and R1's list (586 to 588 names, the order kept but `afcheck`'s).
  - The fence.
  - `--memory 200m` works on CI: shard 8's `mutverdict` read `BROKEN oom`. So F4's counter-file fallback is not needed.
- **F11 · `MV08-container` went STALE: CI's shard 6 was red, job 160067639507** · `tests/mutants.sh` (the container sign), `tests/mutants.tsv` (MV08) · defect, fixed · Folding `capped-run`'s refusal into the container sign's pattern removed MV08's anchor, `'^Error: .*'`. My "every anchor once" covered the 1316 rows alone.
  - `'^Error: .*'` is its own `outs` call again, byte for byte as MV08 anchors it, and the refusal has a second call. MV08 is not edited.
  - 1316-17 is re-anchored on the `Error:` call's `*.sub.txt` include, which `regenbox` plants. The review asked for the refusal's call. But no plant on CI can make a `capped-run` refusal, so a row there would survive.
  - The stale scan over the whole table (`tviburi-route stale tests/mutants.tsv`, 987 rows, on this push's tree) prints nothing.
- **F12 · A doubled tab shifted a row's fields** · `tests/mutants.sh:80` (`read`, tab IFS), `tools/tviburi-route` (`stale`, `apply`) · defect, fixed · bash's `read` collapses an empty field, and the router splits by position. So one row read as two different edits. `stale` now reports a row of other than six fields, or with an empty one, as malformed, by name. Plant `shift-row` (`mutstale:scan`), mutant 1316-18.
- **F13 · A run-time arithmetic line hid a later parse error** · `tests/mutants.sh` `outs()`, `invalid()` · defect, fixed · `notparse` filtered after `outs`' `head -1`. So an `error token is` line found first emptied the sign, and a real parse error behind it read as a kill. The filter now runs inside `outs` (and on the mutant's log) before `head -1`. Plant `parselate` (the arithmetic line, then the parse error, in one output) kills 1316-19, the filter moved back after `head`. Plant `arithonly` (the arithmetic line alone, before a check that fails on its own: a kill) kills 1316-20, the filter dropped. My first 1316-19 dropped the filter instead of moving it, and survived: `parselate` still read BROKEN, on the arithmetic line.
- **The review's evidence (Furnace):**
  - 12:01:50Z–12:30:03Z, on this push's tree but for the `arithonly` plant and rows 1316-19 and -20: `route.sh` green, and `mutstale`, `mutverdict`, `labelrecord`, `harness-parse` and `harness-suites` pass. All 38 harness rows were run, MV01–13, RH01, LR01–05 and 1316-01 to 18 each killed by their expected check. 1316-19 (my first version) survived, as F13 says.
  - 12:30:39Z–12:36:52Z, on this push's tree: the whole-table stale scan prints nothing over 988 rows, `mutverdict` passes (`parselate` BROKEN, `arithonly` killed), and MV08, 1316-19 and 1316-20 are killed by `mutverdict:mutverdict`.
- **F14 · Limits (no fix)** · `tests/mutants.sh` `invalid()` ·
  - The parse sign misses a script path with a space, and `mawk:` called by that name. The repo has none of either today.
  - F10.4's nested-window OOM subtraction reaches only the harness's own rows: those that expect `mutverdict`, `mutstale` or `labelrecord`.

## For the next release's notes

- `tests/mutants.sh`'s stale scan and apply are `tools/tviburi-route`'s: no Python decides a mutant's kill.
- A mutant whose shell or awk does not parse, or whose run the kernel OOM-killed, reads BROKEN.
- The seven generator compares run in the pinned tools image.
- Stage 2: MANIFEST format 4. Its `image` line names the tools image's digest, read from `tests/spike.sh`'s one `IMAGE=` line, which is no source.
- Stage 2: the release hash moves. `cites.rs`, `pages.rs` and `model/acknowledged.tsv` are new sources. The three `.rm0433.md` homes are no longer sources, so a work order's prose no longer moves the hash (F17).
- Stage 2: every page citation in the release's sources, and every ledger row's excerpt, is indexed in `tests/ci/pages.tsv` and checked in CI against a Furnace run's pinned log.

## Stage 2 handoff (parked 2026-12-27T00:4xZ, the owner's cut to three builders)

- **Local head:** d7bd348's successor (this section), on `wo/tvi-1316-stage2` in `/scratch/forge/tviburi-1316`. Not pushed;
  no token held. Main has #130 (f21c121) and #131 (a1aeb76) since; neither is merged in yet.
- **Done (local):**
  - the predictions and P14-P20's results;
  - gpio.sh's F9 labels;
  - the index (`cites.rs`, `pages.rs`, `pages-hand.tsv`, `held-pages.sh`, the ci.yml step);
  - `model/acknowledged.tsv`;
  - `needlabel` for plain labels, with its harness plants;
  - mutants 1316-21..55, 62 and 63;
  - C04 and C19's expects;
  - the `pp` list scan.
- **Next:**
  1. Merge origin/main.
  2. Apply `/scratch/forge/tvi1312-work/w1316/after-1314.patch` (F17, MANIFEST format 4, the route change, rcc.sh's F9
     labels, P6's range row) and `after-1314-citations.patch` (F17 makes the three `.rm0433.md` files documentation again:
     30 citation rows, 4 dropped; the inventory read 0 failures on the trial). Append mutants 1316-56..61
     (`w1316/main-mutants.tsv`).
  3. Run `tests/ci/held-pages.sh` for real (the index changes: Flash.cs now cites pp. 226-229), and commit `pages.tsv`,
     `pages.log` and its pin.
  4. FEEDBACK: the 58 citations reviewed, the off-page and no-heading counts, the guard WO for wrong pages, P14-P25 scored
     (P20, P21 and P23 missed), the index's cost, the next release's notes, the reduction line, and the review notes in
     `w1316/review-notes.md`.
  5. `route.sh`, `shard.sh 1 1` and the budget; then one push and the PR.
- **Open question for the architect:** `spike/1316/measure/prose-hash.sh` edits `TVI-WO-1206.rm0433.md`, in a copy of the
  tree: it is the planted-edit proof, run by hand on Furnace and in no CI job. The patch lists it as a citation rather than
  make that file code again. Posted on the bus on 12-26.

## Stage 2 of 2: the citation index (invariant 2), F17 and format 4, F9's labels (resumed 2026-12-28)

**Rulings quoted:**
- Q7, Q8 and Q9 (2026-12-25T14:30Z): the defaults stand. A wrong clause-rule document gets an `attribute` row; an excerpt no rule finds gets a `range` row, marked `no-heading`.
- Resumed 12-28T17:50Z: "Merge origin/main … Then build to the WO without a stop unless a flag-and-stop hits."

**Built:**
- **The index:**
  - `tools/tviburi-release/src/cites.rs` (the scanner and page bounds) and `pages.rs` (`pages [--write]` on Furnace, `pages-check` in CI);
  - `tests/ci/pages-hand.tsv` (20 default, 18 attribute, 101 range rows);
  - the generated `tests/ci/pages.tsv`, and `pages.log` with its pin, from `tests/ci/held-pages.sh`;
  - the `enforcing` job's step.
  - The last run gave 555 pages and 1,898 excerpts (1,834 field, 64 bench): 0 `off-page`, 101 `no-heading`.
- **F17:** the A-rows are in `model/acknowledged.tsv`, and the release reads no work-order prose. `READ_DOCS` and `HOMES` are gone, and the three `.rm0433.md` files route as documentation. `t_identity`'s `id-prose` case holds this in CI (one word changed: the same hash).
- **Format 4:** the MANIFEST's `image` line.
- **F9:** the six cases' checks are labelled (`rcc.sh`, `gpio.sh`). `needlabel` refuses a row on a multi-check test with plain labels, in the verdict, the shard's `plain` record and the aggregate. The eight F9 rows now name labels.
- **Mutants:** 1316-21..79, less 1316-74, which the reduction pass removed.

**Scored:** P14-P28 are scored in `spike/1316/RESULTS-2.md`.
- Missed: P20 (the size), P21 (its wording), P23 (twice) and P26 (ADC_CR drawn twice). Each was posted before it was corrected.
- P24 hit on its table; the merge's six rows are F-S2-1 below.

**Findings:**
- **F-S2-1 (flagged 12-28; ruled (a) at 18:20Z, fixed):**
  - F9's rule refuses six rows that #130 brought. `rcc-stuck`'s second check is labelled `stuck-revy (TVI-WO-1314 R-c)`, and `pwr-flashvos3`'s `flashvos3-at (TVI-WO-1314 P1)`; neither is a slug.
  - Labelling them needs `rcc.sh` beyond the six F9 cases and `tests/1308/pwr.sh`, both outside the fence.
  - Measured, each fails one check: BS01 `stuck`; BS03, C01 and C02 `stuck-revy`; PW21 `flashvos3-at`; PW26 `flashvos3`.
  - **The widened fence, as ruled:** the labels only of those four checks, in `tests/1300/rcc.sh` (`stuck`, `stuck-revy`) and `tests/1308/pwr.sh` (`flashvos3`, `flashvos3-at`). The parenthetical moved after the colon; no check's body or expectation changed. The six rows now name the labels above. (b), an allow-list, was refused.
- **F-S2-2 (reduction, out of fence): `tests/1319` and this index hold one fact twice,** each guard field row's heading line and page.
  - All 1,754 rule-placed rows agree on the line.
  - 67 of the 80 hand `range` field rows start where 1319's `form` or `name` rule finds them, so only 13 need a hand.
  - One home would be this index, which also covers bench rows, DS12117 and the citations. That would remove about 2,000 lines of `tests/1319` and two mutant rows. The cost: a refusal of `off-page` on field rows (1319 fails where this index only marks), and the loss of the Python/Rust cross-check.
  - **Decision needed (architect, after the merge):** the proposed single home is this index. `tests/1319/` is not edited in this PR, as ruled.
- **F-S2-3 (the adversarial pass, fixed):**
  - **Three DS12117 citations read as RM0433.** The clause rule reads one line: RCC.cs:86 and :1135, and GPIOPort.cs:46. Each named its document on the line before, and each now has an `attribute` row. Every other default-resolved citation below a DS12117 line was read, and it is RM0433.
  - **The log covers the excerpts' inputs.** It now names `inputs sha256:` over each ledger row's placing fields and the rules (`cites.rs`, `pages.rs`), so a moved row or rule is refused in CI.
  - **`off-page` reads the document,** and a `range` row must give a page its row cites.
  - **Tests and mutants** cover the guards that had none: 1316-65..78.
  - **F17 is in CI:** `id-prose`, and 1316-79.
- **F-S2-4 (backlog, the scanner):**
  - A page number past u32 is dropped, not refused, and a reversed range `pN-M` with M < N reads as N.
  - `p` and a no-break space, an em dash range, `pp. N; M`, `pp. N and M`, and "page N" are not scanned.
  - None occurs in today's sources.
  - A citation whose document is named only on an earlier line takes the file's default: in a file that cites both documents, add an `attribute` row.
- **F-S2-5 (backlog):**
  - The index's `held` sha is held to the log, not to `HELD`.
  - A `default` row counts as used even when every citation it covers has an `attribute` row.
  - The log's `held` lines repeat the index's. Both are only open to a forged log, and the pin already shows any change.
- **F-S2-6 (backlog):** folding `needlabel`'s two arms (`tests/mutants.sh:156`) needs MV03's anchor moved, which is another WO's row.
- **F-S2-7 (decision needed, at review; open since 12-26):**
  - `spike/1316/measure/prose-hash.sh` is listed as citing `TVI-WO-1206.rm0433.md`, which it edits in a copy of the tree. `tests/spike.sh` (`id-prose`) and `tests/mutants.tsv` (1316-79) are now listed on the same terms.
  - **Recommendation:** keep all three as citations. Each edits the prose to prove that the release does not read it, and none feeds it to the release or the router. Making them readers would make the three `.rm0433.md` files code again, which ties work-order prose back to the suite, the opposite of F17.
  - Left as it stands on the branch, as ruled.
- **F-S2-8 (the full gate, 12-28; ruled (d) at 23:10Z, fixed): F9's verdict counts a helper's diagnostics as checks. P24 missed.**
  - **The gate:** a CI-shaped merge of `693c079` into `adbaab8`.
    - `shard.sh 1 1`: 626 cases pass; 1,152 mutants killed and 1 WRONG, `S5-12-lckrUnread` (expects `rcc-baselines`).
    - Aggregate: 0 failures. `test-budget.sh`: ALL PASS.
  - **The cause:**
    - `tests/1309/baselines.py:123` prints `FAIL <guard>` diagnostics inside the one check's eval.
    - In the mutant's run, the verdict's `count` reads them as checks (c=3), and plain (`gpioPortA` is no slug).
    - The new clause `(c > 1 && plain) ? "needlabel"` fires on it; main's clause needed `!plain`.
    - The clean run makes one check, so the record and the aggregate cannot see it.
  - **The class:** re-judged offline over all 1,153 saved logs, S5-12 is the only verdict that changes.
  - **Options posted:** (d), the clause requiring an `ok` line, which is recommended, inside the fence and matches main on 1,153 of 1,153; (a) `baselines.py`; (b) relabel and change a ninth row; (c) drop the clause.
  - **Ruled (d), applied:** the clause is `(c > 1 && plain && ok)`, and 1316-53's old text follows it. A diagnostic is never an `ok` line, so an `ok` beside a failure proves two real checks.
  - **Why the gap is acceptable:** a plain test whose mutant fails every check escapes the verdict. CI's clean-run `plain` record and `--unlabelled` refuse that row anyway, over every shard.
  - (a), (b) and (c) were refused: (a) and (b) cross the fence and fix one case, not the class; (c) contradicts the WO.
- **Backlog (F-S2-8, no code here):** helpers that print diagnostics beginning `FAIL ` inside a check's eval (`tests/1309/baselines.py:123`) are a class that fools any line-counting verdict. A later WO can rename those prefixes.
- **Red 1 (carried from stage 1, unchanged):** `tools/tviburi-route/src/main.rs:266`'s `_ => continue` in `stale` is unreachable.

**The index's cost for a future PR:**
- A PR that changes any of these must run `tests/ci/held-pages.sh --write` on Furnace (about 10 s, the release build included) and commit `pages.tsv`, `pages.log` and its pin:
  - a page citation in a release source;
  - a guard field row's register, field, bits, section or citation;
  - a bench row's citation;
  - `cites.rs` or `pages.rs`.
- Otherwise CI's `pages-check` refuses, naming what is uncovered.
- A citation in a file that cites both documents may need an `attribute` row. A field heading no rule finds needs a `range` row: the run refuses until it is given, and refuses one that isn't needed.

**Reduction pass (diff):** −12 net · 1 duplicate removed (the index's `held` page count, a copy of `HELD`) · 2 dead paths removed (the write-only `SHARE` column, and the one-use `Source::defaults`) · 0 protected kept · 5 findings above (F-S2-2, F-S2-5's log lines, F-S2-6, and the `--unlabelled` awk and `needlabel` overlap, both kept). The adversarial pass also made `furnace`'s two refusal gates one.


### #149's independent review (12-29 00:10Z): fixed, in the same PR

- **B1, fixed: an excerpt off its cited page is refused, never marked.**
  - `index()` refuses it, naming the page the rule found: `… its excerpt is on RM0433 p414, a page its citation (p417) does not name: refused, never moved`.
  - CI's `check()` refuses any excerpt row on a page its row does not cite, whatever its mark. The `off-page` mark is gone, from the index's format and from the log's count line.
  - The nearest heading only names the error now; it never moves a citation (Q3, as ruled). 1316-68's guard, a range row on an uncited page, became that one refusal, so its row is removed.
  - Plant: bench row R2's `§8.7.20 p414` changed to `p417`, refused by the Furnace run and by CI (PLANTS below).
  - Mutants: 1316-81 (the refusal turned back into a mark) and 1316-82 (CI's refusal dropped).
- **B2, fixed: the guards' computed citations are indexed.**
  - `COMPUTED` names three tables, each read from its release source: `AfTable` (DS12117 Table 9), `Oscillators` and `MuxDef` (RM0433).
  - Each table row is a citation with its own excerpt, found on its cited page alone:
    - an `AfTable` row: a line on its page that begins with the pin (the held text spells some letter by letter, `P C 0`);
    - an `Oscillators` row: NAME's bit heading on PAGE, and §8.5.2's "does not allow programming the NAME bit" on PROSE;
    - a `MuxDef` row: FIELD's heading with its bits, on PAGE.
  - **Why excerpts, not page rows alone:** after the change, every page of Table 9 (p89-100) is indexed, so `PA0:89`→`93` would land on an indexed page and pass. Held to its own page, it is refused.
  - A table not found in its source, or one that reads no row, is refused, so a renamed table cannot read as no citations.
  - The index gained the 9 pages the review named (DS12117 90, 91, 93-99) and 181 excerpts (168 Table 9 rows, 6 oscillator, 7 `MuxDef`). It now holds 564 pages and 2,079 excerpts. No existing row changed.
  - Plants: `PA0:89`→`93`, HSI's §8.5.2 page `341`→`347`, `SPI123SEL`'s `414`→`415`, each refused by the Furnace run and by CI (PLANTS below).
  - Mutants: 1316-83..89 and 91, one per reader, plus the empty-table refusal, the missing source, the own-page search, the letter-spaced pin and the inputs hash.
- **A fourth computed source, found by the survey: ruled (a) at 00:35Z, fixed.** `GPIOPort.cs`'s `Lqfp144` (DS12117 Table 8, `"Table 8 p" + b8.Page` at `:855`, `:860`) is the fourth `COMPUTED` table.
  - Each row's pin must be found on its own cited page.
  - Table 8's text is spaced at random (`P H 2 I / O`; `PC14-` with `OSC32_IN` on the next line; `P I 1 5I / O`). So a line holds the pin when, with its spaces removed, it has the name with no letter or `_` before it, and after it the line's end, `I/O`, or no letter, digit or `_`. The pin numbers are spaced the same way, so they are not used.
  - **Measured on the held text:** by that rule, each of the 168 LQFP144 rows is on its own page, and on no other page of Table 8 (64-88). So a row moved inside 64-88 is caught, not only one moved outside.
  - **Its table too:** a pin's cited page must also hold its table's caption, a line that begins `Table 8.` (or `Table 9.` for `AfTable`).
    - In the held text, every page of 64-88 has `Table 8.` and every page of 89-100 has `Table 9.`.
    - Without the caption check, the outside plant (`68`→`89`) found PA0 on Table 9's p89. The run failed only because the index differed, and a `--write` would have kept it.
    - With the check it is refused by name. Mutant 1316-95.
  - The index gained 168 excerpts and no page, since 64-88 were already indexed through the literal `Table 8 p64-88`.
  - Plants: `PA0:34:68` moved to 69 (inside) and to 89 (outside), both refused (PLANTS).
  - Mutants: 1316-92 (the reader), -93 and -94 (the name's two bounds), -95 (the caption).
- **Coverage, the survey as its record (12-29):** every release source (55) was searched for a page number built at run time (`"p" +`, `p{…}`, `p" + x`, `Select(x => "p" + x)`). The sources are:
  - **the four `COMPUTED` tables** (`AfTable`, `Lqfp144`, `Oscillators`, `MuxDef`), now read;
  - **the allow-list rows' `f.Section + " p" + f.Page`** (DMA, I2C, USART, ADC, DMAMUX, Flash, PWR, SPI, Timer, `RCC.cs:1111`, `GPIOPort.cs:669`, `Refusal.cs:538`'s `AckRow`): the guards' `Fields` tables, from which `main.rs:240` builds the ledger's field rows, each with its excerpt row;
  - **`RCC.cs:275`'s `p.EnablePage`:** literal text, already scanned. Its `p.Mux.Page` is `MuxDef`.
  - No other source builds a page.
- **The range form, fixed:** a range whose last page repeats its `p` now reads as the range; before, it read as its two ends. No release source writes it today. Plant: the scanner's unit test. Mutant: 1316-80.
- **Known limits (no code, as ruled):**
  - A prose citation changed to another page the index already holds passes CI, so only review catches it. Computed citations are not in this class (B2's excerpts).
  - `DS12117 Rev 10: Table 9 p95` resolves to its file's default document, because `: ` ends the clause (F-S2-4's class).
- **PLANTS (12-29):** each ran on a clone with one edit: the first four on `3641ef3`; all six again on `e0a17d7`, the final rules, with the same refusals. `tests/ci/held-pages.sh` (Furnace) refused each, and so did CI's step (`pages-check` on its built release):

  | Plant | The Furnace run | CI |
  |---|---|---|
  | bench R2 `§8.7.20 p414`→`p417` (B1) | `bench R2 - -: its excerpt is on RM0433 p414, a page its citation (p371,372,417,412) does not name` | `cites p371,372,417,412, not p371,372,414,412`; `excerpt is on RM0433 p414, a page its row does not cite` |
  | `AfTable` `PA0:89`→`93` | `AfTable PA0 - -: its page, DS12117 p93, does not hold it` | `cites p93, not p89`; `excerpt is on DS12117 p89, …` |
  | `Oscillators` HSI `341`→`347` | `Oscillators HSION prose -: its page, RM0433 p347, does not hold it` | `cites p347, not p341`; … |
  | `MuxDef` `SPI123SEL` `414`→`415` | `MuxDef SPI123SEL - -: its page, RM0433 p415, does not hold it` | `cites p415, not p414`; … |
  | `Lqfp144` `PA0:34:68`→`69` (inside Table 8) | `Lqfp144 PA0 - -: its page, DS12117 p69, does not hold it` | `cites p69, not p68`; `excerpt is on DS12117 p68, …` |
  | `Lqfp144` `PA0:34:68`→`89` (outside) | `Lqfp144 PA0 - -: its page, DS12117 p89, does not hold it` (with the caption check) | `cites p89, not p68`; … |
  | `AfTable` `PC1:91`→`92` (delta review; on `059c8c9`) | `AfTable PC1 - -: its page, DS12117 p92, does not hold it` | `cites p92, not p91`; `excerpt is on DS12117 p91, …` |

  - Each CI run also refused the stale `inputs sha256`.
  - The unplanted head passed both runs.
- **Caught before the push:** `3641ef3`'s log was stale. I added a unit assertion to `pages.rs`, one of the hashed rules, after the `--write` run, so `inputs sha256` moved.
  - The head plant passed only because its Furnace run rewrote the log in the clone first.
  - The log is re-run here, and CI's step was re-checked on a fresh clone of the final head with no Furnace run before it: `e0a17d7`, PAGES PASS.
- **Unit mutants:** all 62 of 1316's on `pages.rs` and `cites.rs` killed on the host at `e0a17d7`, each by a named test.

### #149's delta review (12-29 01:25Z): fixed, in the same PR

Every claim below was written after its run, on `059c8c9`.

- **Blocking: Table 9's letter-spaced pin had no right bound.**
  - `P C 1 ` also began PC10's row, so a `PC1` row moved to the next page passed whenever that page letter-spaced a PC1x row.
  - Fixed with `Pin`'s bound: after the spaced name, the next character (spaces ignored) is no digit. Mutant 1316-96 (the bound removed) is killed.
  - **Measured on Furnace, with the Rust rule itself** (`on_page` over the held DS12117 text, in a scratch copy of the crate with one ignored test added):

    | Table | Rows | On its own page | Also on another page of its table |
    |---|---|---|---|
    | 9 (p89-100), before the fix | 168 | 168 | 6: PC1→92, PD1→93, PG1→97, PH1→98, PI1→99, PJ1→100 |
    | 9, after | 168 | 168 | 0 |
    | 8 (p64-88), after | 168 | 168 | 0 |

    That replaces the Python prototype as the evidence for Table 8's 168/168.
  - Plant: `AfTable` `PC1:91`→`92` gives `AfTable PC1 - -: its page, DS12117 p92, does not hold it` (Furnace). CI gives `cites p92, not p91` and `excerpt is on DS12117 p91, a page its row does not cite`.
- **A table read whole or refused, by name.** One unit test, `a_guard_table_is_read_whole_or_refused`, holds each case, with one mutant per guard, each killed:
  - a `const string` table line that does not end in `";` (one split with `" +`): 1316-97;
  - **a commented-out row is refused, never skipped** (my call, as the review left it open), in all four readers: in a `//` or `/*` comment, or on a `*` block line. A comment that holds no row (`// two rows`) is not refused. 1316-98 (the shared helper), 1316-99 (Oscillators' tuples);
  - a `MuxDef` with fewer than six arguments on its line, by name, not by a panic on its page argument: 1316-100;
  - the reader's `MuxDef` count must equal the `new MuxDef (` constructions in the file, however spaced or broken across lines. `new MuxDef (`, `new MuxDef` then a line break, and `new  MuxDef(` are each refused as `the source constructs 2 and the reader read 1`. 1316-101.
  - Re-anchored to the restructured readers, still killed: 1316-83, -85, -89, -92.
- **Known limit (no code):** anyone who edits `pages.tsv`, `pages.log` and `pages.log.sha256` together can still pass a wrong citation through CI, and only review catches it. That predates this PR (R1): the log's pin binds the index to a Furnace run only as far as review checks that the run happened.
- **Re-run, on `059c8c9`:**
  - `cargo test`: 49 pass, 0 warnings.
  - `held-pages.sh --write`: PASS. The index is unchanged (sha `65e66a01…`, 564 pages, 2,247 excerpts); `inputs sha256` is `176f3767…`.
  - All seven plants (the six above plus PC1) were refused by name on Furnace and refused by CI.
  - `pages-check` on a fresh clone, with no Furnace run before it: PAGES PASS.
  - All 68 of 1316's unit mutants on `pages.rs` and `cites.rs` killed on the host.
- **A lesson for the next builder:** `tviburi-route stale` exits 0 even when it lists stale rows, so read its output and never its exit code. Four rows went stale in this round and were caught by reading it.
