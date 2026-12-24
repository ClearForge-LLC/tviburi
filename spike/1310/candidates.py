#!/usr/bin/env python3
"""spike/1310/candidates.py RUNS.tsv…: TVI-WO-1310 (1)'s measurement. For each table it prints:
- the gap per boot (VmHWM − sampled peak);
- the verdict of the judge as it is on main (`now`, the sampled peak);
- the verdicts of the three candidates:
  (a) max(peak, vmhwm) per boot;
  (b) vmhwm alone;
  (c) the sampled peak, with `spread` refused only when VmHWM spreads too.
It is a model of tools/tviburi-budget's rules (failed-boot, too-few-boots, spread, ceiling, budget; the constants copied), and
the spike checks its `now` against main's Rust judge, and its (a) against this branch's, on the same tables (judge.sh)."""
import csv
import sys

BUDGET, CEILING, MIN_BOOTS = 32 * 1024, 1_572_864, 5


def num(v):
    return int(v) if v not in ("", None) else None


def verdict(boots, value, spread_also=None):
    """value(b) -> the number judged; spread_also(b) -> a second number whose spread must also exceed (candidate c)."""
    refusals, med = [], {}
    for side in ("main", "branch"):
        mine = [b for b in boots if b["side"] == side]
        ok = [b for b in mine if b["peak"] and b["end"] == 1 and b["own"] > 0 and b["other"] == 0
              and (side == "main" or b["would"] == 0)]
        if len(ok) != len(mine):
            refusals.append("failed-boot")
        if len(mine) < MIN_BOOTS:
            refusals.append("too-few-boots")
        v = sorted(value(b) for b in ok)
        if v and v[-1] - v[0] > BUDGET:
            w = sorted(spread_also(b) for b in ok) if spread_also else None
            if not w or w[-1] - w[0] > BUDGET:
                refusals.append(f"spread-{side}")
        n = len(v)
        med[side] = None if n == 0 else (v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) // 2)
        if side == "branch" and any(value(b) > CEILING for b in mine if b["peak"]):
            refusals.append("ceiling")
    if med["main"] is not None and med["branch"] is not None and med["branch"] - med["main"] > BUDGET:
        refusals.append("budget")
    return refusals, med


def main():
    print("table\tboots\tprocesses\tpeak<hwm\tmax_gap_kib\tpeak_spread_m/b\thwm_spread_m/b\tnow\t(a)\t(b)\t(c)\tmedians_now\tmedians_a")
    for path in sys.argv[1:]:
        boots = []
        for r in csv.DictReader(open(path), delimiter="\t"):
            boots.append({"side": r["side"], "peak": num(r["peak_kib"]), "hwm": num(r["vmhwm_kib"]), "end": int(r["boot_end"]),
                          "own": int(r["witnesses_own"]), "other": int(r["witnesses_other"]), "would": int(r["would_refuse"]),
                          "k": r.get("processes", "")})
        gaps = [b["hwm"] - b["peak"] for b in boots if b["hwm"] is not None and b["peak"] is not None]
        sp = lambda side, key: (lambda v: max(v) - min(v) if v else 0)([b[key] for b in boots if b["side"] == side and b[key]])
        now = verdict(boots, lambda b: b["peak"])
        a = verdict(boots, lambda b: max(b["peak"], b["hwm"] or 0))
        bb = verdict(boots, lambda b: b["hwm"] or 0)
        c = verdict(boots, lambda b: b["peak"], lambda b: b["hwm"] or 0)
        show = lambda v: ",".join(v[0]) or "PASS"
        print("\t".join(map(str, [path.split("/")[-1].removesuffix(".tsv"), len(boots), "/".join(sorted({b["k"] for b in boots})),
                                  sum(g > 0 for g in gaps), max(gaps), f"{sp('main', 'peak')}/{sp('branch', 'peak')}",
                                  f"{sp('main', 'hwm')}/{sp('branch', 'hwm')}", show(now), show(a), show(bb), show(c),
                                  f"{now[1]['main']}/{now[1]['branch']}", f"{a[1]['main']}/{a[1]['branch']}"])))
        if min(gaps) < 0:
            print(f"  NOTE {path}: a peak over its VmHWM: {sorted(g for g in gaps if g < 0)}")


main()
