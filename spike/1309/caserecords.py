"""TVI-WO-1309 S2: each case's records (refusals and would-refuses), one line each, for a PR's before-and-after table.

Usage: python3 -I spike/1309/caserecords.py DIR   (a tests/spike.sh outputs directory)

For each <harness>.<tmp>/<case>/renode-log.txt under DIR: the case, then per record its type, rule, kind, peripheral,
register, bit and the access's offset and value."""
import json, os, re, sys

rec = re.compile(r'(\{"tviburi":"(?:refusal|would-refuse)".*\})\s*$')
for d, _, files in sorted(os.walk(sys.argv[1]), key=lambda x: x[0].split('/')[-1]):
    if 'renode-log.txt' not in files:
        continue
    case = os.path.basename(d)
    harness = os.path.basename(os.path.dirname(d)).split('.')[0]
    rows = []
    for line in open(os.path.join(d, 'renode-log.txt'), errors='replace'):
        m = rec.search(line)
        if not m:
            continue
        r = json.loads(m.group(1))
        a = r.get('access') or {}
        rows.append(f"{r['tviburi']} {r['rule']} {r.get('kind')} {r.get('peripheral')} {r.get('register')} [{r.get('bit')}] at {a.get('offset')}={a.get('value')}")
    print(f'{harness}-{case}: {len(rows)} record(s)')
    for x in rows:
        print('   ', x)
