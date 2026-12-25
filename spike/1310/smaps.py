#!/usr/bin/env python3
"""spike/1310/smaps.py WORK: the 48 MiB step by mapping (the architect's 18:10Z order: measurement only, no knob). WORK is a
ci-memory.sh work dir whose boots saved Renode's /proc/PID/smaps at the sampled peak (smaps.diff on replay-1301.sh). Each
boot gets a level, round((judged - lowest) / 48 MiB), and its Rss is split by kind of mapping:
  arena   glibc malloc's non-main arenas: an anonymous rw mapping at a 64 MiB-aligned start whose window, with the adjacent
          ---p reserve after it, is exactly 64 MiB (HEAP_MAX_SIZE)
  heap    [heap] (the main arena's brk)
  top     the largest other anonymous mapping (in every boot here about 140-210 MiB)
  anon    other anonymous mappings
  file    file-backed (code, the runtime, mapped assemblies)
  other   [stack], [vdso] and the rest
Prints a row per boot, then each kind's median by level, so the kind that steps is the one whose median moves by ~48 MiB."""
import csv, glob, os, re, statistics, sys

W = sys.argv[1]
KINDS = ["arena", "heap", "top", "anon", "file", "other"]
HEAD = re.compile(r"^([0-9a-f]+)-([0-9a-f]+) (\S+) \S+ \S+ \d+\s*(.*)$")


def split(path):
    v, cur = [], None   # [start, end, perms, name, rss_kib]
    for line in open(path, errors="replace"):
        m = HEAD.match(line)
        if m:
            cur = [int(m[1], 16), int(m[2], 16), m[3], m[4].strip(), 0]; v.append(cur)
        elif line.startswith("Rss:") and cur:
            cur[4] = int(line.split()[1])
    kind = []
    for i, (lo, hi, perm, name, _) in enumerate(v):
        nx = v[i + 1] if i + 1 < len(v) else None
        end = nx[1] if nx and nx[0] == hi and nx[2] == "---p" and not nx[3] else hi
        if name:
            kind.append("heap" if name == "[heap]" else ("file" if name.startswith("/") else "other"))
        elif perm.startswith("rw") and lo % (64 << 20) == 0 and end - lo == 64 << 20:
            kind.append("arena")
        else:
            kind.append("anon")
    anon = [i for i, k in enumerate(kind) if k == "anon"]
    if anon:
        kind[max(anon, key=lambda i: v[i][4])] = "top"
    kib = {k: 0 for k in KINDS}
    for x, k in zip(v, kind):
        kib[k] += x[4]
    return kib, sum(k == "arena" for k in kind)


rows = list(csv.DictReader(open(f"{W}/runs.tsv"), delimiter="\t"))
J = lambda r: max(int(r["peak_kib"] or 0), int(r["vmhwm_kib"] or 0))
lo = min(J(r) for r in rows)
by = {}
print("boot level judged_MiB | " + " ".join(f"{k:>6}" for k in KINDS) + " | arenas")
for r in rows:
    f = glob.glob(f"{W}/out-{r['side']}-{r['run']}/*.peak-smaps.txt")
    if not f:
        print(f"{r['side'][0]}{r['run']}: no smaps"); continue
    kib, na = split(f[0]); lv = round((J(r) - lo) / (48 << 10))
    by.setdefault(lv, []).append(kib)
    print(f"{r['side'][0]}{int(r['run']):>2}  {lv}  {J(r) / 1024:6.0f}    | " + " ".join(f"{kib[k] / 1024:6.1f}" for k in KINDS) + f" | {na}")
print("\nmedian by level (MiB): level n | " + " ".join(f"{k:>6}" for k in KINDS))
for lv in sorted(by):
    print(f"  {lv} {len(by[lv]):2d} | " + " ".join(f"{statistics.median(b[k] for b in by[lv]) / 1024:6.1f}" for k in KINDS))
