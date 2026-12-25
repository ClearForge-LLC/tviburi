# TVI-WO-1312 FEEDBACK

## (1) Measure (stop posted 2026-12-24T14:41Z; branch head `f544aea`)

The predictions are `spike/1312/PREDICTIONS.md` (`ec13e31`); the measurements are `spike/1312/RESULTS.md`, and the commands that reproduce each row are in its last section. The rulings this stage awaits are listed in `RESULTS.md`, Q1–Q7.

- **F1 · `H21-afNoSourceHold` does not compile and counts as killed** · `tests/mutants.tsv` (H21), `tests/spike.sh` `t_gpio` · defect · Its new text (`?? false`) makes `Tviburi.cs` fail with CS1061, so no guard loads, `gpio.sh` exits 1 with no verdict, and the wrapper's "no verdict" `FAIL` counts as the kill (main's run `51589351279`, and locally). The audit's "latent today (the mutants compile)" is wrong for this row. The guard it targets (the AF hold with no source) has no live mutant. · Recommendation: F24 (2), a non-compiling mutant is `BROKEN`, never killed, and H21's text is changed to compile. · Decision: the architect (Q3).
- **F2 · The tools image has drifted from Aethelgard's for 24 days** · `tests/spike.sh:17` against Aethelgard `container/IMAGE` (#442, 2026-11-30) · defect · `1e0ab105` against `5072d92f`. These are identical: the two Renode assemblies, the three stock `.repl`, and v0.3.0's tarball built in each. The suite on `5072d92f` is unmeasured. · Recommendation: Q6 (a). · Decision: the architect, told to 1310.
- **F3 · Prediction P4 failed: v0.3.0 already has an attestation** · GitHub's attestations API · process · It is GitHub's automatic release attestation for an immutable release (in-toto `release/v0.2`), binding tag, commit and the asset's digest. It is not build provenance. This weakens the case for adding provenance (F16 (c)). · Recommendation: no provenance; the scheduled rebuild instead. · Decision: the architect (Q2).
- **F4 · A careless router edit is already caught; a deliberate one is not** · `tools/tviburi-route` tests and inventory; `tests/ci/route.sh` · limit · The router's 14 tests catch an `is_docs` that returns true everywhere (5 fail). The inventory catches a narrower one (43 failures). An edit to `route.sh`'s last line passes both and exits 0 with `class=docs`. In-PR fixes protect only against edits outside `ci.yml`. · GitHub's "Available rules for rulesets" page (read 2026-12-24) says a required status check is matched by check name, optionally pinned to a source app. That page documents no rule requiring a workflow taken from a fixed ref. So whether any ruleset can stop a PR redefining `ci` is unconfirmed. · Recommendation: Q1 (a); (c) to the owner, with that question. · Decision: the owner, for (c).
- **F5 · No status check is required on `main`** · rulesets `21606545`, `23911800`, `30400898` · limit · `ci`'s verdict binds only through review. Already open in `docs/handoff.md` ("whether a required status check names `ci`"). · Decision: the owner.
- **F6 · The audit's F18 figures are stale** · `git ls-files '*.py'` · process · 47 files and 5,374 lines today, against the audit's 38 and 4,426. Python 3.13.5 is in the pinned image. · No decision.
- **F7 · The flakes did not recur** · `adc-rate2`, `i2c-nackpll` · limit · 0 of 20, with the load at 4.42–13.11. Widening rate2 to one ADC cycle would lose its 395.5-against-396 cycle separation. · Recommendation: roadmap row 132 stands. · Decision: the architect (Q4).

**What (1) cost:**
- containers: about 30, each under 6 GiB;
- 20 case runs of about 5 s each;
- four release builds;
- disk: under 1 GiB in `/scratch/forge/tvi1312-work`, pruned at merge.

### The architect's rulings on (1) (2026-12-24T14:48Z, on the bus to `tvi1312`; quoted)

- **Q1, F15:**
  - (a) yes: inline forcing in `ci.yml`, so any path under `tools/tviburi-route/`, `tests/ci/` or `.github/` is classed code;
  - (b) no: the base router adds code and closes the same hole no better, since a PR runs its own `ci.yml`;
  - (c), a required workflow from `main`, goes in FEEDBACK as the owner's (the architect carries it);
  - plant (a): a commit that edits the router must run the suite.
- **Q2, F16:**
  - (a) yes: no upload from a PR run, and a main-only dispatch;
  - (b) yes: a scheduled rebuild of each tag, compared with the asset's digest;
  - (c) no provenance work: the scheduled rebuild is the evidence;
  - don't contact the S25 architect: the `head_branch == main` check for `s25_create_release` is recorded in FEEDBACK as an owner item (the architect carries it).
- **Q3, F24:**
  - check-level `expect` (`<test>[:<label>]`), and `BROKEN` for a mutant that does not compile, on every row;
  - fix H21's row text in the format commit;
  - the format commit lands first, and 1311 merges main after it.
- **Q4:** the windows stay as they are; `hzpllon`'s exit code is 1311's.
- **Q5, F25:** (i), the Rust `verify` as the one verifier; no format 4 and no minor bump. The fence widens to its callers: `spike/2100/*`, `tests/1301/ci-enforcing.sh` and `ci/release.sh`.
- **Q6, F26:** re-pin to `5072d92f`, in its own commit, run under the full suite, **after 1310 merges** (1310's budget figures were measured on today's image). If Stage 1 is otherwise ready first, it ships without the re-pin, which follows in its own PR.
- **Q7, F18:** not built in 1312; the table goes in FEEDBACK as recorded. RUL-14's amendment ("say what is true") is the architect's, in a docs PR; an in-image run is a later work order.
- **Staging:**
  - Stage 1: F24 (format first), F15 (a), F26 (per Q6);
  - Stage 2: F16 (a)+(b), F25 (i).

