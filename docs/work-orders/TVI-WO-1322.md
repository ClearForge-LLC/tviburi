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

## Amendment 1 (2026-12-27T11:15Z): the shape, after step 0

**Step 0 found about 47 racing sites, not 2, and three of them fail open.** Under `pipefail`, a `!`-negated site goes falsely green in exactly the state it forbids (`set -o pipefail; ! yes | grep -q y` gives 0):
- **C, fail-open:**
  - `tests/spike.sh:1139`, both halves: `starts` writes 4170 bytes, past one pipe block;
  - `tests/spike.sh:1144`, `holders()`: a large fd table drops a holder, and `holders=0` passes.
- **A, falsely red:** the WO's two, `ci-enforcing.sh:115` and `ci-memory.sh:174`.
- **B, falsely red:** about 40 bare `console NAME | grep -q` instances in 11 harnesses. This is 1314's timer-registrations flake.
- **Listed, not counted:** `:853` and `:880` have the shape but don't race in practice. 15 `| head` and `grep -m1` sites go to a FEEDBACK row.

**Ruled: (1), the builder's recommendation.**
- **B:** one `tests/console.sh` holds the harnesses' one `console()` (today 11 copies) and `has NAME GREP-ARGS…`, which captures and then greps. B's sites become `has …`. One pinned plant on `has` (1.2 MiB after the line, 50 of 50), and one mutant restoring the pipe inside `has`, killed 50 of 50.
- **A and C:** each of the five sites gets a captured variable, a pinned plant running that line's expression on a planted input, and a mutant.
- **A lint in `tests/spike.sh`** refuses the bare forms from coming back, with its own mutant.
- **The pin** is the first allowed CPU, read from `Cpus_allowed_list`, never a literal.
- **Fixed:** nothing any check accepts changes, and the reduction pass removes the 10 duplicate `console()` copies.
- **Priority:** C first. Its three fail-open sites are the reason this WO matters.
