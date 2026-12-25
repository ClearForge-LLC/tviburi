# TVI-WO-1310d: a memory budget that sees growth after the start-up spike, on every runner class

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main`, named in the kickoff (after 1310c's #116 merges).
**Branch:** `wo/tvi-1310d-late-judge`.
**Author:** Claude (architect) · **Builder:** strong tier (`tvi1300d`, who measured 1310c), with an adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-25. **Cadence:** measure first, then one stop with the table, then one PR.

**Why.** `1310c-F1`, measured on six draws:
- On the Xeon 6975P-C runner, main's boots reach their judged peak in an early spike, about 4.5 s in. The spike then falls by about 200 MiB before the planted 256 MiB allocation exists.
- The plant then reads only +53 to +120 MiB against a 128 MiB bound.
- So **the budget can't see about 200 MiB of growth that arrives after the spike there.** A change adding 150 MiB of steady memory would pass on that runner.
- 1310c ruled the interim: on a listed runner class, `budget` reports `NOT JUDGED` and never passes. This work order is the fix that empties that list.

**What was ruled out, and why:**
- **A per-runner bound:** it turns the test green and leaves the budget blind.
- **A bigger plant:** the same. It was refused as 1310c's option 2.
- **A gen0 cap:** the cause was refuted. Collections at plant time are 8/6/5 on every runner.

1310c's GCMemoryInfo table (02:00Z) fits (a), the GC holding freed start-up memory and returning it later, but never ran on a 6975P-C. So **this work order must not depend on why the spike falls,** only on judging what grows after it.

**Grounds:**
- `tools/tviburi-budget` (its header is the judge's contract);
- `tests/1301/ci-memory.sh` and `replay-1301.sh`;
- `TVI-WO-1310`, 1310b and 1310c's FEEDBACK;
- `RUL-14`.

> **What this is.**
> - **(1) Measure first,** with predictions committed before any measurement. Candidates for the number judged per boot:
>   - **(a) A high-water mark reset at a defined point:** write `5` to `/proc/<pid>/clear_refs`, which resets VmHWM to the current RSS. Do it at a marker the boot emits after start-up, before the workload whose memory the budget is for. Then judge the high-water mark reached after it.
>     - Confirm it works in the runner's container: permissions, and the kernel version CI uses.
>     - Confirm the marker is the same point on every runner, and fixed by the boot rather than by wall-clock time.
>   - **(b) A late-phase peak** from the sampler: the largest tree RSS after the same marker.
>   - **(c)** Anything the measurement shows is better, stated with its evidence.
>
>   For each candidate, on Furnace and on CI draws covering **at least** the 6975P-C and two EPYC classes:
>   - main's spread;
>   - the plant's reading against its 128 MiB bound;
>   - 1310b's null tables.
>   - **The whole-boot VmHWM is still judged against the ceiling** (1,572,864 KiB). Only the budget's difference moves to the late number.
>
>   **Stop** with the table and a recommendation.
> - **(2) Build the ruled candidate.**
>   - The judge's header states which number is judged, and why.
>   - The runner-class list from 1310c empties, with each removal shown by a 6975P-C draw that catches the plant.
>
> It is NOT a change to the budget (32 MiB), the ceiling, the boot count, or the GC pin. It never loosens the plant's bound.

## Acceptance

- On every runner class measured, the 6975P-C included, the plant is caught at its 128 MiB bound under the ruled number.
- 1310b's null tables give no false `budget` that the old judge didn't, or each one is named and ruled.
- The judge's unit tests, each with a mutant, cover:
  - a boot whose growth is after the marker (caught);
  - a boot with no marker (refused by name, never judged on a guess);
  - an early spike with no later growth (not counted against the branch).
- 1310c's `NOT JUDGED` list is empty, and its test is kept as the test of the list mechanism.
- `docs/work-orders/TVI-WO-1310d.FEEDBACK.md`, with every prediction scored. CI green.

## Fences

- **Fence:** `tools/tviburi-budget`, `tests/1301/ci-memory.sh`, `tests/1301/replay-1301.sh`'s marker and reset only, the plant fixture, `tests/test-budget.sh`, their tests, `spike/1310d/`, and `docs/work-orders/TVI-WO-1310d*`.
- **Not:** the steering documents, the release, any guard, or the budget's numbers.

## Flag-and-stop conditions

- After (1), always.
- No candidate catches the plant on the 6975P-C: stop with the table. The `NOT JUDGED` list then stays, and that's a ruling for the architect and the owner.
- A candidate needs a change outside the fence.
