#!/usr/bin/env bash
# bench/pincheck.sh TREE: the results pin (TVI-WO-1314 item 5), on the host, for the tree at TREE. Every file under bench/results
# is pinned by its sha256 (bench/selftest.sh's "# results pinned: <sha256> <path>" lines) and matches its pin, every pin's file
# is there, and every run row of model/bench-checks.tsv (not unrun) is a line of a pinned file: board, date, firmware sha256 and
# verdict as written ("refuted, ruled" for the file's "refutes"), the read-back the line's, or the line's then "; " and the
# ledger's note (a probe point). Prints what fails and exits 1; prints nothing and exits 0. bench/selftest.sh and
# tests/1314/sitting.sh's pinned case run it.
set -euo pipefail
python3 -I - "$1" <<'PY'
import hashlib, os, sys
t = sys.argv[1]
pins = dict(reversed(l[18:].split()) for l in open(os.path.join(t, 'bench/selftest.sh')) if l.startswith('# results pinned: '))
d = os.path.join(t, 'bench/results')
bad = ['bench/results/' + f + ': not pinned' for f in sorted(os.listdir(d)) if 'bench/results/' + f not in pins] if os.path.isdir(d) else []
lines = set()
for f, sha in sorted(pins.items()):
    p = os.path.join(t, f)
    got = hashlib.sha256(open(p, 'rb').read()).hexdigest() if os.path.isfile(p) else 'missing'
    if got != sha:
        bad.append(f + ': sha256 ' + got + ', pinned ' + sha)
        continue
    lines |= {tuple(x.split('\t')) for x in open(p).read().splitlines() if x and not x.startswith('#')}
for f in (l.split('\t') for l in open(os.path.join(t, 'model/bench-checks.tsv')).read().splitlines() if not l.startswith('#')):
    if len(f) != 13 or f[12] == 'unrun':
        continue
    v = 'refutes' if f[12] == 'refuted, ruled' else f[12]
    if not any(len(x) == 6 and x[0] == f[1] and list(x[1:4]) == f[8:11] and x[5] == v and (f[11] == x[4] or f[11].startswith(x[4] + '; ')) for x in lines):
        bad.append(f[1] + ': its result is no line of a pinned results file')
print('; '.join(bad))
sys.exit(1 if bad else 0)
PY
