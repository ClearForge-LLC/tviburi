# TVI-WO-1312 (1): measured on `main` (`1f6dfd4`), 2026-12-24 14:30–15:00Z

By `tvi1312`. The predictions are in `PREDICTIONS.md` (commit `ec13e31`, made before any of this ran). Every container ran through `~/bin/capped-run` in the pinned image `1e0ab105…`, unless a row names another image. The work was under `/scratch/forge/tvi1312-work`. The load average is given with each timed figure.

## The predictions, scored

| # | Predicted | Measured | Held? |
|---|---|---|---|
| P1 | The router edited to class everything `docs` prints `class=docs`. | It prints `class=docs`, exit 0. But **the router's own tests fail on it** (5 of 14), so `route.sh` would go red. A narrower edit (`is_docs` true under `tools/tviburi-route/`) passes all 14 tests and prints `class=docs`. **The inventory still refuses it: 43 failures**, including "classed as documentation, but it is not Markdown". | Held for `classify`. The setting it runs in is stronger than I assumed. |
| P2 | PR runs upload an artifact named for the base sha. | 19 of the 24 `tviburi-release-*` artifacts come from `wo/*` PR runs, each named for its base. One name (`8be4b0f5e7ae`) was uploaded by three runs. | Held |
| P3 | All three tags rebuild to the asset digest. | v0.1.0 `f364ecc7…`, v0.2.0 `a85c7f05…` and v0.3.0 `672842c2…` are byte-identical to the published assets (load 3.4). Not predicted: **v0.3.0 built in Aethelgard's `5072d92f` is identical too.** | Held |
| P4 | No attestation for v0.3.0. | **There is one:** GitHub's automatic release attestation (in-toto `release/v0.2`, initiator `github`). It binds tag v0.3.0, commit `ddeaad6` and the asset's sha256. It names no workflow run, so it is not build provenance. | **Failed** |
| P5 | 1 to 20 wrong kills. | All 825 are killed in main's green run `51589351279`. One is killed by a wrapper's "exited 1 with no verdict" (`H21-afNoSourceHold`). Run locally, **H21 does not compile** (`CS1061: 'bool' does not contain a definition for 'HasValue'`): no guard loads, and the harness counts it killed. The other 824 cannot be judged without an expected column; that is F24 itself. | Held (1). The audit's "the mutants compile" is wrong for H21. |
| P6 | A zero-check case passes; 0 real ones. | The planted `pwr-zero` gives `RAN pwr-zero`, `ALL PASS`, exit 0. In main's run, all 565 cases have at least one `ok`: 533 have one, 32 have more. | Held |
| P7 | The two timed cases: 0 failures in 10 each. | 0 of 20, with the 1-minute load at 4.42–13.11. By arithmetic, one ADC cycle either side of rate2's EOC loses its 395.5-against-396 separation. | Held |
| P8 | `verify` passes with `Evil.cs`, and with no tarball. | `VERIFY PASS` both times. (`Evil.cs` appended inside the tarball does fail.) | Held |
| P9 | `tviburi-check` passes a wrong `end` version and a wrong guard class. | `CHECK PASS` both times. | Held |
| P10 | The Renode assemblies and stock files are equal in `5072d92f`. | `Renode.dll` `5734eb0c…`, `Infrastructure.dll` `ddb19d7b…` and the three stock `.repl` are identical in both images, and equal to `pins.tsv`. | Held |
| P11 | python3 is in the image. | Python 3.13.5, `/usr/bin/python3`, in both images. | Held |

## Measured without a prediction (orientation, recorded in `PREDICTIONS.md`)

