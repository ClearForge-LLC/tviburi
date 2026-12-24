"""TVI-WO-1311 stage (1): the probes' lines (spike/1311/probe/patch.py), summarised from a run's Renode logs.

Usage: python3 -I spike/1311/probes.py DIR   (DIR: a suite's or a boot harness's scratch directory)

Every file named renode-log.txt or *.log under DIR is read. A case is the log's directory, relative to DIR. Prints:
  * per case: each probe line, as `<peripheral> <probe> <key> | <pc and text>`;
  * per peripheral and kind (R, W same, W differs, W nohold, OSCCLEAR <where>): the number of cases.
"""
import collections, os, re, sys

root = sys.argv[1]
LINE = re.compile(r'\] (\S+): TVIBURI-PROBE (\S+) (.*?) \| (.*)$')
cases = collections.defaultdict(list)
for d, _, files in os.walk(root):
    for f in files:
        if f != 'renode-log.txt' and not f.endswith('.log'):
            continue
        case = os.path.relpath(d, root)
        for line in open(os.path.join(d, f), errors='replace'):
            m = LINE.search(line.rstrip('\n'))
            if m:
                cases[case].append(m.groups())

kinds = collections.defaultdict(set)
for case in sorted(cases):
    print(f'== {case}')
    for per, probe, key, rest in cases[case]:
        print(f'  {per} {probe} {key} | {rest}')
        if probe == 'CLOCKOFF':
            k = key.split()
            kind = 'R' if k[0] == 'R' else 'W ' + k[3]
        else:
            kind = 'OSCCLEAR ' + key
        kinds[(per, kind)].add(case)

print('\n== summary: peripheral, kind, cases')
for (per, kind), cs in sorted(kinds.items()):
    print(f'{per}\t{kind}\t{len(cs)}\t{" ".join(sorted(cs))[:300]}')
print(f'\ncases with any probe line: {len(cases)}')
