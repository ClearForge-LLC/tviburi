#!/usr/bin/env python3
"""spike/1310/steps.py: the ~48 MiB step in the judged number (max(peak, VmHWM)), on every table in rows/ and steps/ (#109's CI
job and 1310's Furnace g1). Each boot gets a level, round((judged - base) / 48 MiB), where base is the lowest judged boot of
its runner model across all tables. Prints each table's levels in execution order, the rate by runner, by position, and how
the high boots cluster by run (TVI-WO-1310, the architect's 16:30Z questions)."""
import csv, glob, math, os, sys

here = os.path.dirname(os.path.abspath(__file__))
RUNNER = {"ci-146386088189": "EPYC 7763", "ci-146413204387": "6975P-C", "ci-146438315850": "6975P-C",
          "ci-156305325017": "EPYC 9V45", "ci-156315672828": "EPYC 9V45", "ci-156317119601": "EPYC 7763",
          "ci-156438676991": "EPYC 7763", "ci-156500907808": "EPYC 7763", "ci-156502119235": "EPYC 9V45",
          "ci-159299291520": "EPYC 9V45", "ci-159302816985": "6973P-C", "ci-159421010373": "EPYC 9V45",
          "ci-159436616124": "EPYC 9V45", "ci-159441480422": "EPYC 7763", "ci-159443420512": "6975P-C",
          "ci-159542779679": "EPYC 9V45"}
STEP = 48 * 1024
tables = {}
for f in sorted(glob.glob(f"{here}/rows/*.tsv")) + sorted(glob.glob(f"{here}/steps/*.tsv")):
    name = os.path.basename(f)[:-4]
    if "plant" in name:
        continue
    rows = list(csv.DictReader(open(f), delimiter="\t"))
    assert all(r["anon_huge_kib"] in ("0", "") for r in rows), name   # no THP anywhere
    tables[name] = (RUNNER.get(name, "Furnace 265K"),
                    [(r["side"][0] + r["run"], max(int(r["peak_kib"] or 0), int(r["vmhwm_kib"] or 0)),
                      int(r["rss_anon_kib"] or 0)) for r in rows])
base = {}
for runner, boots in tables.values():
    # the 6975P-C and 6973P-C share a level; the 7763 and the 9V45 do not
    base[runner] = min(base.get(runner, 1 << 40), min(j for _, j, _ in boots))
by_runner, by_pos, runs = {}, {}, {}
for name, (runner, boots) in tables.items():
    lv = [round((j - base[runner]) / STEP) for _, j, _ in boots]
    off = [(j - base[runner]) / 1024 - 48 * l for (_, j, _), l in zip(boots, lv)]
    hi = [l > min(lv) for l in lv]
    print(f"{name:22s} {runner:12s} base {base[runner] / 1024:5.0f} MiB  levels {''.join(map(str, lv))}  "
          f"off-step max {max(abs(o) for o in off):4.1f} MiB  " + " ".join(f"{b}" for (b, _, _), h in zip(boots, hi) if h))
    s = by_runner.setdefault(runner, [0, 0, 0, 0])
    s[0] += len(lv); s[1] += sum(l > 0 for l in lv); s[2] += 1; s[3] += any(l != lv[0] for l in lv)
    for i, h in enumerate(hi):
        p = by_pos.setdefault(i + 1, [0, 0]); p[0] += 1; p[1] += h
    runs.setdefault(runner, []).append(sum(hi))
print("\nby runner: boots, above its base level, tables, tables with two levels")
for r, s in sorted(by_runner.items()):
    print(f"  {r:12s} {s[0]:3d} boots, {s[1]:3d} above base ({100 * s[1] / s[0]:.0f}%), {s[3]} of {s[2]} tables mixed")
print("by position in the run (above the table's lowest level / boots):",
      " ".join(f"{p}:{v[1]}/{v[0]}" for p, v in sorted(by_pos.items())))
for r in ("EPYC 9V45", "Furnace 265K"):
    k = runs[r]; n = 10 * len(k); p = sum(k) / n
    clean = sum(x == 0 for x in k)
    # binomial: chance a run of 10 independent boots at rate p is clean, and of seeing >= this many clean runs
    p0 = (1 - p) ** 10
    tail = sum(math.comb(len(k), c) * p0 ** c * (1 - p0) ** (len(k) - c) for c in range(clean, len(k) + 1))
    print(f"  {r}: per-run high counts {k}; rate {p:.2f}; P(clean run) {p0:.2f}; clean {clean} of {len(k)}; "
          f"P(>= {clean} clean | independent) {tail:.3f}")