- **Rulesets:** no force-push, PR plus one approval, tags by admins only. **No status check is required.**
- **v0.1.0** is `immutable: false`. Making it immutable would change a published release, which is out of scope.
- **Aethelgard's `container/IMAGE` moved to `5072d92f` on 2026-11-30** (#442). Tviburi has tested on `1e0ab105` since.
- `5072d92f` carries Tviburi v0.1.0 at `/opt/renode/tviburi` (`spike/1300d/RESULTS.md:219`). Nothing in Tviburi's `tests/`, `scripts/` or `ci/` reads that path (grep), so the audit's loop is inert today.
- **F18 inventory** (subagent, totals spot-checked by me):
  - 47 `.py` files, 5,374 lines (2,436 in `tests/`);
  - about 95 `python3` calls in tracked shell (65 inline snippets, about 680 lines);
  - `tests/spike.sh` is 1,184 lines;
  - no tracked `.pyc`.
  
  The audit's "4,426 lines in 38 files" is stale.

## The table

The "consumer" column says what a consumer (Aethelgard) must change.

| Finding | Reproduced on `main` | Fix (options; **lean**) | Cost | Consumer |
|---|---|---|---|---|
| **F15** the change routes itself | A careless `is_docs` edit is already caught by the router's tests and inventory (P1). A deliberate edit is not caught by anything inside the PR, by reading: `route.sh`'s last line, or `ci.yml`'s `grep` of `class=`. A `pull_request` run uses the PR's own `ci.yml`, and no ruleset requires `ci`. | **(a)** `ci.yml`'s route step computes, with git and not the router, whether the diff touches `tools/tviburi-route/`, `tests/ci/` or `.github/`, and forces `class=code` if so. Only an edit to `ci.yml` can defeat it, and that edit is in the diff the reviewer reads. (b) Also classify with the base commit's router. Same reach as (a), plus one more cargo build per PR. (c) **The only closure:** an org ruleset that requires a workflow from `main`, or requires `ci`. That is the owner's permission, so it is a stop item. | (a) ~15 lines in `ci.yml`, plus a planted adversarial case that runs the step's script on a fixture whose router says `docs`. (b) +~20 lines, +~1 min per PR. (c) owner. | none |
| **F16** release provenance | P2: 19 PR-run artifacts named for base shas. By reading, a dispatch runs the dispatching branch's `release.yml`. `ci/release.sh` refuses only a commit not on main; the steps around it are the branch's. P3: every tag reproduces. P4: a GitHub release attestation exists. | **(a)** PR runs upload nothing, or upload under `tviburi-dry-<head sha>`. A dispatch from any ref but `refs/heads/main` fails its first step. The fixed artifact name for a dispatch is unchanged. The same limit as F15: only `s25_create_release` checking the run's `head_branch == main` and its event closes it, and that is the S25 architect's (`RUL-09` (f)). **(b)** A scheduled job (weekly, and on dispatch) rebuilds each `v*` tag in that tag's pinned image and compares with the asset's digest (read-only token). **(c) Build provenance: lean no.** Reproducibility (b) is a stronger check than a signed claim. The release attestation already binds tag, commit and digest. And provenance needs `id-token: write` and `attestations: write`, which breaks `release.yml`'s "only reads". Available, because the repository is public. | (a) ~10 lines. (b) a workflow of ~40 lines plus `scripts/release-check` (~40 lines), with a planted wrong digest it must refuse; about 3 min per tag per run. (c) ~10 lines plus a permission change. | none for (a) and (b). (c): an optional `gh attestation verify`. |
| **F24** mutants and wrappers | P5: H21 does not compile and counts as killed. P6: a zero-check case passes. P7: 0 of 20 timed failures. Two readers of the format would break on a sixth field: `mutants.sh`'s bash `read` (the last variable swallows it) and `t_mutstale`'s plant rows. The router reads only the id. | **(1) A sixth column, `expect`:** the test whose `FAIL` must kill the mutant (one of column 5's). `mutants.sh` attributes each `FAIL` to its test by spike.sh's `RAN` markers. `killed` requires a `FAIL` in `expect`'s block; a `FAIL` only elsewhere prints `WRONG <id> by: <test>`, which counts as not killed. **(2) A mutant whose tree does not build is `BROKEN`, never killed:** `error CS####` or a rustc `error[E` in its outputs. The column alone would not catch this, because a non-compiling C# mutant fails every check, the expected one included. **(3) One wrapper** for the nine `t_<suite>` copies: a case passes only with at least one `ok`, and a "no verdict" exit is a `FAIL` that never kills. **(4)** A converter: `expect = tests` for the 756 single-test rows; for the 69 multi-test rows, 57 from main's kill text and 12 by a run. 1311 re-runs it on its new rows. **The timed windows and `hzpllon`'s `rc = 1 -o 3`: see Q4.** | (1)–(3) ~120 lines in `mutants.sh` and `spike.sh`, minus ~80 from the merged wrappers. (4) 825 changed table lines in one commit, plus a ~30-line converter. Plants: a wrong-kill row, a broken row and a zero-check case. CI time: negligible. H21's row must be made to compile. | none |
| **F25** one verifier | P8: `verify` passes with `Evil.cs` and with no tarball. P9: `tviburi-check` passes a wrong `end` version and a wrong guard class. Neither verifier checks the `stock` lines against a Renode root. | **One verifier, the POSIX sh one** (`spike/2100/consumer-verify.sh`, which is outside the fence: see Q5), moved to `scripts/tviburi-verify`. In a directory mode it refuses any file but the tarball's members and a missing tarball. With RENODE_ROOT it checks the `stock` lines. `tviburi-release verify` is removed, and CI runs the shell. **Shipped:** as a tarball member bound by a `file` line (the work order's wording). A consumer must check the shipped verifier's own bytes against the pinned MANIFEST before running it, which is circular, so its gain is "one verifier", not trust. **`tviburi-check`:** the `end` record's `model_version` must be the expected one; `end.guard` must equal the witness's; and `--expect` takes an optional `guard=<Class>` per peripheral, which `ci-enforcing.sh`'s expect file sets. | ~+60 / −110 lines; `tviburi-check` ~40 lines plus 4 unit tests. The next release hash moves anyway, because `tools/tviburi-release/src` is a source. | **A new tarball member:** every consumer's exact-member check adds it. Under `RUL-09` (e) that is a minor bump at the next release (v0.4.0). Aethelgard's `check-tviburi.sh` holds exactly four members today (it pins v0.1.0). |
| **F26** the digest once | **Live drift since 2026-11-30:** Aethelgard `5072d92f` against Tviburi `1e0ab105`. P10: Renode and the stock files are identical; v0.3.0 builds byte-identical in both. Live copies: `tests/spike.sh:17` (the one CI reads) and `spike/2100/consumer-boot.sh:10` (run by no workflow). `spike/1300d/out/f14-ab.sh` is a record. | **(a)** Re-pin `tests/spike.sh` to `5072d92f` in this work order; CI's full run on it is the proof. `tests/spike.sh:17` stays the one home, and `consumer-boot.sh` reads it (outside the fence: Q5). A scheduled job compares it with Aethelgard's `container/IMAGE` (a public read; the step only, no container). (b) The comparison only, red until a separate re-pin. | (a) 1 line plus ~25 lines of workflow plus a planted mismatch. A full CI run on the new image. | none (measured byte-identical) |
| **F18** (measure only) | See below. | **Lean: (c), plus part of (a).** | — | none |