**For the owner (carried by the architect):**
- **(O1)** a ruleset requiring a workflow taken from `main`. Without it, any in-PR routing guard can be undone by an edit to `ci.yml`. GitHub's ruleset page documents required status checks by name only (F4).
- **(O2)** `s25_create_release` refusing a run whose `head_branch` is not `main` or whose event is not `workflow_dispatch`.

## Stage 1 — F24 and F15 (F26 deferred per Q6)

Commits, in order:
- `9838e81`: labels; one sub-suite wrapper.
- The format commit: six columns; WRONG and BROKEN; H21; `mutverdict`; MV01–05.
- F15: the `ROUTE-SELF` forcing; `routeself`; RS01–02 (RS03 was added with the hardening).
- The adversarial-pass commit.

**Evidence, all local; the full gate is below:**
- 13 sample rows: each `killed … by: <expect>`, H21 by `gpio-afnosrc` (143 s, load 4.54).
- MV01–06 and RS01–06: each killed by the check its row names.
- `mutverdict` and `routeself` (8 checks): ALL PASS.
- `route`: inventory 0 failures, `class=code`.

- **F8 · The adversarial pass found the forcing beatable by the change's own `route.sh`** · `.github/workflows/ci.yml` route step · defect, fixed · The reviewer was a fresh agent given the diff and not my conclusions.
  - **Finding 1:** a `route.sh` or router that makes an empty commit moved HEAD, so `HEAD^1..HEAD` was empty and its `class=docs` stood (reproduced). The paths are now read before `route.sh` runs; plant `moved`, mutant RS04.
  - **Finding 2:** a failed diff (no `HEAD^1`) left the forcing silent. It now stops the job; `shallow`, RS05.
  - **Finding 6:** git quoted a non-ASCII path, so the grep missed it. Now read with `core.quotePath=false`; `quoted`, RS06.
  - **Finding 4:** nothing planted a FAIL in one test while expecting another. The `cross` row does now, on `verify` after `splitline`; MV06 drops the block reset and is killed.
  - **Finding 7:** `labelled()`'s line now reads `FAIL <test> labels: …`, so it cannot pass for a check labelled with the test's name.
  - Also before the pass: the forcing now writes `class=code` and `budget=yes` whatever the router printed, not only over an exact `class=docs` (`silent`, RS03).
  - Decision: none; fixed in this stage.
- **F9 · Sub-suite cases with several checks stay test-level** · `tests/1300/rcc.sh`, `tests/1301/gpio.sh` · limit · `t_sub` passes the sub-suites' own `ok`/`FAIL` lines through; they never reach `spike.sh`'s `check`, so `labelled` does not see them.
  - Six cases make two checks that share a label or have a non-slug one: gpio-opendrain, gpio-analogout, rcc-ardupilot, rcc-gen-hc16, rcc-gen-s03 and rcc-registrations.
  - Their eight rows (C04, C19, H02, S6b-47 to S6b-51) expect the case unlabelled, so any FAIL in the case kills them. That is the old granularity.
  - Labelling those checks means editing 1311's sub-suites, outside this stage's files.
  - Recommendation: a later WO labels the sub-suite checks, and `mutants.sh` then treats several checks with an unusable label as `needlabel`.
  - Decision: the architect.
- **F10 · Under `class=code` the change's own router still decides the plan and the expected set** · `tests/ci/shard.sh` (`route plan`), `tests/ci/aggregate.sh` (`route aggregate`) · limit · A router edit that drops a case from the shared case-list parsing drops it from both, and CI is green. The forcing closes the skip; only O1 closes this. · Decision: the owner (O1).
- **F11 · The expects are derived, not re-proven** · `tests/mutants.tsv` · limit · Every converted row's expect is the check that failed first for it in main's green run `51589351279` (`spike/1312/convert-mutants.py`). The 13 sampled rows and the new MV and RS rows were run locally; every row runs in this stage's full gate. `tests/ci/shard.sh`'s record regex has no mutant of its own: a missing verdict word fails CI's aggregate as a missing row. · No decision.
- **Reduction pass (diff): −68 net · 1 duplicate removed (nine identical sub-suite wrappers, now `t_sub`) · 0 dead paths removed · 0 protected kept · 2 findings below.**
  - **R1:** the map from suite to file is stated twice in `tests/spike.sh`: in the `*_CASES` lines near the top and in the `t_sub` lines near the bottom. `tools/tviburi-route` parses the top ones, so making them one table is a router change, for a later WO.
  - **R2:** the label grammar (`[a-z0-9][a-z0-9.-]*`) is stated in both `labelled()` and `mutants.sh`'s awk. The awk needs it for the sub-suite lines (F9). If F9's WO routes those lines through `check`, the awk copy can go.
- **F12 · Citations name all of `tests/spike.sh`** · `tests/ci/citations.tsv` · nit · The two new rows (`docs/`, `roadmap.md`) cover `routeself`'s planted path, but the format is per file, so a later read of `docs/roadmap.md` in `spike.sh` would pass the inventory unlisted. · No decision.

### Stage 1's gate (`c4f4446`, under the suite lock, 16:16:10Z–18:51:59Z, load 6–20)

- **Green:**
  - route: `class=code`, `budget=yes`;
  - cases: 567, shard 1/1, exit 0;
  - aggregate: 1404 of 1404, 0 failures;
  - budget-tests: ALL PASS;
  - enforcing: ENFORCING PASS.
