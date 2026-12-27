# TVI-WO-1320 FEEDBACK

**The cause, with evidence.** On a GitHub runner, under the oom row's 200M podman cap, Renode's .NET runtime usually runs out of its own heap before the kernel kills anything. It throws `System.OutOfMemoryException` (or prints the runtime's bare `Out of memory.`) and exits 1. No process is killed, so no counter moves. That includes the host's `/proc/vmstat oom_kill` and the container cgroup's own `memory.events` `oom_kill`. The verdict read only `/proc/vmstat`, so the nested `oom` row read `killed oom by: pwr-second`.

On Furnace the kernel killed first in every run measured, so the row passed there. Run 52009741178 (ubuntu-24.04, kernel 7.0.0-1018-aws, rootless podman, systemd cgroups, cgroup v2), 10 runs:

| runs | container's own `memory.events` | `/proc/vmstat` | Renode printed |
|---|---|---|---|
| 8 | `oom_kill 0` | still | `Out of memory.` and `OutOfMemoryException` |
| 2 | `oom_kill 1` | moved | `Killed` (dmesg: rustc in one, renode in the other, `CONSTRAINT_MEMCG`) |

So the counter was never hidden: no kill happened. Why the runner's runtime gives out before the cgroup does and Furnace's doesn't is open (F1).

## What was built

- **`tests/mutants.sh` `oomed ID`.** A run that ran out of memory is BROKEN, whichever ran out first (ruled 21:35Z Q1). Each reason is named, and it is the first sign `invalid()` reads.
  - **The kernel killed a process in one of the row's own containers.**
    - On a CI runner: a sign file `scripts/oom-sign` wrote from inside the container, from its cgroup's `memory.events` `oom_kill`.
    - On Furnace: a capped-run scope whose `Result` the user manager holds as `oom-kill`, among the loaded `run-p*.scope` units with a mount in this row's tree or the `spike.*` it left. A nested run's units are excepted.
  - **Renode's runtime ran out:** `System.OutOfMemoryException` or the bare `^Out of memory\.$`, in its `renode.out`.
  - `/proc/vmstat`, `oom_kills()` and the nested `oom-counted` arithmetic are gone.
- **`tests/ci/container.sh`** is the one CI `container()` (ruled 22:05Z (a), RUL-22). All 16 harnesses source it on their CI branch, and it runs each container through `scripts/oom-sign`, the container's entrypoint.
- **mutverdict.** The old `oom` row is now two rows, each expected by its exact reason. Both wrap the one CI definition (`eval "ci_$(declare -f container)"`) and never copy it.
  - `oom`: 200M with `DOTNET_GCHeapHardLimit` = 1 GiB, so the kernel kills. Its container is named, and `podman rm -f` removes it by that name after the nested run, since a kernel kill under capped-run can leave it running.
  - `oomrt`: the usual cap with the heap at 32 MiB, so Renode throws and nothing is killed.
  - A kill for another cause still reads killed (`arithonly`, `right`, `verdicts`, unchanged).
- **Mutants:**
  - `1316-10-oomSign`, rewritten onto the one decision line;
  - `1320-01-vmstat`, the Held mutant: the old `/proc/vmstat` verdict, literally;
  - `1320-02-rtSign`: the runtime sign, both texts broken.
- **Spike records under `spike/1320/`:**
  - `PREDICTIONS.md`, committed before any run;
  - `probe.sh`, step 0, which runs against the tree as it was at step 0 (its edits assert `pwr.sh`'s old CI line);
  - `plants.sh`: t_mutverdict's own two rows, N times, through `mutants.sh`;
  - `rt-tail.sh`: a row through `spike.sh`, every output kept.

## Step 0: predictions scored

- **P1 held:** in the failing runs no kill happens. The counter isn't hidden.
- **P2 held:** the runtime's own OOM, against the container's visible `memory.max`.
- **P3 was wrong:** Furnace's container reads `memory.max` = 209715200 too. I posted the miss before building on it.
- **P4 held in part:** the container's own `memory.events` is per-container on the runner. On Furnace the in-container reader dies, and podman's `OOMKilled` is false even for kernel kills.

## Measurements

**The per-container kernel signals:**

| host | in-container `memory.events` | holding unit's journal | user manager's `Result` | podman `OOMKilled`/events |
|---|---|---|---|---|
| runner | 12 of 12 kills; 0 of 18 non-kills (52009741178, 52012041456) | empty: no user journal | n/a | false / no oom event |
| Furnace | 1 of 9 (systemd's `OOMPolicy=stop` kills the reader) | 39 of 39 light runs, but lossy under load (below) | 20 of 20 and 20 of 20 (plants, final reader) | not measured |

**The plants on Furnace,** 10 each:
- set B (200M, heap above the cap): a kernel kill 10 of 10;
- set C (8G, heap 32 MiB): a managed OOM 10 of 10, nothing killed;
- set A (`DOTNET_PROCESSOR_COUNT=4`): still a kernel kill 10 of 10. It doesn't reproduce the runner.

**The plants on a runner,** run 52012041456: B 10 of 10, C 10 of 10.

**Final code.**
- Furnace: plants.sh 10 with oom 10 of 10 and oomrt 10 of 10; mutverdict ok; the three mutants killed. `1320-01-vmstat` is killed by the still counter: the nested run read `BROKEN oom (… /proc/vmstat oom_kill 236 to 237)` and `killed oomrt by: pwr-second`.
- CI: run 52025918872 (c6c8885 = a0eab17 plus the probe workflow), plants under `TVIBURI_CI=1` on an EPYC 7763: `oom` 10 of 10 (`(oom_kill 1)`), `oomrt` 10 of 10.

**Shard 10, five fresh runners, through the probe** (59 cases, 103 mutants each):

| run 52018473364 (a2032e2) | CPU | wall |
|---|---|---|
| 1 | EPYC 9V74 | 1810 s |
| 2 | EPYC 9V74 | 1936 s |
| 3 | EPYC 7763 | 2311 s |
| 4 | Xeon 6975P-C | 1564 s |
| 5 | EPYC 7763 | 2373 s |

Then again on the final code, run 52025918872 (a0eab17), every run green and mutverdict ok in each:

| run 52025918872 | CPU | wall |
|---|---|---|
| 1 | EPYC 9V74 | 1765 s |
| 2 | EPYC 7763 | 2271 s |
| 3 | EPYC 9V74 | 1802 s |
| 4 | EPYC 9V45 | 1341 s |
| 5 | Xeon Platinum 8573C | 2008 s |

`probe/tvi-1320` was deleted after this record (ruled 21:35Z Q3).

## Misses of mine, found by the plants

1. **The Furnace reader first took any scope with a mount under the shared `$work`.** 8 of 10 `oomrt` rows read the previous `oom` row's kill. It now takes the row's own tree and outputs.
2. **The user journal lost lines under the suite's load.** In mutverdict at 22:04Z, one `oom` row's scope journaled `Failed with result 'oom-kill'` but neither its `Started` line nor the "OOM killer killed" line, and it read killed. The journal took about 47,800 lines in 18 minutes, container output included. The reader moved to the user manager's `Result`, which keeps the full command line as the unit's description.
3. **`--failed` alone missed a scope still stopping.** In 3 of 10, systemd was still deactivating the scope when the row's run ended. `Result` is set as the stop begins, so the reader reads `Result` over every loaded scope.
4. **CI `oomrt` read killed 8 of 10 in run 52018473364.** That run's outputs were deleted, so the cause is **not proven**. The only route to a killed reading I have seen is the runtime's bare `Out of memory.` without the exception text:
   - 2 of 10 of oomrt's `pwr.sh` alone on a runner (52023594449);
   - 0 of 10 through `spike.sh` (52024004804);
   - 0 of 10 through `plants.sh` with outputs kept (52024488068);
   - 0 of 30 on Furnace.

   The runtime sign takes that line too (ruled the right fix, 23:55Z). It is in none of 3,633 earlier `renode.out` on Furnace's /scratch.

## Findings

- **F1. Open: why the runner's runtime OOMs first.**
  - Under the same 200M cap, the runner's Renode mostly throws before the cgroup's limit is reached (8 of 10). Furnace's is killed by the kernel (39 of 39).
  - Both containers see `memory.max` = 209715200.
  - `DOTNET_PROCESSOR_COUNT=4` on Furnace doesn't reproduce it (10 of 10 kernel kills).
  - Out of scope (ruled 21:35Z).
- **F2. The host-specific readers have no mutant of their own:**
  - the CI `*.oom` search and `scripts/oom-sign`'s write;
  - Furnace's `Result` check and its nested-run exception.

  A mutant of either is ALIVE on the other host by construction, and `tests/mutants.tsv` has no host-scoped row. Each is held only by the `oom` plant on its own host, measured there. Since the #141 review, the `unread` reason and its read are host-neutral: the `*.oom` signs are read on every host, `container.sh`'s write is held by `mutverdict-unread`, and both have mutants (1320-05, 1320-06). The `^oom_kill [1-9]` read is not: on Furnace no container writes one, so the `oom` row is read by its scope there. Proposal for the backlog: a host column, or a skip of a row on the other host that `SKIP`s and is counted (not built).
- **F3. The nested-run exceptions are proven by the gate, not by a mutant.** Furnace's `/mutants.` mount exception and `outs`' `--exclude-dir='mutants.*'` matter only when the outer run is itself a mutant of mutverdict. Every such mutant (MV01-MV09, 1316-10, 1320-01, 1320-02) reads killed and not BROKEN only if the exception holds, so a broken exception shows as BROKEN rows in the gate.
- **F4. The bench kit keeps its own CI `container()`s:** `bench/selftest.sh` (the enforcing job runs it) and `bench/build.sh`. No `spike.sh` case runs them, so no mutant run reaches them and nothing reads a sign there (ruled 23:55Z). When a bench case gains an OOM row, they move onto `tests/ci/container.sh`. Since #140 (merged in at the close), `tests/1314/sitting.sh` runs `bench/selftest.sh` with `BENCH_PINS_ONLY=1`. That path exits at its section (0), before its first container (`bench/selftest.sh:99`, then `:103`), so the ruling's basis still holds.
- **F5. Failed OOM scopes accumulate in forge's user manager.** There are about 250, from tvi1312, tvi1314 and 1320's plants, because a scope stopped for `oom-kill` stays loaded as failed until `reset-failed`. This predates 1320, and I reset no one's. Each oom row adds one; the reader's list grows with them.
- **F6. A kernel kill under capped-run can leave the container running** after its scope is stopped. One of mine ran for about 10 minutes after probe set A's run 1, outside any cap, until I removed it by its mounts. The `oom` row now names its container and removes it by that name after the nested run (ruled 21:35Z).
- **F7. Tokens.** The builders' push token can't dispatch (contents and workflows, no `actions:write`), so the probe was push-triggered on `probe/tvi-1320`. It used 8 `workflows=true` tokens, each revoked at once with HTTP 204: step 0, runner plants, five greens, three diagnostics, the final five, and the branch's deletion. Then one `workflows=false` token for #141's first push, and one for the review fix, each revoked at once.
- **F8. Ruled limit (#141 review, S3): a missing command inside a CI container no longer reads as podman's `Error:`.**
  - With `scripts/oom-sign` as the entrypoint, the shell runs CMD. A command that doesn't exist ends `/tviburi-oom-sign: 7: X: not found` with exit 127.
  - Before, podman printed `Error: …`, which `tests/mutants.sh:163` reads as BROKEN ("its container did not run").
  - No current row reaches it: `nocontainer` and `regenbox` use a missing image, which podman still refuses with `Error:`.
  - A future row that names a missing command would read as killed or WRONG by its check, not BROKEN.
- **F9. The `oom` plant demands the kernel's reason by measurement only (#141 review, N5).**
  - Heap 1 GiB under 200M was a kernel kill 10 of 10 on each host, and 10 of 10 again under CI on the final code.
  - Nothing forces the order of the two OOMs, and F1 (why the runner's runtime gives out first) is still open.
  - A runner where the runtime still throws first would read `oom` BROKEN with the runtime's reason, and mutverdict would fail on its exact grep. Read that as F1, not as a reader fault.
- **F10. `OutOfMemoryException` is not only a heap exhausted (#141 review, N6).** .NET also throws it for an array dimension past its limit. No model array is sized by input today, so in a Renode run the text means memory. A model that sizes an array by input would make that a false BROKEN, a no-verdict, never a false kill.
- **F11. Main's two `tr | grep -q` checks under `pipefail` race, and one went red in this WO's gate** (ruled 2026-12-27T09:15Z (a): FEEDBACK, not fixed here; the architect writes it as its own WO).
  - Sites: `tests/1301/ci-enforcing.sh:115` (the TVIBURI-GC line, from 7c3399cc on 12-07) and `tests/1301/ci-memory.sh:174` (`! tr … | grep -q`, the pinned-GC test).
  - `grep -q` exits on its match, `tr` takes SIGPIPE on its next write (exit 141), and `pipefail` makes the pipeline fail. Both sites can only go falsely red, never falsely green: at :115 a FAIL with the line present; at :174 a false "unpinned".
  - Seen on 2834c65's gate: `FAIL hsi: the budget's pin … does not reach Renode`. The line `TVIBURI-GC concurrent=True DOTNET_gcConcurrent=unset` was present, at byte 16737655 of the 16746469-byte console (enforcing.8Veqnv/hsi).
  - Measured on that file: 0 of 200 failed idle; 941 of 1000 failed pinned to one CPU (`taskset -c 3`), `PIPESTATUS` `141 0` each time. The captured-variable form passed. The box's load was about 37.
  - The fix: grep a captured variable (`c=$(tr -d '\r' <f); grep -a -qx … <<<"$c"`), or drop `-q`.

## Adversarial pass

A fresh subagent read the diff against the WO, looking for a false BROKEN and for a real OOM read as killed.

- **Nothing in the dangerous direction:** no kill for another cause reads BROKEN, and no OOM path reads killed on the final code.
- **One claim was wrong:** that the plants don't exercise a mutated `scripts/oom-sign`. mutverdict copies the mutated tree, oom-sign included.

The rest, with what was done:
- **The host-specific readers have no host-neutral mutant:** F2, proposed for the backlog.
- **The `-v SRC:` parse matches that spelling only.** `--volume=` and `--mount` aren't matched, and no harness uses either today. Left as is; a harness that changes its spelling would make Furnace's reader miss its scopes (a killed reading, never a false BROKEN).
- **On CI, PID 1 in each container is now `sh` (oom-sign).** It passes CMD's exit status through, and no harness signals its container's PID 1.
- **`$work/oom.*` directories accumulate, one per CI `container()` call.** Each is empty unless the kernel killed a process there. They sit in the harness's own `$work`, which the harnesses keep with their outputs; I first wrote that they remove it, and they don't. `mutants.sh` removes each row's tree and `spike.*` after the row, and a runner's disk goes with the job. Only `TVIBURI_CI=1` makes them, so never on Furnace.
- **A run aborted early leaves the oom row's named container.** The row's `podman rm -f` runs after the nested run; a test killed before that leaves it, as F6 records.

## The #141 review (2026-12-27T04:40Z), fixed before CI
- **B1 (blocking): the runtime sign's two texts were held only together.** `1320-02` broke both in one edit, so a mutant deleting one survived.
  - Now each text is planted alone in t_mutverdict, in the planted `pwr-quoted` case, which runs no container:
    - `oombare` (the bare line) and `oomexc` (the exception) read BROKEN by exact reason;
    - `oommid` (the bare text mid-line, and with more after it) reads killed.
  - The mutant is now three: `1320-02-rtExc`, `1320-03-rtBare` and `1320-04-rtAnchors`, each killed by its plant.
- **S2: `scripts/oom-sign` failed open.** With no readable `memory.events`, or a failed write, it wrote no sign, so a real kernel kill read as killed.
  - Now `oom-sign` writes the count whenever it reads one, 0 included.
  - `tests/ci/container.sh` writes `unread: podman exit N, …` when a container that ran left no sign. It writes nothing on podman's own failures, 125 to 127.
  - `oomed` reads `unread` as BROKEN: "its OOM counter could not be read".
  - The `*.oom` signs are now read on every host. Off CI, only a plant writes one, so the `unread` plant holds on Furnace and on CI.
  - The new case `mutverdict-unread` runs `container.sh` with podman stood in for: none, a sign, and podman's own failure, each exit passed through.
  - Mutants `1320-05-unreadWrite` (killed by `mutverdict:mutverdict-unread`) and `1320-06-unreadRead` (killed by the `unread` plant).
- **Nit, fixed:** Furnace's "its scopes could not be listed" used to read as "the kernel OOM-killed…". It now reads as "its OOM counter could not be read (its scopes could not be listed (systemctl --user))".
- **S3, N5 and N6 are FEEDBACK rows, as ruled:** F8, F9 and F10.
- **Clean in the review:** Q2 (16 harnesses, the others unreached), Q5 (no model, platform, firmware, guard or release change), the `^Out of memory\.$` anchor, and `oom-sign`'s exit passthrough.

**#141's first CI run, on 7435772 (before the review fix):** run 52053681815, every job green, ci-memory included. On a Xeon 6975P-C it gave MEDIANS main 664812 KiB, branch 670932 KiB, +6.0 MiB: PASS. That is the CI judgment ruled at 03:50Z on the local refusal.

**A miss of mine in the review fix, caught locally before any push.** On 95e380f, 6 of the 7 OOM mutants read BROKEN, "its OOM counter could not be read (unread: podman exit 0, …)".
- `mutverdict-unread` writes a real `unread` sign, and it wrote it into the run's own outputs, which an outer mutant run's `outs` reads.
- Fixed in 2834c65: the check's files go in a `.tree`, which `outs` excludes.
- The lesson: a check that plants a sign must keep it where no outer run's sign search can read it.

**On 2834c65, under the lock:** route rc 0; mutverdict and mutverdict-unread ok. MV01, 1316-10, 1320-01 and 1320-02 to 06 were all killed, each by its own plant, read from the nested verdicts:
- `rtExc` flips `oomexc` (and `oomrt`, whose renode.out on Furnace has the exception only);
- `rtBare` flips `oombare`;
- `rtAnchors` turns `oommid` BROKEN;
- `unreadRead` flips `unread`;
- `unreadWrite` is killed by `mutverdict-unread`.

Both images run as root, so every CI container can write its sign into the mode-0700 `oom.*`.

**The full gate on 2834c65**, on Furnace under one lock (2026-12-27 05:03:33Z to 08:56:04Z):

| step | result |
|---|---|
| `tests/ci/route.sh origin/main` | rc 0: 751 tracked files, 0 failures |
| `tests/ci/shard.sh 1 1` | rc 0 in 13253 s: 622 cases, 1085 mutants, 1707 of 1707 recorded |
| `tests/1201/test-budget.sh` | ALL PASS |
| `tests/1301/ci-memory.sh origin/main HEAD` | PASS: MEDIANS main 759188 KiB, branch 754212 KiB, -4.9 MiB (one branch boot outside its window, left out); release `sha256:a79e7146…`, unchanged |
| build-release, then `tests/1301/ci-enforcing.sh` | rc 1, one FAIL: `hsi: the budget's pin … does not reach Renode`, with the line present. That is main's pipefail race (F11), posted as a STOP |
| `tests/1301/ci-enforcing.sh` alone, re-run once as ruled 09:15Z (a) | ENFORCING PASS (09:15:32Z to 09:20:53Z, the same tarball and hash) |

## Gates

Run on Furnace under one lock, head a0eab17 (2026-12-26 23:38Z to 2026-12-27 03:10Z, Core Ultra 7 265K):

| step | result |
|---|---|
| `tests/ci/route.sh origin/main` | rc 0: 748 tracked files, 0 failures |
| `tests/ci/shard.sh 1 1` | rc 0 in 12290 s: 622 cases, 1073 mutants, 1695 of 1695 recorded |
| `tests/1201/test-budget.sh` | ALL PASS |
| `tests/1301/ci-memory.sh origin/main HEAD` | rc 1, `REFUSE budget`: +71.1 MiB (ruled 2026-12-27T03:50Z (i): not re-run locally; CI's ci-memory judges on the PR) |
| build-release, then `tests/1301/ci-enforcing.sh` | ENFORCING PASS |

**ci-memory's refusal is the 1310-F7 levels, not this change.**
- Both sides measured the same release, `sha256:a79e7146641f094af4401d5b14c2a46e9d5de5842148d032e5dc1f825537e74a` (main fcb6a42 and this branch), and the same ELF a799dfb6. This WO changes no model, platform or firmware.
- Every boot sat on one of two levels:
  - low, about 755 MiB peak, 13-14 GCs in load;
  - high, about 850 MiB, 7-8 GCs.
- Main had 3 low and 2 high boots; the branch had 1 low and 4 high. So the medians fell on different levels: main 708540 KiB, the branch 781348 KiB, a difference of 72808 KiB (+71.1 MiB, against a 32 MiB budget). The windowing left each side's minority out of its median (NOTE outside-window: main boots 2 and 3, branch boot 3).
- This refusal is cited to 1310-F7 (`docs/work-orders/TVI-WO-1310.FEEDBACK.md`), the open cause of those levels.

After the reduction pass's comment-only commit 00e94af: route rc 0, and mutverdict ok.

Then live main c9b79f7 (#139, #140) was merged in. The only conflict was `tests/mutants.tsv`'s append: both blocks kept, main's 1321-01 to 1321-08 first, and every main row present. On the merged head 9dd28bd, under the lock: route rc 0 (750 files, 0 failures); mutverdict and sitting-pinned ok; 1316-10, 1320-01, 1320-02 and 1321-01 to 1321-08 all killed (the 1321 rows by `sitting-pinned`); no leftover container.

## Reduction pass (diff)

Reduction pass (diff): −0 net (2 comment lines reworded) · 1 duplicate removed (`tests/ci/container.sh` restated the runner evidence that `oomed` in `tests/mutants.sh` gives; it now points there) · 0 dead paths removed · 0 protected kept · 4 findings below. Run by a fresh subagent, then checked against the files.

Kept, with reasons:
- **The user manager's preflight** (`mutants.sh`, exit 2 before any row) and **`oomed`'s per-row "its scopes could not be listed"** overlap. The first stops a long run early. The second keeps a failed listing from reading as "no OOM", the dangerous direction.
- **The `oom`/`oomrt` comment in `t_mutverdict`** restates some measurements from `oomed`. The case needs its own reason for each row.
- **`spike/1320/plants.sh` and `rt-tail.sh`** each extract t_mutverdict's rows (about 6 lines each), and rt-tail re-implements `outs` to print each sign. They are the measuring scripts FEEDBACK cites, so they stay as records.
- **`spike/1320/probe.sh`** still reads `/proc/vmstat`. It is the step-0 record (see What was built).

Also fixed: `plants.sh`'s comment named a `local ep=` line that doesn't exist.

## For the next release's notes

- A mutant run that ran out of memory reads BROKEN, with its own reason: the kernel killed a process in its container, or Renode's runtime ran out. It never reads the host's `/proc/vmstat`, which no runner's managed OOM moved and any other job's kill on a shared host did.
- Every harness's CI `container()` is `tests/ci/container.sh`, through `scripts/oom-sign`.
