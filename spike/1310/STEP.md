# The 48 MiB step under VmHWM (#109's CI refusal; the architect's 16:30Z questions)

Run 51616705816, job 159542779679, on `9376de55`: EPYC 9V45, 4 cores. The table is rebuilt by `rows.py` in `steps/`, beside
1310's own Furnace g1 (`runs.tsv`, 15:19Z).

## 1. Where the step occurs (`steps.py` → `steps.txt`)

- **The judged number sits on levels 48 MiB apart.** A boot's level is round((judged − its runner's lowest) / 48 MiB). Off
  the levels the scatter is ≤ 9 MiB on the EPYCs, ≤ 17.7 MiB on Furnace, and ≤ 20.3 MiB on the 6975P-C.
- **By runner,** boots above the runner's base level:
  - EPYC 9V45: 7 of 70, in 2 of 7 runs (job 159299291520, 1310-F3; and #109's);
  - EPYC 7763: 0 of 50;
  - Xeon 6975P-C and 6973P-C: 0 of 40;
  - Furnace (265K): 49 of 70, on three levels (0, 1, 2), with every one of 7 runs mixed.
- **Not the last boot.** Above-the-table's-floor boots by position 1..10: 4 3 2 3 3 4 4 3 5 2 (of 23 each). #109's two are
  positions 9 and 10 by chance.
- **Clustered by run, weakly.** On the 9V45 at 10 % a boot, independent boots would leave a run clean 35 % of the time; 5 of 7
  runs are clean, P = 0.055. On Furnace the runs differ in their mix (f22-g1 mostly level 0, f22-g2 mostly 2).
- **It is RssAnon, not THP, threads or time.** AnonHugePages is 0 on every row; the high band's RssAnon is +47 MiB, its
  RssFile the same, its thread count the same, its wall time no longer.
- **It is not background GC.** Every boot reported `concurrent=False` (ci-memory.sh refuses one that does not); the 12-07
  pin removed the background-GC band, and this step persists under it.

## 2. The cause (`probe.txt`, `probe.diff`)

- **What it is not.** 20 boots of one tree on Furnace sat on all three levels (1, 9 and 10 boots). Every one ended with the same
  GC state: gen2 7, gen0 285–287, and the last GC's committed bytes 230–240 MiB. So the step is not the GC's sequence, nor the
  managed heap left at the end.
- **What it may be.** It is native memory, or a managed commit returned before the end. The next probe, if ordered, reads
  smaps per mapping at the peak.
- **Caveat.** Furnace has capped-run's GC hard limit and CI runs bare, so this is evidence of mechanism, not proof for CI.

## 2b. By mapping (`smaps.py` → `smaps.txt`, `smaps.diff`; ordered 18:10Z as measurement only)

20 boots of main `f21ee53` on Furnace, with Renode's smaps saved at each new sampled peak:
- **The common step (level 2 to 3, 18 of 20 boots) is glibc's malloc arenas.**
  - A non-main arena is a 64 MiB-aligned anonymous mapping: a rw head plus a `---p` reserve, 64 MiB in all (HEAP_MAX_SIZE).
  - Level-3 boots hold one arena whose head has grown to 42 MiB, all of it resident. At level 2 that window holds 3-4 MiB.
  - By median, level 2 to 3: arenas +36.2 MiB, other anonymous +5.4, files +4.6, the largest anonymous mapping +2.1 (48.3 in all).
  - So about three quarters of the step is memory that one thread's arena kept.
- **The two outliers are not arenas.**
  - The one level-0 boot has the largest anonymous mapping (about 204 MiB elsewhere) at 139 MiB, and other anonymous memory 45 MiB lower.
  - The one level-4 boot moved about 93 MiB out of arenas and 96 MiB into other anonymous mappings.
- **What this suggests, not tested here:** a glibc knob (`MALLOC_ARENA_MAX`, or a fixed `MALLOC_MMAP_THRESHOLD_` that stops the dynamic threshold) would act on the common step. The outliers say it may not remove every level.
- **Caveats:**
  - This is Furnace (capped-run's GC hard limit), not CI.
  - The 9V45's 47 MiB step is the same size, but not shown to be the same mapping.
  - smaps is read at the sampled peak, not at VmHWM.

## 3. Candidate rules (`rules.py` → `rules.txt`), on the judged number

| rule | null tables pass (23) | plant | +31 MiB passes | +33 MiB refused | F3's 3/2 vs 2/3 |
|---|---|---|---|---|---|
| now: spread ≤ 32 per side, medians | 14 | refused | 12 | 19 | refused (`budget`, false) |
| inner: spread over the inner 3 | 17 | refused | 15 | 19 | refused (`budget`, false) |
| min: minimum against minimum | 23 | refused | 19 | 19 | pass |
| floor: a majority in the floor band, its medians | 18 | refused | 16 | 20 | refused (`spread`, honest) |

- **No rule from 5 boots can tell a real +33 MiB change from a side that drew only high boots.** The step (48 MiB) is larger
  than the budget (32 MiB). Main all-high against a branch at +33 MiB passes under every rule, the current one included.
- **The +31 failures under min** are the floor's own noise (a side's lowest boot), up to about 9 MiB on these tables.
