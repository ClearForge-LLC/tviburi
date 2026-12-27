# TVI-WO-1320 step 0: predictions (written before any measurement)

The row: mutverdict's planted `oom` mutant caps `tests/1308/pwr.sh`'s container at 200M and expects `BROKEN oom (the kernel …)`. `tests/mutants.sh` reads that BROKEN only from `/proc/vmstat oom_kill` moving during the run. On CI it sometimes reads `killed oom by: pwr-second` (main's run 51924356315; #136's run 52000281827). On Furnace, under the lock, it passes (tvi1311, 20:36-20:40Z: oom_kill 180 to 181, and 181 to 182).

**P1. On the runner, the failing runs see no kernel OOM kill at all; the counter isn't hidden.** In a failing run, the container cgroup's `memory.events` `oom_kill` is 0 and podman's `OOMKilled` is false, as well as `/proc/vmstat` not moving. In a passing run, all three move together. `/proc/vmstat` counts memcg OOM kills too (`count_vm_event(OOM_KILL)` in `__oom_kill_process`), so a kill the kernel makes would move it. Confidence about 70%.

**P2. What fails instead, on the runner: the .NET runtime, which sees the container's limit.**
- With `podman run --memory 200m`, the container's own cgroup holds `memory.max` = 209715200. .NET reads it and sets its GC heap hard limit to about 75% of it.
- So Renode, or `build-release`'s compile, if it runs on .NET, fails with a managed `OutOfMemoryException`, or the runtime aborts. The container exits non-zero with no kernel kill.
- Whether the managed limit or the cgroup's is hit first varies with timing, which is why it is intermittent.
- Confidence about 55%. The alternative is some other non-kill failure under the cap, for example a cargo or rustc error in a sub-process.

**P3. On Furnace, `capped-run` (a systemd scope, `--cgroups=disabled`) gives the container no limit .NET can read, so the kernel kills, the counter moves, and the row passes.** Inside the container, `/sys/fs/cgroup/memory.max` reads `max` or cannot be read. Confidence about 60%.

**P4. The signal that is true on both:**
- On the runner, the container cgroup's own `memory.events` `oom_kill`, which podman reports as `OOMKilled`.
- On Furnace, the scope's `memory.events`.
- Neither moves for another tenant's OOM. Whether a harness can read the scope's events without changing `capped-run` is open. If it can't, that is the work order's flag-and-stop.

**What these mean for the fix:** if P1 and P2 hold, a managed out-of-memory error under the cap is also "it ran out of memory". The verdict should read BROKEN for it as well (a kernel kill or the runtime's own OOM, in the run's container), never a kill.

## Order
1. The probe (`spike/1320/probe.sh`), on Furnace under the lock: `pwr.sh second` under the 200M cap, N times. For each run it records the container's exit code, `OOMKilled` (CI branch only), the container cgroup's `memory.events` and `memory.max` as seen inside it, `/proc/vmstat oom_kill` before and after, and the first OOM-like line of each output (`OutOfMemory`, `Killed`, `memory allocation`).
2. The same on a GitHub runner (ubuntu-24.04), 10 runs, through a probe branch, never main.
3. Score P1-P4, then name the cause on the bus before building.
