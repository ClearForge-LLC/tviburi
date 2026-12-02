"""TVI-WO-1309 stage (1), F5-F7: which ledger rows narrow to the values TVI-WO-1206 read.

Usage: python3 -I spike/1309/rows.py LEDGER.jsonl   (a release's ledger, as tools/tviburi-release writes it from the guards' tables)

For each field row whose state is stock-wrong, acknowledged or inherited-unaudited, it compares the values the row allows (`allowed`:
"any" or a list) with the values its text says 1206 read ("read for 0x0,0x1"; "read for every value"). A row moves when it allows a
value outside its read set. A one-bit row read for 0x0,0x1 allows nothing more, so it doesn't move. Prints the counts per state and
guard, then each moving row."""
import collections, json, re, sys

rows = [json.loads(l) for l in open(sys.argv[1])][1:]
field = [r for r in rows if r['row'] == 'field' and r['state'] in ('stock-wrong', 'acknowledged', 'inherited-unaudited')]


def width(bits):
    if ':' in bits:
        hi, lo = bits.split(':')
        return int(hi) - int(lo) + 1
    return 1


def allowed(r):
    a = r['allowed']
    if a == 'any':
        return None
    return {int(v, 0) for v in re.findall(r'0x[0-9A-Fa-f]+|\b[01]+b\b|\d+', a)} if isinstance(a, str) else set(a)


def read_for(r):
    text = r.get('behaves_as', '') + ' ' + r.get('detail', '')
    m = re.search(r'read for (every value[^;:)]*|(?:0x[0-9A-Fa-f]+,?)+)', text)
    if not m:
        return 'none'
    if m.group(1).startswith('every value'):
        return 'every'
    return {int(v, 16) for v in m.group(1).split(',') if v}


cat = collections.Counter()
by = collections.defaultdict(collections.Counter)
moving = []
for r in field:
    w = width(r['bits'])
    full = (1 << w) if w < 20 else None   # the field's value count, when small enough to enumerate
    a, rf = allowed(r), read_for(r)
    if rf == 'none':
        k = 'no read-for evidence'
    elif rf == 'every':
        k = 'read for every value (needs a ruling)'
    else:
        span = a if a is not None else (set(range(full)) if full else None)
        wider = span is None or not span <= rf
        k = ('allows more than it read: moves' if wider else 'allows only what it read')
        if wider:
            moving.append((r['peripheral'].split('.')[-1], r['register'], r['field'], r['bits'], r['allowed'] if a is None else sorted(a), sorted(rf), r['state']))
    cat[(r['state'], k)] += 1
    by[r['peripheral'].split('.')[-1]][k] += 1

print('rows considered:', len(field), collections.Counter(r['state'] for r in field))
for (s, k), n in sorted(cat.items()):
    print(f'  {s:20} {k:42} {n}')
print('per guard:')
for g, c in sorted(by.items()):
    print(f'  {g:24}', dict(c))
print('moving rows:', len(moving), '(allowing any:', sum(1 for m in moving if m[4] == 'any'), '; a finite set wider than read:', sum(1 for m in moving if m[4] != 'any'), ')')
sw = [r for r in field if r['state'] == 'stock-wrong']
un = [r for r in sw if 'unaffected' in (r.get('detail', '') + r.get('behaves_as', ''))]
print('stock-wrong rows:', len(sw), '; with an "unaffected" precondition in their text:', len(un), '; allowing any:', sum(1 for r in sw if r['allowed'] == 'any'))
for r in field:
    if read_for(r) == 'every':
        print('  EVERY', r['peripheral'].split('.')[-1], r['register'], r['field'], r['state'])
for m in moving:
    print('  MOVE', *m)
