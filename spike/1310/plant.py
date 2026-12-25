#!/usr/bin/env python3
"""spike/1310/plant.py WORK: is budget-tests' 256 MiB plant all resident at the sampled peak? (architect 20:07Z, point 3.)
WORK is a ci-memory.sh work dir (main against main with tests/1201/fixtures/PlantedUnmanaged256MiB.cs in model/) whose
boots saved Renode's /proc/PID/smaps at the sampled peak (smaps.diff). In each boot the plant is the one anonymous rw
mapping of 256 MiB plus at most 64 KiB (Marshal.AllocHGlobal -> glibc malloc -> its own mmap, a header page on top). Prints
each boot's judged number, the plant's Size and Rss, and the rest of its Rss by kind (smaps.py's kinds, the plant left
out), then each side's medians: where the branch's judged difference falls short of the plant, the rest moved down."""
import csv, glob, re, statistics, sys

W = sys.argv[1]
HEAD = re.compile(r"^([0-9a-f]+)-([0-9a-f]+) (\S+) \S+ \S+ \d+\s*(.*)$")
P = 256 << 20


def read(path):
    v, cur = [], None
    for line in open(path, errors="replace"):
        m = HEAD.match(line)
        if m:
            cur = [int(m[1], 16), int(m[2], 16), m[3], m[4].strip(), 0]; v.append(cur)
        elif line.startswith("Rss:") and cur:
            cur[4] = int(line.split()[1])
    plant = [x for x in v if not x[3] and x[2].startswith("rw") and P <= x[1] - x[0] <= P + (64 << 10)]
    k = {"arena": 0, "anon": 0, "file": 0, "other": 0}
    for i, (lo, hi, perm, name, rss) in enumerate(v):
        if plant and v[i] is plant[0]:
            continue
        nx = v[i + 1] if i + 1 < len(v) else None
        end = nx[1] if nx and nx[0] == hi and nx[2] == "---p" and not nx[3] else hi
        if name:
            k["file" if name.startswith("/") else "other"] += rss
        elif perm.startswith("rw") and lo % (64 << 20) == 0 and end - lo == 64 << 20:
            k["arena"] += rss
        else:
            k["anon"] += rss
    return plant, k


rows = list(csv.DictReader(open(f"{W}/runs.tsv"), delimiter="\t"))
J = lambda r: max(int(r["peak_kib"] or 0), int(r["vmhwm_kib"] or 0))
med = {}
print("boot judged_KiB | plant_size_KiB plant_rss_KiB | rest (MiB): arena anon file other")
for r in rows:
    f = glob.glob(f"{W}/out-{r['side']}-{r['run']}/*.peak-smaps.txt")
    if not f:
        print(f"{r['side'][0]}{r['run']}: no smaps"); continue
    plant, k = read(f[0])
    ps = " ".join(f"{(x[1] - x[0]) >> 10} {x[4]}" for x in plant) or "none -"
    print(f"{r['side'][0]}{int(r['run']):>2} {J(r):8d} | {ps} | " + " ".join(f"{k[c] / 1024:6.1f}" for c in k))
    d = med.setdefault(r["side"], {"judged": [], "plant": [], **{c: [] for c in k}})
    d["judged"].append(J(r)); d["plant"].append(sum(x[4] for x in plant))
    for c in k:
        d[c].append(k[c])
print("\nmedians (KiB): side judged plant_rss arena anon file other")
for s, d in med.items():
    print(f"  {s:6s} " + " ".join(f"{statistics.median(d[c]):.0f}" for c in d))
if len(med) == 2:
    m, b = med["main"], med["branch"]
    print("branch - main (KiB): " + " ".join(f"{c} {statistics.median(b[c]) - statistics.median(m[c]):+.0f}" for c in m))
