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

## 2. The cause

Not yet measured. A probe (20 boots, both sides this tree, one more console line after each boot with GC counts per
generation, committed and heap bytes, fragmentation, total pause and the process's peak working set) is queued on the
suite lock. It separates the managed heap (the step in committed bytes or a different GC count) from native memory (equal
GC state, the step outside it). Furnace runs under capped-run, which sets a GC hard limit; CI runs bare. So it is evidence
of mechanism, not proof for CI.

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
