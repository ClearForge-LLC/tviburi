# TVI-WO-1310: the memory budget judged on the kernel's high-water mark

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main`, named in the kickoff.
**Branch:** `wo/tvi-1310-budget-vmhwm` (the builder's local draft `wo/tvi-budget-vmhwm` may be its start).
**Author:** Claude (architect) · **Builder:** standard tier, with an adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-24, after v0.3.0. **Cadence:** measure first, one stop only if a prediction fails, then one PR.

**Why now.** `TVI-WO-1309` S7's first CI run (#104, job 159421010373) refused `spread` on **main's** boots:
- the sampled peaks (`peak_tree_vmrss_kib`, polled every 0.1 s) spanned 686,188–721,600 KiB;
- the kernel's high-water mark for the same ten boots (`vmhwm_kib`, already a column) spanned 717,640–722,324 KiB, on both sides;
- the sampler missed the high-water mark by up to 31,452 KiB, in 6 of 10 boots.

The judge refused the sampler, not the memory. The re-run passed (+0.5 MiB). On 2026-12-07T02:41Z the architect ruled VmHWM "a column, not judged", because on Furnace every outlier's VmHWM equalled its peak. CI's 4-core runners show that no longer holds, and this work order reverses that ruling.

**Grounds:** `tools/tviburi-budget` (its header is the judge's contract); `tests/1301/ci-memory.sh` and `replay-1301.sh` (what `peak` and `vmhwm` each measure); `TVI-WO-1309.FEEDBACK.md`'s 1309-F22 and § S7's budget lines; `RUL-14` (a gate's arithmetic is a program).

> **What this is.**
> - **(1) Measure first,** with predictions committed before any measurement:
>   - What `peak_tree_vmrss_kib` sums (which processes) and what `vmhwm_kib` covers (one process, or the tree). If they don't cover the same processes, say how to compare them honestly.
>   - On every CI budget log reachable (`gh api`, the last 20 runs or as many as exist) and on 1309-F22's 30 Furnace boots: how often peak < VmHWM, by how much, and whether the judge's verdict would change under each candidate.
>   - **The candidates:** (a) judge on `max(peak, vmhwm)` per boot; (b) judge on `vmhwm` alone; (c) keep `peak`, and refuse `spread` only when VmHWM spreads too.
>   - **Stop** only if a candidate would turn a refusal into a pass that VmHWM itself doesn't support, or if the two measures cover different processes in a way no candidate handles.
> - **(2) Build the one the measurement supports,** with the lean (a). The header's contract states which number is judged and why. A boot with no VmHWM falls back to its peak and says so, by name.
>
> It is NOT a change to the budget (32 MiB), the ceiling (1,572,864 KiB), the boot count, or the GC pin.

## Acceptance

- The judge's unit tests cover:
  - a boot whose peak is under its VmHWM (judged at VmHWM);
  - a boot with no VmHWM (judged at peak, named);
  - a planted spread that VmHWM confirms (still refused).

  Each test has a mutant.
- **The three logs:** the judge, re-run offline on the rows of #104's two CI runs, passes both. On 1309-F22's Furnace rows it refuses exactly where VmHWM spreads.
- `docs/work-orders/TVI-WO-1310.FEEDBACK.md`, with every prediction scored.
- CI green.

## Fences

- **Fence:** `tools/tviburi-budget`, `tests/1301/ci-memory.sh`'s judge call only, their tests, `spike/1310/`, `docs/work-orders/TVI-WO-1310*`.
- **Not:** the steering documents, the release, any guard, or `replay-1301.sh`'s sampler (the out-of-process sampler stays in the backlog, 1309-F22).

## Flag-and-stop conditions

- After (1), only as stated there.
- A change outside the fence.
