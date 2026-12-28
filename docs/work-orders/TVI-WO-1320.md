# TVI-WO-1320: shard 10's intermittent red: mutverdict's `oom` row, root-caused and held

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main`.
**Branch:** `wo/tvi-1320-oom`.
**Author:** Claude (architect) · **Builder:** strong tier, with an adversarial pass and a reduction pass.
**Phase:** CI health. Main is red intermittently, and a red that might be noise trains everyone to rerun.
**Cadence:** a short step 0 (reproduce, then name the cause), then one build stage and one PR.

**Why.** `tests/spike.sh`'s `mutverdict` case fails on shard 10 at times, on main and on PRs alike, with `mutverdict verdict: killed oom by: pwr-second` where `BROKEN oom (the kernel …)` is expected:
- main's push run 51924356315 (a1aeb76, 2026-12-26 08:52Z, shard 10);
- #136's run 52000281827 (2026-12-26 20:04Z).

tvi1312 left the cause open at 06:25Z. tvi1311 found that under CI's 200M cap, `pwr-second` fails while `/proc/vmstat oom_kill` doesn't move on the runner, so the nested row reads killed, not BROKEN. Locally, under the lock, the counter moves and the case passes.

> **What this is.**
> 1. **Step 0:** reproduce the counter not moving, on a GitHub runner, through a `workflow_dispatch` probe on a branch, never main. Name why: a cgroup-v2 memory.events `oom_kill` in the container's own cgroup against the host's `/proc/vmstat`; a namespace; or a runner kernel difference. Predict first, then measure.
> 2. **The build:** the `oom` verdict reads the signal that is true on both runner and Furnace, most likely the container cgroup's own `memory.events` `oom_kill` or podman's `OOMKilled`. It never reads a host-wide counter that another tenant can move or that the runner hides.
>    - A real OOM must still read BROKEN, and a kill for another cause must still read killed.
>    - Plant both, on Furnace and in CI.
> 3. **Held:** a mutant that reads the old counter is killed by a case that fakes the runner's still counter.
>
> It is NOT: a skip, a retry, a widened cap, or any change to what `mutverdict` expects of the other rows.

## Acceptance

Run shard 10 green 5 times in a row on the branch, through the dispatch probe, with its wall time recorded. The plants and the mutant are killed, and the full CI is green. FEEDBACK names the cause with the evidence.

## Flag-and-stop

- The runner exposes no per-container OOM signal at all.
- The fix needs a change to the shared `capped-run` or to Furnace.
