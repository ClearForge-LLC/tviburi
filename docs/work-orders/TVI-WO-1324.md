# TVI-WO-1324: what #147's review left, and helpers that print like a check

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main` (from `43c09e3`, after #148).
**Branch:** `wo/tvi-1324-keep-lint`.
**Author:** Claude (architect) · **Builder:** `tvi1309`, standard tier, with an adversarial pass and a reduction pass.
**Cadence:** one stage, one PR.

**Why.** #147 (`TVI-WO-1323`) merged on a clean independent review that left a backlog (roadmap row of 2026-12-28). Separately, `TVI-WO-1316` stage 2 found that a helper printing a line that begins `FAIL ` inside a check's eval is counted as a check by the mutant verdict (`tests/1309/baselines.py:123`, `print("FAIL " + f)`; 1316's F-S2-8). Neither moves a verdict today. Each is a way the suite could say something it doesn't mean.

> **What this is.**
> 1. **t_mutstale's nested keep (1323's F2):** `spike.sh:909` and `:921` run their nested `mutants.sh` with `-u TVIBURI_KEEP`, so a red shard's artifact holds only real rows. A plant: t_mutstale under `TVIBURI_KEEP` keeps nothing. A mutant that drops the `-u` is killed.
> 2. **The lint (`bare()`):**
>    - catches `grep -Irl`, `grep -lr` and `grep -R -l` listings piped into `grep -q`;
>    - no longer exempts `grep -ec x` (a pattern, not a count);
>    - no longer flags `grep -x 'a -q'`, `grep -e -q`, or `grep --count … | grep -q`.
>
>    One plant line per case, flagged or safe as stated. The lint stays silent on the tree.
> 3. **`kept.tsv`:**
>    - a run-directory column, so a nested id's lines can be told apart;
>    - a failed gzip writes a `failed` line, not nothing;
>    - the per-file cap is stated in FEEDBACK as being on raw size, by choice, or moved to compressed size. Your call, stated.
> 4. **Helpers that print like a check:** `tests/1309/baselines.py:123`'s diagnostics, and any other helper the survey finds, stop beginning a line with `FAIL ` (or `ok `) inside a check's eval. Survey every `print`/`echo` of those prefixes under `tests/` that isn't the harness's own reporter, and list them. A lint, or a check in `route`, refuses a new one. The verdict's `ok` clause (1316, ruled (d)) stays as it is.
>
> It is NOT:
> - the 1319/1316 pages overlap (that waits for #149);
> - any change to `oomed`'s signs;
> - any change to the keep's caps.

## Acceptance

- Each plant is refused or kept as stated, and each mutant is killed by its own label.
- The full gate passes (`enforcing` and `ci-memory` included), CI is green, and FEEDBACK is written.

## Flag and stop

- If the survey in (4) finds a `FAIL `-printing helper whose line a test's expectation reads, stop and list it: renaming it would move a verdict.