- The 12 MV and RS rows were each killed by the check their rows name.
- **Red:** two mutants BROKEN (F20), and `budget` REFUSE on spread (F21).
- Main then moved: 1310 (#109) and #111. Stage 1 merged it (`ebd0fb4`), and 1310's seven T10 rows got the sixth column `unit`.
- **After the fix (`3ecb43a`):**
  - cases `unit` and `dmamux-f11stock`: ALL PASS;
  - LV06 was killed by `dmamux-f11stock`, and T10-01 to T10-07 each by `unit`;
  - every row's old text occurs exactly once (0 stale).
- Under the architect's 17:21Z rule, the shard sweep on this head ran only in CI. Its short steps ran on Furnace (the PR body).

- **F20 · Two rows had been "killed" only because their mutant did not build** · `tests/mutants.tsv` · defect, fixed · The BROKEN verdict found what it was built for:
  - **LV06-namedTyped** (`TryGetByName<T>`, CS0311): it now casts (`(T)p`). That is the failure 1300d guarded against: a stock rcc under the guard's type throws in a StateChanged handler. Killed by `dmamux-f11stock`.
  - **US62-pllPortReset** (CS0103) assigned the USART's `pllUntrusted`. That state left the USART in #57 (TVI-WO-1300c) for the RCC guard's `KernelHz`, so the USART holds no copy to reset. The row is retired, with its `times.tsv` line.
  - Both had been vacuous since their last change. 1309-F (CI on `a807e60`) saw LV06's "killed" on an old tree and stopped there.
  - Decision: none; fixed in this stage.
- **F21 · `budget` refused on spread on both sides, which a median cannot resolve** · `tests/1301/ci-memory.sh` on Furnace · limit · Stage 1 changes no model, firmware or tool code: only `tests/`, `spike/`, `docs/` and `.github/`.
  - Main's peaks spanned 754120–847784 KiB (93664 KiB) and the branch's 675568–886420 KiB (210852 KiB). The medians were 3812 KiB apart.
  - It is the levels step that 1310-F7 measured: about 48 MiB apart, and on Furnace 49 of 70 boots sat above the base level. 1310-F7 also found it is not background GC. Here it showed at load 6–20 while other builders ran.
  - **Measured again on the merged head `6625f4a`** (18:58:56Z, load 9 to 14): REFUSE `budget`, at +36.4 MiB (main median 754964 KiB, branch 792280 KiB), and REFUSE `spread` (the branch's floor band holds 1 of 5).
  - Main's and the branch's release tarballs are byte-identical: sha256 `672842c2…`, v0.3.0's.
  - Both sides' boots sit on the same levels, about 755, 790, 800 and 842 MiB. Main drew three low boots and the branch one.
  - So the judge compared one artifact with itself, and its verdict here is the level step alone.
  - No fix in this WO. CI's `budget` job is the record.
  - Decision: none.

## Stage 2 — F16 (a)+(b) and F25 (i)

Commits: F25 (the one verifier, and `tviburi-check`); F16 (a) `release.yml`; F16 (b) the weekly tag rebuild; the reduction pass; this FEEDBACK. The adversarial pass's fixes (F16 and F17) are folded into the F25 and F16 (a) commits, since nothing was published between them.

**Evidence (local; the full gate is below):**
- `cargo test`: tviburi-release 34, tviburi-check 26 (two new tests: the end record's version and guard, and `guard=`).
- `spike/2100/consumer-verify-test.sh` on main's tarball, through `ci/release.sh consumer`: 17 plants, each refused by the verifier's own line. The image's root passes.
- `t_verify`: A=0 B=1 C=1 E=1 E2=1 D=1 F=1 G=1 H=1 I=0 J=1 K=1 L=1.
- `tests/1301/ci-enforcing.sh` on this stage's own tarball: ENFORCING PASS. `guards` and `wrong-guard` held (15:25–15:28Z, load at end 22.58).
- `ci/release.sh dry HEAD`: two builds byte-identical, `verify` passed.
- `ci/rebuild-tags.sh` with the live digests: v0.1.0, v0.2.0 and v0.3.0 rebuild to their asset digests. A planted wrong v0.2.0 digest fails, naming it.
- Mutants VF01–05 and TC01–04 (named CK01–04 until the merge of #112's `2c6d083`, when 1311's CK01–CK46 took that prefix) are each killed by the test their row names. Three guards outside the suite were mutated by hand, one mutant each, and all three were killed:
  - rebuild-tags' digest comparison, by its own plant;
  - the consumer's tarball copy, by `pass`;
  - the symlink defence (the verifier writable, no `rm`), by `symlink`.

**Findings:**
- **F16 · Adversarial pass: a symlink member could replace the verifier** · `ci/release.sh` `consumer()` (as first written in this stage) · defect, fixed before commit · The review was by a fresh agent, read-only, given the diff.
  - **The flaw:** the extraction shared a writable mount with the verifier binary. A tarball member `tviburi-release.tar -> <the binary>` made the later `cp` write through the link, and a crafted tarball could then print `VERIFY PASS` for any pin. The reviewer reproduced this on the host.
  - **The fix:**
    - the verifier is built in one container;
    - extraction and `verify` run in a second, `--read-only` except their own empty directory, with the binary mounted read-only;
    - the extracted name is removed before the tarball is copied in;
    - `verify` refuses any entry that is not a regular file (L, VF05);
    - the `symlink` plant must fail.
  - The retired shell verifier did not have this flaw: it extracted into a directory holding no executable.
- **F17 · Adversarial pass: a dispatch from main could release a commit not on main** · `.github/workflows/release.yml` · defect, fixed · The on-main refusal lived in `ci/release.sh`, the released commit's own script, so a branch's commit dispatched from main could drop it. Main's workflow now checks `git merge-base --is-ancestor "$COMMIT" origin/main` before any of the tree's scripts run. Not runnable locally (F15). O2's `head_branch` check alone would not catch this, because the run's head branch is main. · No decision.
- **F18 · Adversarial pass, smaller items** ·
  - fixed: a release with no `v*` tag now fails the rebuild (a v9.9.9 plant);
  - fixed: a `null` digest is named;
  - fixed: the upload's unreachable pull-request name was removed.
  - Left:
    - GitHub disables a public repository's scheduled workflows after 60 days with no activity (the reviewer's recollection; unchecked), so the weekly rebuild can stop silently. An owner-side check, or a dispatch, would catch that.
    - Only the HSI boot counts its `guard=` items.
    - A guard's witness name is a hand-written `nameof`, bound by the pin.
  - Decision: none.
- **F19 · Stage 2 moves the next release's hash** · MANIFEST `source … tools/tviburi-release/src/main.rs` · process · The MANIFEST pins the release tool's source, so this stage's verifier change gives a new release hash (`2a604cfd…` on main, `a7d500ff…` here), with the model unchanged. Expected, and said so the next release's notes are not surprised. · No decision.
- **F13 · The roadmap still says the binding check needs no Tviburi tool** · `docs/roadmap.md:185` · process · Under Q5 (i) the consumer's binding check is `tviburi-release verify`, built from `tools/` at the tag. The roadmap is steering, so its line is the architect's to amend. Published notes v0.1.0–v0.3.0 name `spike/2100/consumer-verify.sh`, which still exists at their own tags; they stay as records. The next release's notes name `ci/release.sh consumer`. · Decision: the architect.
- **F14 · Aethelgard keeps a port of the retired verifier** · Aethelgard `container/check-tviburi.sh` (TVI-WO-1300d FEEDBACK, "its port of `consumer-verify.sh`") · limit · One verifier in Tviburi does not reach the consumer's own copy. Its replacement by `tviburi-release verify` is an Aethelgard change. · Decision: the architect, for Aethelgard.
- **F15 · Two of Stage 2's guards run only in CI jobs no local mutant reaches** · `release.yml`'s dispatch-from-main step and its upload condition; `tests/1301/ci-enforcing.sh`'s `guard=` derivation · limit · The workflow conditions run only on GitHub; read them in review. The `guard=` derivation runs in the enforcing job, which holds it by two checks: `guards` (every instance has one, from the MANIFEST) and `wrong-guard` (a planted class fails, by name). Neither has a mutant row, because the mutation runner runs `spike.sh` tests only. · No decision.
- **Reduction pass (diff): +2 net · 2 duplicates removed · 0 dead paths removed · 0 protected kept · 1 finding below.**
  - **Duplicates removed:**
    - the retired shell verifier (−56 lines; the Rust `verify` is the one copy);
    - the in-image build of the verifier, once in `verify()` and once in `consumer()`, now `build_verifier`.
  - **Also removed:**
    - the consumer's pin regex, made needless by passing the pin as an argument;
    - the upload's unreachable pull-request name.
  - **R3:** `t_verify` (a release directory) and `consumer-verify-test.sh` (the tarball path) both plant against one verifier. They exercise different paths (the extraction and the root mount), so both stay.

### The merges of main, and the review of `dafbccb` (architect, 2026-12-25T03:05Z)

- **The merges:** `ebd0fb4` (1310, #109, #111), `5596577` (1310b, #115) and `dafbccb` (1311 #110, F26 #118).
  - `dafbccb` merged `tests/mutants.tsv` by row id, three-way against the last merged base `1c09144`. It takes main's text where main changed a row (1311's C26, TM20, S7-09) and this branch's where it did (H21, LV06). It drops I231, as 1311 did.
  - **The expects merged in:** each of 1311's 46 CK rows expects its own one `enable-*` case. Every `enable` case makes one check, and in #118's CI each row was killed by that check, none by "no verdict".
  - F26's IP rows expect `imagepin:pin-drift`, `:pin-two`, `:pin-tag`, `:pin-missing` and `:pin-two`.
  - **F26's own record** is [TVI-WO-1312.FEEDBACK-F26.md](TVI-WO-1312.FEEDBACK-F26.md).
- **The review** confirmed the conversion row for row, found nothing skipped or loosened, and named the limit and five open findings below. **(a) and (c) are ruled into Stage 2, ahead of its own scope; (b), (d) and (e) ride along with it.** None is built in Stage 1.

- **F27 · F24's acceptance holds per check for only part of the table** · `tests/mutants.tsv` (896 rows at `dafbccb`, counted) · limit, stated · "A mutant killed by the wrong check is reported as the wrong kill" holds only where the expect names one check.
  - **It holds for 93 rows with a label, other than `conditions:refuse`.**
  - **It holds for the rows on a single-check test:** most of the 661 sub-suite rows (every `enable-*` row among them), and 26 rows on single-check `spike.sh` tests.
  - **It does not hold for three groups:**
    - **64 rows expect `unit`** (`tests/spike.sh:162-167`). That is one check over three `cargo test` runs, so any failing Rust test kills them, and so does any container failure that is not a compile error.
    - **52 rows expect `conditions:refuse`.** That is one list-equality check over every refusal of the run.
    - **8 sub-suite rows on six multi-check cases** (F9) are test-level.
  - The 69 rows that name more than one test are held to the test their expect names.
  - `spike/1312/RESULTS.md:43` said this for `unit`. F9 and the acceptance line did not. Decision: none; stated.
- **F28 · A timeout or a non-build failure still reads "killed"** · `tests/mutants.sh:84-86` (`built()` matches only C# and rustc errors) · defect, open · These all fail the expected check and count as kills:
  - a Renode hang (exit 124);
  - a podman failure;
  - a Python SyntaxError in a `fields.py` (5 rows);
  - a platform-load error from a mutated `.repl` or `.awk` (15 rows).
  - Recommendation: TIMEOUT and BROKEN patterns for these, each with a plant. **Ruled into Stage 2.**
- **F29 · `needlabel` counts the checks on the mutant's own run** · `tests/mutants.sh:81` (`c > 1`) · defect, open · A multi-check case that stops at its first FAIL gives `c == 1`, so an unlabelled row on it is not reported.
  - Recommendation: take the count from the clean tree's run. Stage 2, riding along.
- **F30 · "At least one ok" is enforced only in `t_sub`** · `tests/spike.sh:1200`, the dispatch loop · defect, open · A top-level test that makes no check passes.
  - Recommendation: fail a test whose `labels` is empty after `t_$u`, with a mutant. **Ruled into Stage 2.**
- **F31 · `route.sh` inherits `GITHUB_OUTPUT` and `GITHUB_ENV`** · `.github/workflows/ci.yml:48` · defect, open · The change's own `route.sh` can write to the job's output and environment files itself. Whether that can get past the ROUTE-SELF forcing, which writes after it, is not measured here. Either way it lies within O1's ceiling (F10).
  - Recommendation: `env -u GITHUB_OUTPUT -u GITHUB_ENV tests/ci/route.sh`. Stage 2, riding along.
- **F32 · Nits** · open · Stage 2, riding along:
  - `tests/ci/citations.tsv:145-146` exempts all of `tests/spike.sh` for `docs/` and `roadmap.md` (F12);
  - MV01–06, RS01–06, `mutverdict` and `routeself` have no `tests/ci/times.tsv` weight, so the planner uses its default;
  - the 46 CK expects were recorded only in `dafbccb`'s message, and are now in this section.

## Stage 2 — F28 to F32, from the review of `dafbccb` (ruled 2026-12-25T03:05Z; Q-A (ii), Q-B (i) 03:35Z)

**Measured first, against the harness before these changes:** a Renode hang (exit 124), a podman failure (an image that does
not exist), a `fields.py` SyntaxError and a `.repl` that does not parse each read `killed` (plants PL1-PL4, 03:05:55Z, a
scratch tree). The 20 real `.repl`, `.awk` and `fields.py` rows, their outputs kept, each die by their own check:
no load error, timeout or container error (03:08-03:11Z; the two load errors first seen there were my keep script writing
`(empty)` literally, and went with it).

- **F28 · fixed** · `tests/mutants.sh` `invalid()`, `scripts/renode-held`, `t_sub` · A run is BROKEN, not killed, when:
  - Renode reached its limit: `renode-exit=124`, which `scripts/renode-held` now prints on its own stderr, so every site that
    starts Renode reports it (the adversarial pass found `tests/1204/teardown.sh`'s held loop, which kept its 124 only in
    `teardown.tsv`; TD01's test). `scripts/` is outside the release hash.
  - podman's `^Error: ` is in a case's `.stdout`;
  - a Python file raises SyntaxError, IndentationError or TabError (`t_sub` now keeps each case's whole output in
    `<test>.sub.txt`, where a sub-suite's stderr was lost);
  - on a row that edits a `.repl` or `.awk` only, `LoadPlatformDescription` failed (`adv-removed` plants that on purpose, and
    no row names it).
  - Each sign is a line no clean run prints: none in the pre-1311 full run (222,567 files) nor in a clean run of the tests it
    lacked (the 14 `enable` cases, `imagepin`, `verify`, `unit`; 6,008 files), read with GNU grep. No item in #112's CI
    `dafbccb` took over 64 s.
  - `mutverdict` plants `hang` (only `renode-held` saying so), `nocontainer`, `pysyntax` and `platform`: each BROKEN with its
    reason. Mutants MV07 (the timeout sign), RH01 (`renode-held`'s line), MV08, MV09, MV10, MV13 (`.sub.txt`).
- **F29 · fixed** · `tests/mutants.sh --labelled`/`--unlabelled`, `tests/ci/shard.sh`, `tests/ci/aggregate.sh` · Each shard
  records `labelled <test>` from its clean cases, and the aggregate refuses a row whose expect names such a test without a
  label, or records with no such line (a dropped recording). The rule has one home, an awk fragment the row verdict uses too.
  On `dafbccb`'s shard logs: 29 labelled tests, none named unlabelled. Test `labelrecord` (host); mutants LR01-03. The
  `shard.sh` and `aggregate.sh` lines run only in CI; LR03 is what catches the first one's loss.
- **F30 · fixed** · `labelled()` · A test that makes no check fails as no verdict; `t_sub` counts its case's. All 580 clean
  cases in #118's CI made one. `mutverdict-nocheck`; mutants MV11, MV12.
- **F31 · fixed, as hygiene** · `.github/workflows/ci.yml` · `route.sh` runs under `env -u GITHUB_OUTPUT -u GITHUB_ENV -u
  GITHUB_PATH`. It still has `$RUNNER_TEMP`, under which I believe the runner keeps those files (not verified), and the job's
  rights: O1's ceiling stands. `routeself:jobfiles`; mutant RS07. GITHUB_STEP_SUMMARY and GITHUB_STATE still reach it
  (adversarial pass): backlog under the scope test.
- **F32 · fixed** · `routeself`'s `docs` check uses `notes/plan.txt`, so `tests/ci/citations.tsv` no longer exempts all of
  `tests/spike.sh` for `docs/` and `roadmap.md`. `tests/ci/times.tsv` weighs mutverdict, routeself, labelrecord, MV01-13,
  RS01-07, RH01, LR01-03: from #112's CI run 51702056955, mutverdict's then scaled by its Furnace time with the new plants
  (27 s against 18 s); an estimate, whose worst case is a mispacked shard. The 46 CK expects are in the section above.
- **F33 · No-verdict classes still read as kills** · limit, open · No current row is in one (checked for the five `.awk`
  rows: each dies by a byte mismatch). An awk or bash syntax error in a mutated script; an OOM-killed container (clean runs
  print `renode-exit=137` on purpose); a `capped-run` or `systemd-run` failure (Furnace only, not the gate); a `.repl` row
  whose Renode output is not `renode.out`. The adversarial pass also notes each half of MV07's and MV10's guards is not
  mutated alone. Backlog under the scope test. Decision: none.
- **F34 · MV06 had to be re-anchored** · `tests/mutants.tsv` · `--labelled`'s awk repeated its old text, `n = 0; next }`, so
  the row read STALE (mutant-and-ledger rule). It now anchors on the row verdict's own line, and is killed by
  `mutverdict:mutverdict`.

**Evidence (Furnace, from `git archive` snapshots, under my container lock; load 4-8):** `mutverdict`, `held`, `routeself`,
`labelrecord` pass (03:38:34Z-03:39:05Z); MV01-13, RS01-07, RH01, LR01-03, VF01-05, TC01-04 and the 20 `.repl`, `.awk` and
`fields.py` rows each killed by their expect (03:20:45Z-03:30:33Z, 03:39:05Z-03:41:48Z, MV06 after). 917 rows, 0 stale.
**The whole table's effect is first measured by CI's shards;** a row that reads BROKEN there is root-caused and fixed, as F20.

Reduction pass (diff): −3 lines (`citations.tsv`) · 2 duplicates removed (the label rule's second copy; the runner-only
`renode exit 124` alternative) · 1 dead path removed (an untested `capped-run` branch) · 0 protected kept · findings F31, F33

### The review of `91eaba2` (architect, 2026-12-25T05:35Z): fixes in one push, after #116 merges

What `91eaba2`'s CI run (51727460959) measured, and what it did not:
- **All 11 shards passed.** From the shard logs: 917 of 917 rows were killed, each once, and no row read BROKEN, WRONG, ALIVE or STALE. This is F28's first measurement over the whole table: no row's kill was a hang, a container that did not run, or a file that does not parse.
- **`budget-tests` drew a Xeon 6975P-C** (+58,570 KiB on `planted-256-MiB`). That is the 1310c-F1 class, which #116 fixes.
- **`ci` stopped at its budget-tests line, so the aggregate step never ran, and F29's refusal was not measured on CI.**
  - I rebuilt the eleven records from the shard logs (timestamps stripped): 583 cases ran, none twice. `--labelled` found 30 tests, #112's 29 plus `labelrecord`. `--unlabelled` exits 0.
  - The aggregate run end to end on those records is below. The first real run of the aggregate on CI is this push's.

- **F35 · SECURITY · the on-main check is bypassed by a shadowing tag · fixed** · `.github/workflows/release.yml` (ON-MAIN), `ci/release.sh all`
  - `git merge-base --is-ancestor "$COMMIT" origin/main` resolves `refs/tags/origin/main` before the remote branch.
  - Reproduced on `91eaba2`'s line in a planted repo. With HEAD at an off-main X, both of these exit 0:
    - `COMMIT=X` with a tag `origin/main` at X;
    - `COMMIT=rel`, where `rel` is a branch at X and a tag on main.
  - **The dispatch check is now three lines, between ON-MAIN markers:**
    - `COMMIT` must be a full sha;
    - the checkout's HEAD must be `COMMIT`;
    - `git merge-base --is-ancestor HEAD refs/remotes/origin/main`.
  - **`ci/release.sh all`** takes a full sha and a full refname (default `refs/remotes/origin/main`). It refuses a short one, since a tag named like it would stand for it.
  - **A tag and a branch literally named `refs/remotes/origin/main` at X do not shadow it either:** the full refname resolves first, and git only warns. `onmain` plants both.
  - **`onmain` (new, host-only)** runs the ON-MAIN lines and `all` in that repo, eight checks: tag, name, checkout, pass, all-tag, all-ref, all-name, all-main. The checkout is dirty, so an `all` that passes its on-main check stops at the clean-checkout refusal, never at a build.
  - **Mutants:**
    - OM01: the dispatch's bare `origin/main`;
    - OM02: `all`'s bare default;
    - OM03: `all`'s refname check;
    - OM04: `all`'s sha check;
    - OM05: the dispatch's sha line;
    - OM06: the dispatch's HEAD line.
    - Each is killed by its own check.
  - The tag ruleset is out of the repository and the owner's call; this fix does not depend on it.
- **F36 · the PR's release job no longer reads the event's `base.sha` · fixed** · `release.yml`
  - On a pull request the job builds `git merge-base HEAD refs/remotes/origin/main` as `all`.
  - So an edited base cannot leave it building a stale commit, as run 51727460630 did (it refused `2c6d083`). The PR steps behind it, `dry`, `planted.sh`, `consumer-verify-test.sh` and enforcing, now run.
  - **The workflow step itself is exercised only by CI's release job, on this push.** Locally I ran the commands it runs: `all` on the merge base, `dry`, `planted.sh` and `consumer-verify-test.sh` (evidence below).
- **F37 · F29 dropped a shard silently · fixed** · `tests/mutants.sh --labelled`/`--unlabelled`, `tests/ci/shard.sh`, `tests/ci/aggregate.sh`
  - `--labelled` ends with `labelled-record`, and only once it read every log; otherwise it exits 1 and writes none.
  - `shard.sh` sets `crc=1` when the count fails.
  - `--unlabelled` refuses with exit 2 a record whose shard ran cases without exactly one `labelled-record`.
  - `aggregate.sh` drops the sentinel before `route aggregate`.
  - **The record's path is verbatim:** `shard.yml` writes `ran.txt` whole into a `<<END_OF_RAN` output, and `ci.yml` prints each back to `ran-N.txt`.
  - **New checks:** `labelrecord:sentinel` and `labelrecord:dropped`. `unrecorded` now plants a record that has its sentinel but no `labelled` line, so LR03 stays killed by its own check.
  - **Mutants:** LR04 and LR05.
  - **`shard.sh`'s `|| crc=1` has no check of its own.** It is labelled `belt-and-suspenders:`, backing the aggregate's refusal, so the shard that failed to count goes red too.
- **F38 · the verifier read a member before checking it is a regular file · fixed** · `tools/tviburi-release/src/main.rs` `verify`
  - **Every file `verify` reads goes through one helper, `read_regular`:** `symlink_metadata(..).is_file()`, then the read. That covers each member in the release directory and each file the MANIFEST pins under a Renode root.
    - A FIFO, a device or a symlink is refused at once ("not a regular file"), never read.
    - "no MANIFEST" now names its cause.
    - The five files pinned in the image (the two assemblies and three stock files) are all regular, measured in the image. So the root's reads follow the ruling as written, with no exception for symlinks.
  - **New plants:**
    - in `t_verify`, M (`MANIFEST` a FIFO), N (`LEDGER.jsonl` a FIFO) and O (the root's `Renode.dll` a FIFO), each under `timeout 60` so that a regression fails and does not hang;
    - in `consumer-verify-test.sh`, `fifo`: a tarball whose `MANIFEST` member is a FIFO, which the consumer's tar extracts. It now has 18 plants.
  - **Case L's check changed.** It asserted that the verifier read the symlinked `Tviburi.cs` through to its right bytes. The verifier now must not read through a symlink, so L asserts `FAIL Tviburi.cs: not a regular file` beside `FAIL not regular files: Tviburi.cs`. L still fails, now by two lines.
  - **Mutant:** VF06 (the helper's check). The reduction pass merged the two copies of the check, so one mutant covers both.
- **F40 · `planted.sh`'s P5 had not failed as planted since F25 · fixed** · `ci/release.sh verify`
  - **Found** by running the release job's PR steps locally for F36.
  - **The cause:** on a failed verify, `verify` printed only the last five lines. F25's "the directory holds…" line pushed P5's restatement line out of them. Checked on `91eaba2`'s own `ci/release.sh verify`, on the same planted directory: the pwr line is not printed.
  - **Why CI never saw it:** on every earlier #113 push, the PR release job failed at `all` on the stacked base, before `planted.sh` ran. F36 ends that.
  - **The fix:** `verify` prints every FAIL line, then the rest of the last five (a build's error). P5 now fails as planted. `planted.sh` runs only in the release job, so this row has no mutant.
- **F39 · my slip: I pushed `91eaba2` before asking for the retarget** · process
  - **What it cost:** #113's base was still #112's branch, whose head `2c6d083` the squash left off main. So the `release` run on that push (51727460630) refused `2c6d083` and judged nothing of this change.
  - **I compounded it:** I recommended closing and reopening the PR to get a fresh run, which is forbidden.
  - **The rule:** ask for the retarget BEFORE the push that needs it, and never kick CI with a close-and-reopen, an empty commit, or a base edited and edited back. F36 removes the release job's dependence on the payload's base.

**Evidence (Furnace, from `git archive` snapshots and shared clones, under my container lock, 05:33Z–05:55Z, load 4–7):**
- **Cases:** `unit`, `verify` (M, N and O included), `mutverdict`, `onmain` and `labelrecord` pass.
- **Mutants, each killed by its expected check:** OM01–06, LR01–05, VF01–06 and MV01–13. VF01–06 were rerun on the final head.
- **The release job's PR steps, on `8588af1`:**
  - `all` on the merge base `2a1b1d9` (= `origin/main`): two builds byte-identical, `verify` passed;
  - `dry` on the head passed.
- **On the final head:**
  - `planted.sh`: P1–P5 each fail as planted;
  - `consumer-verify-test.sh`: all 18 plants hold, `fifo` included.
- **The aggregate end to end on `91eaba2`'s eleven records,** rebuilt from the shard logs with this head's `mutants.sh` and `aggregate.sh` on `91eaba2`'s tree: 1500 expected (583 cases, 917 mutants), 1500 ran, rc 0. With shard 5's `labelled-record` removed it fails and names `ran-5.txt`.
- **The table:** 926 rows, 0 stale, ids unique, six columns, ASCII.

Reduction pass (diff): −3 lines net (the helper: main.rs −1, its rows −2) · 1 duplicate removed (the regular-file check, written twice in `verify`, is one helper with one mutant) · 0 dead paths removed · 1 protected kept (`shard.sh`'s `|| crc=1`, labelled) · 1 finding below
- **The finding:** the full-sha check is written twice, in the dispatch's ON-MAIN lines and in `ci/release.sh all`. Both copies are deliberate. The workflow's must run before any script of the checked-out tree, while `all` guards every other caller. Each has its own mutant (OM05, OM04). They are reported, not labelled, since the review specified both.

### The push of `67c8d4d` (2026-12-25T07:49Z): the release job's first full run on a pull request

- **F41 · `consumer-verify-test.sh` did not make its scratch folder · fixed** · `spike/2100/consumer-verify-test.sh`
  - **Found** by release run 51750302766 on `67c8d4d`. F36 worked: the job built the merge base (`all`: VERIFY PASS), `dry` passed, and `planted.sh`'s P1–P5 each failed as planted. The consumer step then failed at its first line: `mktemp: failed to create directory via template '/home/runner/work/_temp/consumer/consumer-t…'`.
  - **The cause:** the script ran `mktemp -d` in `$TVIBURI_SCRATCH`, and `release.yml` sets that to `$RUNNER_TEMP/consumer`, which nothing makes. `planted.sh` and `tests/1301/ci-enforcing.sh` each `mkdir -p` their folder first. I wrote this line in F25, and every local run of mine passed a folder that already existed.
  - **Why CI had not seen it:** before F36, every pull request's release job stopped at the base check.
  - **The fix:** the same `mkdir -p`.
  - **The check:** `release.yml`'s pull-request steps, run on Furnace on the fix as the workflow writes them, in a fresh `RUNNER_TEMP` whose subfolders did not exist:
    - `all` on the merge base, `dry`, and `planted.sh` P1–P5;
    - the consumer test: 18 of 18;
    - enforcing: ENFORCING PASS.
  - **Proved as CI runs it** (the architect's 08:30Z ruling): each script run on `fc97a3e`'s dry tarball, with `TVIBURI_SCRATCH` set to `<a fresh mktemp -d>/consumer`, a path that did not exist:
    - the fixed script: rc 0, all 18 plants hold;
    - the old script (`67c8d4d`'s): rc 1, no plant run, and `mktemp: failed to create directory via template '…/consumer/consumer-test.XXXXXX': No such file or directory`, the failure in the CI log.
  - **The lesson:** I had run each of the release job's steps by hand, never the job as CI runs it. A run of the job's steps as written, in a fresh runner folder, would have caught this before the push.

### The delta review of `69eadbf`, the merge and `fc97a3e` (architect, 2026-12-25T08:55Z): two fixes and three rows, in one push

- **F42 · `twice` ran with errexit off, so a failed extraction went unnoticed · fixed** · `ci/release.sh`
  - **The finding** (the review): `twice` is only ever called inside `h=$(twice … | tee | tail)`. Without `inherit_errexit`, bash drops `-e` in a command substitution, so a failed `git archive | tar`, or `find … touch`, in `extract` went on. A tree missing files, or one whose mtimes were never perturbed, could build twice, identically, and pass.
  - **Measured first** (bash 5.2, on Furnace), on a function that fails mid-pipeline, called inside `h=$(f | tail -n 1)`:
    - without `inherit_errexit`, it goes on;
    - with it, a plain call aborts (rc 1, unnamed);
    - **but called as `f || fail`, it goes on even with `inherit_errexit`.** bash runs the left side of `||` with `-e` off, and the function's status is its last command's.
    
    So the fix as worded (`inherit_errexit`, and `|| fail` on each call) would not catch a failed `tar` in `extract`.
  - **The fix:**
    - `extract` chains its steps with `&&`, so its status is its first failed step's;
    - each call names the failure: `RELEASE FAIL: the extraction of <commit> into a.tree (umask 022, mtimes 2000) failed`, and the same for b.tree;
    - `shopt -s inherit_errexit` is added, labelled `belt-and-suspenders:`. Every step of `twice` now checks its own status, so it keeps `-e` there for a step added later without one.
  - **Plants** (`t_onmain`, in its planted repository, with the checkout made clean, and stubs on `PATH`):
    - `extract-tar`: a `tar` that extracts and then exits 1;
    - `extract-touch`: a `touch` that exits 1.
    
    Each must give the named FAIL and rc 1, with no build reached: a `podman` stub fails any build and is checked for.
  - **Mutants:**
    - OM09 (the `&&` after the extraction, made `;`): killed by `extract-tar`;
    - OM10 (the call's `|| fail` dropped): killed by `extract-touch`.
  - **The mutant the review asked for, `inherit_errexit` dropped, survives, measured:** with each step checked, no reachable step depends on it. It is protected redundancy, so it has no row.
- **F43 · main resolved by `rev-parse`, so a tag named like the remote ref stood for it where the ref is missing · fixed** · `ci/release.sh`, `release.yml`
  - Both `all` and the dispatch resolve main with `git show-ref --verify --hash`, so only the exact ref counts. A missing ref fails as `RELEASE FAIL: refs/remotes/origin/main is not a ref here`.
  - **Plants** (`t_onmain`, a second repository with no `refs/remotes/origin/main` and a tag named so at HEAD): `noremote` (the dispatch) and `all-noremote`.
  - **Mutants:** OM08 and OM07, each `rev-parse` back.
- **F44 · the review's rows, closed where cheap:**
  - **The PR's merge base (F36) had no test:** `release.yml`'s build lines now sit between `PR-BASE` markers. `t_onmain`'s `prbase` runs them on a head off main: the merge base on a pull request, the commit dispatched on a dispatch. Mutant OM11 (`rev-parse HEAD`) is killed by it.
  - **The consumer test's `fifo` plant had no timeout:** it now runs under `timeout 600`, so a verifier that read the FIFO fails the plant and does not hang the job.
  - **`t_onmain` ran the dispatch lines under `bash -eo pipefail`:** they now run under `bash -e`, as GitHub runs a step (`shell: /usr/bin/bash -e {0}`), and the test says so.
- **OM01 re-anchored:** F43 rewrote the dispatch's on-main line, so OM01, which puts the bare `origin/main` back, now anchors on `git merge-base --is-ancestor HEAD "$main"`. It is still killed by `onmain:tag`.

**Evidence** (Furnace, from `git archive` snapshots and a shared clone, under my containers lock, 08:33Z to 08:40Z, load 19 to 32):
- **Cases:** `onmain` (13 checks), `labelrecord`, `mutverdict` and `verify`: ALL PASS.
- **Mutants, each killed by its expected check:** OM01 to OM11. A temporary row dropping `inherit_errexit` read ALIVE, as measured above.
- **The table:** 958 rows, 0 stale.
- **`release.yml`'s pull-request steps, run as written** (`r10/sim.sh`: `all` on the merge base, `dry`, `planted.sh`, the consumer test, enforcing), in a fresh `RUNNER_TEMP`: all rc 0, ENFORCING PASS.

Reduction pass (diff): −1 line net in `ci/release.sh`'s summary (the `rev-parse` of main replaced by the `show-ref` result: 1 duplicate removed) · 0 dead paths removed · 1 protected kept (`inherit_errexit`, labelled) · 0 findings
