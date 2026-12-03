"""TVI-WO-1309 stage (1): summarise the probe lines (spike/1309/probe/patch.py) of every Renode log under a directory.

Usage: python3 -I spike/1309/probes.py DIR [--per-log]

Each `renode-log.txt` under DIR is one boot. For each probe it prints how many boots hit it and the distinct keys. With
--per-log it prints, per boot, the count of each probe (for the ArduPilot boots: the record kind's count per boot)."""
import collections, os, re, sys

root = sys.argv[1]
per_log = '--per-log' in sys.argv
line = re.compile(r'\[WARNING\] (\S+): TVIBURI-PROBE (\S+) (\S+)(?: \| (.*))?$')
boots = collections.defaultdict(set)      # probe -> logs that hit it
keys = collections.defaultdict(collections.Counter)   # probe -> (instance key) -> logs
detail = {}
counts = {}
for d, _, files in sorted(os.walk(root)):
    if 'renode-log.txt' not in files:
        continue
    p = os.path.join(d, 'renode-log.txt')
    rel = os.path.relpath(d, root)
    c = collections.Counter()
    seen = set()
    for l in open(p, errors='replace'):
        m = line.search(l.rstrip('\n'))
        if not m:
            continue
        inst, probe, key, text = m.groups()
        k = (probe, inst + ' ' + key)
        if k in seen:
            continue
        seen.add(k)
        c[probe] += 1
        boots[probe].add(rel)
        keys[probe][inst + ' ' + key] += 1
        detail.setdefault((probe, inst + ' ' + key), text or '')
    counts[rel] = c

print('logs read:', len(counts))
for probe in sorted(boots):
    print(f'{probe:12} logs {len(boots[probe]):4}  distinct keys {len(keys[probe]):5}')
for probe in ('PINS', 'PINSOK', 'PINS-NOPORT', 'PLLON', 'PLLRUN', 'NARROW', 'EVERY'):
    if probe in keys:
        print(f'--- {probe}: each key, in how many logs')
        for k, n in keys[probe].most_common():
            print(f'  {n:4}  {k}  | {detail[(probe, k)][:160]}')
        if probe in ('PINS', 'PLLON', 'PLLRUN'):
            print(f'--- {probe}: the logs')
            for b in sorted(boots[probe]):
                print('   ', b)
if per_log:
    print('--- per log')
    for rel, c in sorted(counts.items()):
        print(' ', rel, dict(sorted(c.items())))
