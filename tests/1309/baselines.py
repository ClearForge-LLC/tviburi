#!/usr/bin/env python3
# tests/1309/baselines.py SRC CONSOLE — TVI-WO-1309 S5 (ruled 2026-12-06T04:17Z): no baseline read with side effects, in a test
# that covers the list. CONSOLE is the `baselines` case's monitor output: for each guard, a `BASELINES <instance>` line, then its
# AcknowledgedBaselines (`<register>=<how>`, in offset order; `twin`, read; `0`, unread). Exit 0 only if
#   - each instance's list is exactly tests/1309/baselines.tsv's rows for it, in order;
#   - every `twin` row cites the stock read it takes (a `.cs L<n>` line, or the guard's own copy) and every `0` row says why;
#   - the guards outside the trigger (ADC, DMAMUX, flash, PWR) hold no stock-wrong or acknowledged row (Records.AckClass), so
#     none of them needs it;
#   - (ruled 2026-12-06T09:52Z) tests/1309/reach.py's lines (`REACHPROBE`, read by reflection from the loaded stock registers)
#     cover every listed register as the guard reports it; no read register has a read effect of its own (READFX); the read
#     registers whose refreshed cache can move a later write (REACH) are exactly the four surveyed places, REACH_ALLOWED; and
#     I2C ISR, whose cache can too, is probed (so the probe is seen to find it) and stays off the list.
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

# The four places a twin read's refreshed cache can move a later write, each shown inert for this repository's runs
# (TVI-WO-1309 FEEDBACK S5): GPIO OSPEEDR (the guard refreshes before every such write anyway), SPI CR1.IOLOCK (provider and cache
# both at reset when read), TIM SR's W0C flags (the stock work is in write callbacks, run at every write), RCC CR.HSIDIVF (the
# guard reads CR before every CR write reaches the stock model; the `hsidivf` case).
REACH_ALLOWED = {("sysbus.gpioPortA", 0x8), ("sysbus.spi1", 0x0), ("sysbus.timer1", 0x10), ("sysbus.rcc", 0x0)}
probe = [l.split(" ", 5) for l in lines if l.startswith("REACHPROBE ")]
if "REACHPROBE-END" not in lines:
    fails.append("reach.py did not reach its end")
listed = {}
for r in probe:
    if len(r) != 6:
        fails.append("reach.py: malformed line %r" % (" ".join(r),))
        continue
    inst, off, how, kind, what = r[1], int(r[2], 16), r[3], r[4], r[5]
    if kind == "ERROR":
        fails.append("reach.py could not read %s 0x%X: %s" % (inst, off, what))
    if how == "NOTLISTED":
        continue
    listed.setdefault(inst, []).append("twin" if how == "TWIN" else "0")
    if how == "TWIN" and kind == "READFX":
        fails.append("%s 0x%X is read for its baseline and its stock read has an effect of its own: %s" % (inst, off, what))
reach = {(r[1], int(r[2], 16)) for r in probe if len(r) == 6 and r[3] == "TWIN" and r[4] == "REACH"}
if reach != REACH_ALLOWED:
    fails.append("the read registers whose refreshed stock cache can move a later write are %s, not the four surveyed %s"
                 % (sorted(reach), sorted(REACH_ALLOWED)))
for inst in sorted(set(listed) | {"sysbus." + i for i in want}):
    hows = [h.split("=")[1] for h in want.get(inst.replace("sysbus.", ""), [])]
    if listed.get(inst) != hows:
        fails.append("%s: reach.py probed %s, the guard reports %s" % (inst, listed.get(inst), hows))
isr = [r for r in probe if len(r) == 6 and (r[1], int(r[2], 16)) == ("sysbus.i2c1", 0x18)]
if [(r[3], r[4]) for r in isr] != [("NOTLISTED", "REACH")]:
    fails.append("I2C ISR: probed as %s, not once, off the list, with its reach found" % ([(r[3], r[4]) for r in isr],))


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
    print("  baselines: " + f)   # TVI-WO-1324: a diagnostic under rcc.sh's check, never a line that reads as one
sys.exit(1 if fails else 0)
