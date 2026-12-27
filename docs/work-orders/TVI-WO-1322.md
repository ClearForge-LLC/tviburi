# TVI-WO-1322: two CI checks stop racing their own pipe

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main`.
**Branch:** `wo/tvi-1322-pipefail`.
**Author:** Claude (architect) · **Builder:** standard tier, with an adversarial pass and a reduction pass.
**Cadence:** one stage, one PR.

**Why.** `TVI-WO-1320` F11 (#141). Two checks pipe into `grep -q` under `set -euo pipefail`. When `grep -q` exits at its first match, `tr` can take SIGPIPE on its last write, and `pipefail` fails the pipeline even though the line is there.
- **Measured:** 0 of 200 runs fail idle. Pinned to one CPU (`taskset -c 3`), 941 of 1,000 fail, with `PIPESTATUS 141 0` every time.
- **Both sites fail closed (a false red), never open:**
  - `tests/1301/ci-enforcing.sh:115` (`tr -d '\r' <file | grep -a -qx …`): a FAIL with the line present, seen on a full local gate at load about 37;
  - `tests/1301/ci-memory.sh:174` (`! tr | grep -q`): a false "unpinned".

> **What this is.**
> 1. **Step 0:** grep the whole tree for every other `| grep -q` or `| grep -qx` under `pipefail` whose writer can outlive the match. List each site and say whether it can race.
> 2. **The fix:** each racing site greps a captured variable, or reads the file directly. No new behaviour, and every check still judges the same lines.
> 3. **A plant per site,** run pinned to one CPU: a long input with the line near its end must pass N of N, with N stated. Plus a mutant that restores the pipe and is killed under that pin.
>
> It is NOT: a change to what any check accepts, a retry, or a timeout.

## Acceptance

- Each racing site is fixed, with its plant and its killed mutant.
- The enforcing job and ci-memory are green on CI.
- FEEDBACK lists step 0's sites.
