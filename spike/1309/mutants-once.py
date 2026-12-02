"""TVI-WO-1309: every tests/mutants.tsv row's old text occurs exactly once in its file, unescaped as tests/mutants.sh does.

Usage: python3 -I spike/1309/mutants-once.py [ROOT]   (default: the current directory)"""
import os, sys

root = sys.argv[1] if len(sys.argv) > 1 else '.'
unescape = lambda t: "" if t == "(empty)" else t.encode().decode("unicode_escape")
bad = 0
for i, l in enumerate(open(os.path.join(root, 'tests/mutants.tsv'))):
    if l.startswith('#') or not l.strip():
        continue
    f = l.rstrip('\n').split('\t')
    n = open(os.path.join(root, f[1])).read().count(unescape(f[2]))
    if n != 1:
        print(f'{f[0]}: {f[1]}: {n} times')
        bad += 1
print('rows not exactly once:', bad)
sys.exit(1 if bad else 0)
