import re, sys, glob, collections
rows = {}
for l in open(sys.argv[1], encoding="ascii"):
    f = l.rstrip("\n").split("\t")
    if len(f) == 5 and not f[0].startswith("#"): rows[f[0]] = f[4].split()
kills = {}
for p in glob.glob(sys.argv[2] + "/*.log"):
    for l in open(p, errors="replace"):
        l = re.sub(r"^\S+Z ", "", l.rstrip("\n"))
        m = re.match(r"killed (\S+) by: (.*)$", l)
        if m: kills[m.group(1)] = m.group(2)
cat = collections.Counter(); other = []
pref = ("rcc-","gpio-","timer-","dma-","flash-","usart-","i2c-","adc-","dmamux-","pwr-")
for k, why in kills.items():
    tests = rows[k]
    if re.search(r"exited \d+ with no verdict", why): cat["noverdict"] += 1; other.append(("NOVERDICT", k, tests, why)); continue
    head = why.split(":")[0].strip()
    names = set()
    for t in tests:
        names.add(t)
        for p in pref:
            if t.startswith(p): names.add(t[len(p):])
    if head in names or any(why.startswith(n + " ") or why.startswith(n + ":") for n in names): cat["named"] += 1
    else: cat["other"] += 1; other.append(("OTHER", k, tests, why[:150]))
print(len(kills), dict(cat))
for o in other: print(*o[:2], " ".join(o[2]), "|", o[3], sep="\t")
