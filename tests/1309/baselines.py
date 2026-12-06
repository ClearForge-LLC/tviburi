#!/usr/bin/env python3
# tests/1309/baselines.py SRC CONSOLE — TVI-WO-1309 S5 (ruled 2026-12-06T04:17Z): no baseline read with side effects, in a test
# that covers the list. CONSOLE is the `baselines` case's monitor output: for each guard, a `BASELINES <instance>` line, then its
# AcknowledgedBaselines (`<register>=<how>`, in offset order; `twin`, read; `0`, unread). Exit 0 only if
#   - each instance's list is exactly tests/1309/baselines.tsv's rows for it, in order;
#   - every `twin` row cites the stock read it takes (a `.cs L<n>` line, or the guard's own copy) and every `0` row says why;
#   - the guards outside the trigger (ADC, DMAMUX, flash, PWR) hold no stock-wrong or acknowledged row (Records.AckClass), so
#     none of them needs it.
import re
import sys

src, console = sys.argv[1], sys.argv[2]
fails = []

rows = [l.rstrip("\n").split("\t") for l in open(src + "/tests/1309/baselines.tsv") if l.strip() and not l.startswith("#")]
want = {}
for r in rows:
    if len(r) != 4 or r[2] not in ("twin", "0"):
        fails.append("baselines.tsv: not `instance register twin|0 why`: %r" % (r,))
        continue
    inst, reg, how, why = r
    want.setdefault(inst, []).append(reg + "=" + how)
    if how == "twin" and not re.search(r"\.cs L\d+|the guard's copy", why):
        fails.append("baselines.tsv: %s %s is read, and cites no stock read and no copy" % (inst, reg))
    if how == "0" and not why:
        fails.append("baselines.tsv: %s %s is taken as 0, and says not why" % (inst, reg))

lines = [l.strip().strip('"') for l in open(console)]
got = {}
for i, l in enumerate(lines):
    m = re.fullmatch(r"BASELINES (\w+)", l)
    if m and i + 1 < len(lines):
        got[m.group(1)] = lines[i + 1].split()
for inst in sorted(set(want) | set(got)):
    if got.get(inst) != want.get(inst):
        fails.append("%s: the guard reports %s, baselines.tsv holds %s" % (inst, got.get(inst), want.get(inst)))


def ack_class(cls):
    # Records.AckClass (model/Refusal.cs)
    if cls is None or cls.startswith("inherited"):
        return None
    return "stock-wrong" if cls.startswith("stock, wrong") else "acknowledged" if "acknowledged" in cls else None


def args(call):
    # the top-level arguments of one `R(...)` call's text
    out, depth, cur, quoted = [], 0, "", False
    for i, c in enumerate(call):
        if quoted:
            cur += c
            if c == '"' and call[i - 1] != "\\":
                quoted = False
        elif c == '"':
            quoted = True
            cur += c
        elif c in "({[":
            depth += 1
            cur += c
        elif c in ")}]":
            depth -= 1
            cur += c
        elif c == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += c
    out.append(cur.strip())
    return out


for name in ("GuardedSTM32H7_ADC", "GuardedSTM32H7_DMAMUX", "GuardedSTM32H7_Flash", "GuardedSTM32H7_PWR"):
    text = open(src + "/model/" + name + ".cs").read()
    consts = dict(re.findall(r'const string (\w+) = "((?:[^"\\]|\\.)*)";', text))
    calls = re.findall(r"\bR\((\"[A-Za-z0-9_]+\".*?)\),?\s*$", text, re.M)
    if not calls:
        fails.append("%s: no allow-list rows found" % name)
    for call in calls:
        a = args(call)
        cls = a[7] if len(a) > 7 else None
        cls = cls[1:-1] if cls and cls.startswith('"') else consts.get(cls, cls)
        if ack_class(cls) is not None:
            fails.append("%s: row %s.%s is %s: this guard has no acknowledged trigger" % (name, a[0], a[3], cls))

for f in fails:
    print("FAIL " + f)
sys.exit(1 if fails else 0)
