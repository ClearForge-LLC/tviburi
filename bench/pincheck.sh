#!/usr/bin/env bash
# bench/pincheck.sh TREE: the results pin (TVI-WO-1314 item 5), on the host, for the tree at TREE. Every file under bench/results
# is pinned by its sha256 (bench/selftest.sh's "# results pinned: <sha256> <path>" lines) and matches its pin, every pin's file
# is there, and every run row of model/bench-checks.tsv (not unrun) is a line of a pinned file: board, date, firmware sha256 and
# verdict as written ("refuted, ruled" for the file's "refutes"), the read-back the line's, or the line's then "; " and the
# ledger's note (a probe point). TVI-WO-1321: a pin names a regular file directly under bench/results/ (no link on
# its path, bench/ and bench/results/ included; no directory; no other path); an id is on one counted line of a results file, one row of model/bench-checks.tsv and one of
# model/bench-rulings.tsv; and a ruling's exclusion ("# results excluded: <path> <id> <firmware sha256> <ruling>", in
# bench/selftest.sh) takes the lines of a pinned file with that id and firmware out of the count: it must match one, and a run
# row whose only matching lines are excluded fails. Prints what fails and exits 1; prints nothing and exits 0.
# bench/selftest.sh and tests/1314/sitting.sh's pinned case run it.
set -euo pipefail
python3 -I - "$1" <<'PY'
import collections, hashlib, os, sys
t = sys.argv[1]
st = open(os.path.join(t, 'bench/selftest.sh')).read().splitlines()
pins = dict(reversed(l[18:].split()) for l in st if l.startswith('# results pinned: '))
d = os.path.join(t, 'bench/results')
bad = ['bench/results/' + f + ': not pinned' for f in sorted(os.listdir(d)) if 'bench/results/' + f not in pins] if os.path.isdir(d) else []
ex = [l[20:].split(None, 3) for l in st if l.startswith('# results excluded: ')]   # a line short of four fields matches none
lines, used = [], set()
for f, sha in sorted(pins.items()):
    p = os.path.join(t, f)
    n = f[len('bench/results/'):] if f.startswith('bench/results/') else ''
    # n is one name (a subdirectory's file is never listed, so never needs a pin); resolved, the pin is bench/results/<n> itself:
    # no link on its way, no .. and no absolute path (neither resolves to its unnormalized join); and a regular file
    if '/' in n or os.path.realpath(p) != os.path.join(os.path.realpath(t), 'bench/results', n) or (os.path.exists(p) and not os.path.isfile(p)):
        bad.append(f + ': a pin names a regular file directly under bench/results/, and this is not one')
        continue
    got = hashlib.sha256(open(p, 'rb').read()).hexdigest() if os.path.isfile(p) else 'missing'
    if got != sha:
        bad.append(f + ': sha256 ' + got + ', pinned ' + sha)
        continue
    mine = []
    for x in (tuple(x.split('\t')) for x in open(p).read().splitlines() if x and not x.startswith('#')):
        out = [e for e in ex if len(e) == 4 and len(x) == 6 and e[:3] == [f, x[0], x[3]]]
        used |= {tuple(e) for e in out}
        lines.append((x, out[0][3] if out else None))
        mine += [] if out else [x[0]]
    bad += [f + ': id ' + i + ' is on ' + str(c) + ' counted lines' for i, c in sorted(collections.Counter(mine).items()) if c > 1]
bad += [' '.join(e[:3]) + ': an exclusion that matches no line of a pinned results file' for e in ex if tuple(e) not in used]
for name, col in (('model/bench-checks.tsv', 1), ('model/bench-rulings.tsv', 0)):
    ids = [l.split('\t')[col] for l in open(os.path.join(t, name)).read().splitlines() if l and not l.startswith('#')]
    bad += [name + ': id ' + i + ' is on ' + str(c) + ' rows' for i, c in sorted(collections.Counter(ids).items()) if c > 1]
for f in (l.split('\t') for l in open(os.path.join(t, 'model/bench-checks.tsv')).read().splitlines() if not l.startswith('#')):
    if len(f) != 13 or f[12] == 'unrun':
        continue
    v = 'refutes' if f[12] == 'refuted, ruled' else f[12]
    m = [r for x, r in lines if len(x) == 6 and x[0] == f[1] and list(x[1:4]) == f[8:11] and x[5] == v and (f[11] == x[4] or f[11].startswith(x[4] + '; '))]
    if not m:
        bad.append(f[1] + ': its result is no line of a pinned results file')
    elif all(m):
        bad.append(f[1] + ': its only matching results lines are excluded (' + m[0] + ')')
print('; '.join(bad))
sys.exit(1 if bad else 0)
PY
