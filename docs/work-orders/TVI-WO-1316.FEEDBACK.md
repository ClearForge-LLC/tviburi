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
- On the stage's final tree (`daf7574`'s, since squashed, whose `tests/` and `tools/` are this PR's head's; 11:10:36Z–11:18:47Z, load 17–19): `route.sh` passes (17 router tests, inventory 0 failures). `mutstale`, `mutverdict` (parsecond, awkparse, regenbox and oom each BROKEN by its own sign) and `harness-parse` pass. 1316-01 to 1316-17 and MV01 are each killed by their own expected check. An earlier run on the same rows read 1316-07 STALE (the `apply` rewrite moved its anchor, re-anchored) and failed `mutverdict` on the plant order, so its `mutverdict` kills were vacuous. Both were fixed and the rows rerun. Every 1316 row's anchor is once in its file.
- Not run here: `test-budget.sh`, which was red on this host for the 1310c-F1 reason (ruled 07:55Z: CI judges). CI's eleven shards are the full gate.

## For the next release's notes

- `tests/mutants.sh`'s stale scan and apply are `tools/tviburi-route`'s: no Python decides a mutant's kill.
- A mutant whose shell or awk does not parse, or whose run the kernel OOM-killed, reads BROKEN.
- The seven generator compares run in the pinned tools image.
