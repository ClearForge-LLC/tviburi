# spike/1312/convert-mutants.py OLD_SPIKE LABELS MUTANTS LOGDIR: TVI-WO-1312 F24's one-time conversion of tests/mutants.tsv
# to six columns. For each row, the check that killed it in main's green run (LOGDIR: its shard logs, `killed <id> by: <text>`)
# becomes its expect: the test whose ok lines in the same run hold that text, and, when that test makes several checks, the
# label spike.sh now gives the check (LABELS: line of OLD_SPIKE, label; `$f` means the word in the text's first parentheses).
# Prints the converted table on stdout and every row it could not resolve on stderr; exit 1 if any.
import re, sys, glob, collections
old_spike, labels_tsv, mutants, logdir = sys.argv[1:5]
old = open(old_spike).read().split("\n")
lab = []   # (literal text prefix, label or None for $f)
for row in open(labels_tsv):
    n, l = row.rstrip("\n").split("\t")
    s = old[int(n) - 1]; d = s[s.index('check "') + 7:]
    lit = re.split(r'[$"\\]', d)[0]
    lab.append((lit, None if l == "$f" else l))
oks, kills, checks = collections.defaultdict(list), {}, collections.Counter()
for p in glob.glob(logdir + "/*.log"):
    blk = []
    for line in open(p, errors="replace"):
        line = re.sub(r"^\S+Z ", "", line.rstrip("\n"))
        m = re.match(r"killed (\S+) by: (.*)$", line)
        if m: kills[m.group(1)] = m.group(2); continue
        if line.startswith("ok   "): blk.append(line[5:])
        elif line.startswith("RAN "):
            t = line[4:]; oks[t] += blk; checks[t] = len(blk); blk = []
def label(t, k):
    if k.split(": ", 1)[0] in ("bench-confirms", "bench-undeclared"): return k.split(": ", 1)[0]
    best = max(((lit, l) for lit, l in lab if lit and k.startswith(lit)), key=lambda x: len(x[0]), default=None)
    if best is None: return None
    if best[1] is not None: return best[1]
    m = re.search(r"\(([a-z0-9.-]+)\)", k); return m.group(1) if m else None
bad, out = [], []
for line in open(mutants, encoding="ascii"):
    f = line.rstrip("\n").split("\t")
    if len(f) != 5 or f[0].startswith("#"):
        out.append(line.rstrip("\n")); continue
    tests, k = f[4].split(), kills.get(f[0])
    if k is None: bad.append(f[0] + ": no kill in the logs"); continue
    if len(tests) == 1: t = tests[0]
    else:
        hit = [t for t in tests if k in oks[t]] or [t for t in tests if any(o[:40] == k[:40] for o in oks[t])]
        if len(hit) != 1: bad.append("%s: the kill %r is in %d of its tests' ok lines" % (f[0], k[:60], len(hit))); continue
        t = hit[0]
    e = t
    if checks[t] > 1 and not re.match(r"(rcc|gpio|timer|dma|flash|usart|i2c|adc|dmamux|pwr)-", t):
        l = label(t, k)
        if l is None: bad.append("%s: no label for %r in %s" % (f[0], k[:60], t)); continue
        e = t + ":" + l
    out.append("\t".join(f + [e]))
print("\n".join(out))
for b in bad: print(b, file=sys.stderr)
sys.exit(1 if bad else 0)