## F18: what bears a verdict or makes a table, and three answers priced

| Item | Lines | Runs | Class | (a) in the image | (b) to Rust | (c) RUL-14 amended |
|---|---|---|---|---|---|---|
| `tests/1300/allowlist.py` and six `tests/130[2-7]/fields.py` | 610 + 1,082 | host | GENERATOR; CI holds the output byte for byte | Easy: the 7 compares already have a container nearby. +~10 s each | ~2,500 lines in `tviburi-release` (it already reads the tables) | Name Python as the generator language, held to the image's 3.13.5 |
| ~55 inline predicates (`records()`, `logged()`, check evals) in `spike.sh` and `tests/13*/*.sh` | ~600 | host | VERDICT | Costly: a container per call (hundreds per suite), or the whole harness in the image (no nested podman) | Each is an arbitrary expression: an evaluator, or ~55 hand-ported checks in `tviburi-check` | Name it the test harness's language, version-checked (`sys.version_info`) at each suite's start |
| `tests/mutants.sh`'s two snippets (stale scan, apply) | 20 | host | VERDICT and FIXTURE (decides kill or alive) | Easy | ~60 lines in `tviburi-route`, which already reads `mutants.tsv` | — |
| `tests/1309/baselines.py` | 124 | host | VERDICT | Easy | ~200 lines | — |
| `tests/130[5-7]/extract.py`, `tests/1301/ds12117-*.py` | 339 | host or image, held text only, not in CI | GENERATOR off CI | n/a | n/a | — |
| `tests/spike.sh` (bash) | 1,184 | host | harness | — | — | Already "shell for thin harnesses": not thin, but it calls programs |

