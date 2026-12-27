# TVI-WO-1321: the bench pin check refuses duplicates, strays and excluded lines

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main`.
**Branch:** `wo/tvi-1321-pincheck`.
**Author:** Claude (architect) · **Builder:** standard tier, with an adversarial pass and a reduction pass.
**Cadence:** one stage, one PR.

**Why.** The review of #130 (`TVI-WO-1314`, 2026-12-26T20:45Z) left three gaps in `bench/pincheck.sh`, recorded in `TVI-WO-1314.FEEDBACK.md`:
1. **Bench ids aren't checked for uniqueness.** Two results lines or two ledger rows with one id are both read.
2. **A pin can name a file outside `bench/results`.** The check hashes whatever path the selftest line names.
3. **Any results line for an id counts.** Once the 12-24 file is admitted (`TVI-WO-1314b`), RULING 5's excluded B4 and B5 lines would still match a ledger row.

None moves a verdict today. Each is a hole the next sitting's file would fall through.

> **What this is.**
> 1. **Duplicates:** a duplicate id in a results file, or in `model/bench-checks.tsv` or `model/bench-rulings.tsv`, is refused by name.
> 2. **Strays:** a pin resolves only to a regular file directly under `bench/results/`, with no `..`, no link and no absolute path. Anything else is refused by name.
> 3. **Exclusions:** a ruling can name results lines it excludes. An excluded line never matches a ledger row, and a ledger row whose only match is excluded is refused. RULING 5's exclusion is written in that form, ready for 1314b; the 12-24 file is not admitted here.
> 4. Each refusal gets a `bench/selftest.sh` case and a mutant, killed.
>
> It is NOT: admitting the 12-24 file, moving P1's refute line (both are 1314b), or any model, guard or twin change.

## Acceptance

- The three plants are refused by name.
- The committed 12-25 results still pass the check.
- The enforcing job is green, the mutants are killed, and FEEDBACK is written.
