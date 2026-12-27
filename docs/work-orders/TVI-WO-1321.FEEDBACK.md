# TVI-WO-1321 FEEDBACK

**Builder:** tvi1312. **Branch:** `wo/tvi-1321-pincheck`, from main f21c121 (TVI-WO-1314, #130).

Commits:
- **The build:** 3e3ed79.
- **The adversarial pass's fixes:** 7807699.
- **The reduction pass:** 566c3e2.
- **This file:** the last commit.

## The items

1. **Duplicates.** `bench/pincheck.sh` refuses an id on two counted lines of one results file, and an id on two rows of
   `model/bench-checks.tsv` or of `model/bench-rulings.tsv`. Each is refused by name: `<file>: id <X> is on <n> counted lines`
   or `<file>: id <X> is on <n> rows`.
2. **Strays.** A pin is checked before anything is hashed. Its resolved path must be `bench/results/<n>` under the tree's
   resolved root, and it must be a regular file. That refuses:
   - a `/` in the name (a file in a subdirectory: review of #140, F1);
   - a `..` or an absolute path (neither resolves to its unnormalized join);
   - a link anywhere on the path, `bench/` and `bench/results/` included;
   - a directory.

   The refusal reads `<pin>: a pin names a regular file directly under bench/results/, and this is not one`.
3. **Exclusions.**
   - **The form:** a ruling's exclusion is a line `# results excluded: <path> <id> <firmware sha256> <ruling>` in
     `bench/selftest.sh`, beside the pins.
   - **What it does:** it takes every line of that pinned file with that id and firmware out of the count. An excluded line
     never matches a ledger row and isn't counted as a duplicate.
   - **What is refused:** an exclusion that matches no line of a pinned file (a line short of four fields matches none), and
     a run row whose only matching lines are excluded. The second reads `<id>: its only matching results lines are excluded
     (<ruling>)`.
   - **Where it lives:** beside the pins and not in `model/bench-rulings.tsv`. That file is a release source, and the WO
     rules out any model change.
   - **RULING 5,** for TVI-WO-1314b: its form is written out in `bench/selftest.sh`'s section (0) comment. The 12-24 file is
     not admitted here.
4. **The plants:** 12 in `bench/selftest.sh` section (0), each on a clean copy of the committed pins, results and ledgers:
   - **dup (3):** two R14 lines in the results file (repinned); two R14 rows in `bench-checks.tsv`; two P4 rows in
     `bench-rulings.tsv`.
   - **stray (6):** a pin through `..`; an absolute pin; a pinned link; a pin through a linked `bench/results`; a pinned
     file in a subdirectory; a pinned directory.
   - **excl (3):** R14's only line excluded; an exclusion that matches nothing; a second R14 line under another firmware,
     excluded, which passes. That is RULING 5's shape, and without the exclusion it fails as a duplicate.

   `BENCH_PINS_ONLY=1` runs section (0) alone. `tests/1314/sitting.sh`'s `pinned` case runs it on its tree, with one labelled
   check per gap (`pin-dup`, `pin-stray`, `pin-excl`), because the mutation harness reaches only spike cases and never
   `bench/selftest.sh`.
5. **The mutants:** 1321-01 to 1321-08, one per guard, each expecting its gap's check.

## For TVI-WO-1314b (the 12-24 file)

- **RULING 5 needs four exclusion lines, not two** (adversarial pass, finding 3).
  - B4's and B5's 242c7b3 confirms are not recorded (1313 FEEDBACK line 102).
  - B3 and B5 count only from their fbc2047 lines, so their 6d55870 lines must be excluded too.
  - Without those two, B3 is on two counted lines and B5 on two, and the check fails.
  - The firmware sha256 of each line is read from the file when it is pinned.
- **One exclusion takes every line of its id and firmware.** If a firmware ran twice in one file, those runs are excluded
  or counted together. RULING 5's lines differ in firmware, so this does not bite today.

## Findings (not changed here)

- **A results id may repeat across two pinned files** (adversarial pass, finding 5). The WO says "in a results file", so two
  sittings may each carry a counted line for one id, and a ledger row matches either. Whether a later sitting's line should
  supersede an earlier one is a ruling for when a second sitting re-runs a row.
- **A malformed pin line is refused by a Python traceback, not by name** (finding 4, pre-existing): a pin line with a third
  field (`ValueError`). It still exits 1, so nothing gets through.
- **The ledger duplicate check compares exact strings** (finding 7). `R14 ` with a trailing space is not a duplicate of
  `R14`. Such a row also fails to match a results line, so it is refused, under another name.
- **Mutant 1321-03 is coarse:** it removes the resolved-path compare whole. Its finer conditions (`..`, absolute, link) are
  one comparison now, so one mutant covers that guard.

## Adversarial pass

A fresh reviewer read the diff and tested each claim on copies of the tree. It found:
- **Two real holes, fixed in 7807699:** a pin through a linked `bench/results`, or a linked `bench`, passed. The guard
  tested only the final component's link. The guard now compares resolved paths. Two plants were added (the linked
  directory, and a pinned directory) and a mutant for each clause.
- **The RULING 5 trap above** (B3's and B5's 6d55870 lines).
- **Three low findings,** listed above.

It checked and found fine: the committed tree passes; each of the then six mutants is killed by its named check alone;
`bench/results/./x`, a trailing `/`, `..`, an absolute path and a pinned link are refused by name; the excluded-second-line
plant is not vacuous.

## Reduction pass

A fresh reviewer ran the four questions over the diff. All four of its proposals were taken in 566c3e2:
- one `clean()` for the plant tree, where the setup had its own copy;
- a dead restore after the linked-directory plant, which `clean` redoes;
- section (0)'s statement of the check, now left to `bench/pincheck.sh`'s header;
- the plant counts stated in a comment beside the loop that holds them.

Every mutant anchor is in `bench/pincheck.sh`'s code, which the pass left alone.

Reduction pass (diff): −8 net · 3 duplicates removed · 1 dead path removed · 9 protected kept · 0 findings

## Review of #140 (architect, 2026-12-27T01:45Z)

- **F1, fixed:** a pin to a file in a subdirectory of `bench/results` passed. `n` was `sub/x.tsv`, whose join equals its
  resolved path.
- **The miss was mine.** The narrowing in 7807699 dropped the `'/' in n` test on the claim that the unnormalized join never
  equals a resolved path. That holds for `..` and an absolute path, but not for a plain subpath. The reduction pass and I both
  missed it, and no plant covered it.
- **Now:** `'/' in n` is refused by name, with a plant (a pinned `bench/results/sub/x.tsv`) and mutant 1321-08. An unpinned
  subdirectory was already refused: the top-level listing names it as "not pinned".

## Gates

On Furnace, from a shared clone, one container at a time under the lock:
- **3e3ed79:**
  - `tests/ci/route.sh origin/main`: inventory 0 failures (742 tracked files), `class=code`.
  - The mutants BS25 and 1321-01..06: ALL MUTANTS KILLED, each by its named check.
  - `tests/1314/sitting.sh`, every case: 0 failed.
- **7e46e3a (the final code; this file's handoff commit changes nothing else):**
  - `tests/ci/route.sh origin/main`: the router's 17 tests pass, inventory 0 failures (743 tracked files), `class=code`.
  - BS25 and 1321-01..07: ALL MUTANTS KILLED, each by its named check.
  - `tests/1314/sitting.sh`, every case: 0 failed.
  - `bench/selftest.sh` in full: 148 ok, 0 failures (the FLAG lines are its standing notes). On 3e3ed79: 146 ok, 0 failures.
- **84bf98b (review F1):** route ok (17 tests, inventory 0 failures, `class=code`); BS25 and 1321-01..08 ALL MUTANTS
  KILLED, each by its named check; `sitting.sh` every case 0 failed; selftest section (0) ALL PASS. The full selftest is CI's
  enforcing job (only section (0) changed since 7e46e3a's full run).

## Handoff (parked 2026-12-27T00:4xZ, the owner's cut to three builders)

- **Local head:** the commit that adds this section, on `wo/tvi-1321-pincheck` in `/scratch/forge/tviburi-1321`. Not pushed;
  no token held.
- **Done:** the build, both passes, FEEDBACK, and the gates above. The PR body is drafted in
  `/scratch/forge/tvi1312-work/w1321/pr-body.md`.
- **Next:** push once (builder push token, `workflows=false`), revoke, open the PR with `s25_builder_open_pr`, and post the
  head. Then TVI-WO-1316 stage 2 (its own handoff is in `TVI-WO-1316.FEEDBACK.md`).
- **Open question:** none.