**Lean:**
- **Amend `RUL-14` (c)** to say what is true: Python 3 is the test harness's predicate and table-generator language.
- **Move the seven generator compares into the image (a).** They are the "rules" path the audit named.
- **Port `mutants.sh`'s two snippets into `tviburi-route` (b)** while F24 rewrites `mutants.sh` anyway (+~60 lines).

The amendment is the architect's.

## Staging (two stages)

- **Stage 1, the suite proves what it claims:**
  - F24 (1)–(4), with the format change in **one commit** that converts every row; 1311 merges `main` after it;
  - F15 (a);
  - F26 (a);
  - F18's partial (a) and (b) if ruled.
  
  About 1,300 changed lines, 825 of them the table.
- **Stage 2, the release proves what it claims:** F16 (a) and (b); F25. About 600 lines.

Stage 1 goes first, because 1311 waits on the format commit.

## Questions for the ruling

- **Q1 (F15):** (a), (b) or both? And (c), a required workflow or a required `ci` check, goes to the owner. It is the only closure. It is the work order's "a permission this repository lacks (branch rules)" stop.
- **Q2 (F16):**
  - (a) and (b) as leaned?
  - (c) no, or should provenance be added, with the permission change to `release.yml`?
  - Ask the S25 architect: should `s25_create_release` refuse a run whose `head_branch` is not `main` or whose event is not `workflow_dispatch`? `RUL-09` (f) routes that change to them first.
- **Q3 (F24):**
  - The `expect` column at test granularity (sixth column, a test id), as above.
  - Or at check granularity: a label for the 140 row-mentions of the 32 multi-check tests (`conditions` 60, `manifest` 21, `adv-bench` 11, …).
  - **Lean: test granularity now.** One check per case in 533 of 565 cases.
  - H21's row must change so that it compiles: may I edit its text in the format commit? It is GPIO's, not 1311's guards.
- **Q4 (fence):** the timed windows (`tests/1307/adc.sh` rate2, `tests/1306/i2c.sh` nackpll) and `hzpllon`'s `rc = 1 -o 3` (`tests/1305/usart.sh`) are case expectations. They are outside 1312's fence and in 1311's ground.
  - **Measured:** 0 of 20 failures.
  - **Widening rate2 by one ADC cycle** loses its 395.5-against-396 separation; `AD12-sar` is still killed by `adc-sar`.
  - **Nackpll at one SCL period** puts the after-probe on STOPF.
  - **Lean:** don't widen. The flakes stay roadmap row 132's "until it recurs with its outputs". `hzpllon` gets one exit code from 1311, or from 1312 with 1311's agreement.
- **Q5 (fence):** F25's one verifier and F26's single home touch `spike/2100/consumer-verify*.sh` and `consumer-boot.sh`, which are outside the fence. May 1312 move `consumer-verify.sh` to `scripts/tviburi-verify` and point `release.yml`, `consumer-verify-test.sh` and `consumer-boot.sh` at it? And is the verifier shipped as a tarball member, with the next release a minor bump?
- **Q6 (F26):** re-pin to `5072d92f` in Stage 1 (a), or the comparison only (b)?
- **Q7 (F18):** the lean, which needs a `RUL-14` amendment from the architect?
