#!/usr/bin/env python3
"""spike/1310/rules.py: candidate judge rules for the ~48 MiB step (the architect's 16:30Z question 3), scored offline on the
judged number (max(peak, VmHWM)) of every table in rows/ and steps/. Not the judge: a model of the decision only (every boot
in these tables counts; failed-boot, too-few-boots and the ceiling are unchanged by any candidate).
  now     spread (max - min) per side <= 32 MiB; branch median - main median <= 32 MiB
  inner   as now, but the spread taken over each side's inner boots (the lowest and highest dropped)
  min     branch minimum - main minimum <= 32 MiB; no spread rule
  floor   each side's boots within 32 MiB of its minimum (its floor band) must be a majority, else `spread`; the budget
          compares the floor bands' medians
  window  each side's 32 MiB window holding the most boots (ties to the lower) must be a strict majority, else `spread`;
          the budget compares the windows' medians, and is claimed only when no side refuses `spread` (19:19Z)
Scored on: every null table passes; the plant refuses; each null table with +31 MiB added to the branch passes and with
+33 MiB refuses; and the median error when the step splits the sides."""
import csv, glob, os

B = 32 * 1024
here = os.path.dirname(os.path.abspath(__file__))


def med(v):
    v = sorted(v); n = len(v)
    return v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) // 2


def now(m, b):
    r = [f"spread-{s}" for s, v in (("main", m), ("branch", b)) if max(v) - min(v) > B]
    return r + (["budget"] if med(b) - med(m) > B else [])


def inner(m, b):
    r = [f"spread-{s}" for s, v in (("main", m), ("branch", b)) if (lambda w: w[-2] - w[1])(sorted(v)) > B]
    return r + (["budget"] if med(b) - med(m) > B else [])


def minimum(m, b):
    return ["budget"] if min(b) - min(m) > B else []


def floor(m, b):
    fm, fb = ([x for x in v if x - min(v) <= B] for v in (m, b))
    r = [f"spread-{s}" for s, v, f in (("main", m, fm), ("branch", b, fb)) if 2 * len(f) <= len(v)]
    return r + (["budget"] if med(fb) - med(fm) > B else [])


def win(v):
    v = sorted(v)
    best = max(range(len(v)), key=lambda i: (sum(v[i] <= x <= v[i] + B for x in v), -i))
    return [x for x in v if v[best] <= x <= v[best] + B]


def window(m, b):
    wm, wb = win(m), win(b)
    r = [f"spread-{s}" for s, v, w in (("main", m, wm), ("branch", b, wb)) if 2 * len(w) <= len(v)]
    return r or (["budget"] if med(wb) - med(wm) > B else [])


RULES = {"now": now, "inner": inner, "min": minimum, "floor": floor, "window": window}
tables = {}
for f in sorted(glob.glob(f"{here}/rows/*.tsv")) + sorted(glob.glob(f"{here}/steps/*.tsv")):
    rows = list(csv.DictReader(open(f), delimiter="\t"))
    J = lambda r: max(int(r["peak_kib"] or 0), int(r["vmhwm_kib"] or 0))
    tables[os.path.basename(f)[:-4]] = ([J(r) for r in rows if r["side"] == "main"], [J(r) for r in rows if r["side"] == "branch"])
show = lambda r: ",".join(r) or "PASS"
print("table\t" + "\t".join(RULES))
for t, (m, b) in tables.items():
    print(t + "\t" + "\t".join(show(f(m, b)) for f in RULES.values()))
print("\nscore (null tables: %d; plants: %s)" % (sum("plant" not in t for t in tables), " ".join(t for t in tables if "plant" in t)))
for name, f in RULES.items():
    nulls = [(m, b) for t, (m, b) in tables.items() if "plant" not in t]
    p = sum(not f(m, b) for m, b in nulls)
    plant = " ".join(show(f(m, b)) for t, (m, b) in tables.items() if "plant" in t)
    p31 = sum(not f(m, [x + 31 * 1024 for x in b]) for m, b in nulls)
    r33 = sum("budget" in f(m, [x + 33 * 1024 for x in b]) for m, b in nulls)
    rb = sum("budget" in f(m, b) for m, b in nulls)
    print(f"  {name:6s} null pass {p:2d}/{len(nulls)} (by budget {rb})  plants {plant:30s} +31 pass {p31:2d}/{len(nulls)}  "
          f"+33 refused as budget {r33:2d}/{len(nulls)}")
# the step splitting the sides, on a clean 9V45 floor of 718 MB (L) and the step H = L + 48 MiB; a true +d MiB change on the branch
L, H = 701 * 1024, 749 * 1024
print("\nsplit cases (main | branch, true change d): verdicts now / inner / min / floor / window")
for label, m, b, d in [("1 high each (#109)", [L] * 4 + [H], [L] * 4 + [H], 0), ("3/2 vs 2/3 (F3)", [L] * 3 + [H] * 2, [L] * 2 + [H] * 3, 0),
                       ("main 0, branch 3 high", [L] * 5, [L] * 2 + [H] * 3, 0), ("main all high, branch +33", [H] * 5, [L] * 5, 33),
                       ("3 low 2 high each", [L] * 3 + [H] * 2, [L] * 3 + [H] * 2, 0), ("3/3 each (even tie)", [L] * 3 + [H] * 3, [L] * 3 + [H] * 3, 0),
                       ("branch crosses the step in every boot", [L] * 5, [H] * 5, 48), ("+33, 1 high each", [L] * 4 + [H], [L] * 4 + [H], 33)]:
    bb = [x + (d * 1024 if d != 48 else 0) for x in b]
    print(f"  {label:38s} true +{d:2d} MiB: " + " / ".join(show(f(m, bb)) for f in RULES.values()))
print("\nthe plants' medians under floor and window (budget-tests wants the difference over 131072 KiB)")
for t, (m, b) in tables.items():
    if "plant" in t:
        fl = lambda v: [x for x in v if x - min(v) <= B]
        print(f"  {t:24s} floor {med(fl(b)) - med(fl(m)):7d} KiB  window {med(win(b)) - med(win(m)):7d} KiB "
              f"(main {med(win(m))}, branch {med(win(b))})")
