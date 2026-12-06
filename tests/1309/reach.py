# TVI-WO-1309 S5 (ruled 2026-12-06T09:52Z, item 3): what a baseline read of a stock register can do besides return a value, read
# by reflection from the loaded stock registers. Run by the Renode monitor (`include @reach.py`) after LoadPlatformDescription;
# tests/1309/baselines.py judges its lines.
#
# A stock read (Renode's PeripheralRegister.ReadInner) sets the register's cache from each field's value provider, calls the
# before-read and read callbacks, and clears or sets ReadToClear and ReadToSet fields. A write (WriteInner) decides "changed" by
# comparing with that cache. So a twin baseline read does exactly one of these, per register:
#   READFX: a read with an effect of its own (a read callback, a before-read callback, a ReadToClear or ReadToSet field);
#   REACH:  a refreshed cache that can move what a later write does: a writable field with a value provider and either a change
#           callback (its own or its register's) or a write mode other than plain Write, which compares with the cache;
#   nothing else: the refresh converges the cache on the model's own value and no write's outcome depends on it.
# A value provider's own body (GPIO LCKR's moves the lock key sequence) is not visible here: tests/1309/baselines.tsv says why
# such a register is unread.
#
# Lines: `REACHPROBE <instance> <offset> <TWIN|UNREAD> <REACH|READFX|-> <fields>`, one per acknowledged register, for every
# instance in INSTANCES; then `REACHPROBE-END`.
import clr
import System
from System.Reflection import BindingFlags
F = BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public
m = monitor.Machine

INSTANCES = ["sysbus.spi1", "sysbus.rcc", "sysbus.usart1", "sysbus.i2c1", "sysbus.dma1", "sysbus.gpioPortA", "sysbus.timer1"]


def member(obj, nm):
    t = obj.GetType()
    while t is not None:
        f = t.GetField(nm, F)
        if f is not None:
            return f.GetValue(obj)
        pr = t.GetProperty(nm, F)
        if pr is not None and pr.GetIndexParameters().Length == 0:
            return pr.GetValue(obj, None)
        t = t.BaseType
    return None


def args(*xs):
    return System.Array[System.Object](list(xs))


def items(coll):
    # a .NET collection whose element type is private to Renode, read by reflection (IronPython cannot bind its members)
    t = coll.GetType()
    n = t.GetProperty("Count").GetValue(coll, None)
    get = t.GetProperty("Item")
    return [get.GetValue(coll, args(i)) for i in range(n)]


def keys(d):
    # a Dictionary<long, X>'s keys, copied out by reflection
    ks = d.GetType().GetProperty("Keys").GetValue(d, None)
    arr = System.Array.CreateInstance(System.Int64, d.GetType().GetProperty("Count").GetValue(d, None))
    ks.GetType().GetMethod("CopyTo").Invoke(ks, args(arr, 0))
    return list(arr)


def at(d, k):
    t = d.GetType()
    if not t.GetMethod("ContainsKey").Invoke(d, args(k)):
        return None
    return t.GetProperty("Item").GetValue(d, args(k))


def fields_of(obj):
    t = obj.GetType()
    while t is not None:
        for f in t.GetFields(F | BindingFlags.DeclaredOnly):
            if f.FieldType.IsValueType or f.FieldType.IsArray:
                continue   # no register collection is either (and a private enum's value cannot be unboxed here)
            yield f.GetValue(obj)
        t = t.BaseType


def collections(obj, depth=0):
    # the stock register collections an instance holds: its own (a guard derived from the stock class), or its wrapped stock
    # peripheral's (`inner`, one level down)
    out = []
    for v in fields_of(obj):
        if v is None:
            continue
        n = v.GetType().Name
        if "RegisterCollection" in n:
            out.append(v)
        elif depth == 0 and v.GetType().Namespace is not None and v.GetType().Namespace.startswith("Antmicro.Renode.Peripherals") \
                and v.GetType().GetInterface("IPeripheral") is not None:
            out.extend(collections(v, 1))
    return out


def registers_at(coll, offset):
    regs = member(coll, "registers")
    sel = at(regs, offset) if regs is not None else None
    if sel is None:
        return []
    return [member(c, "Register") for c in items(member(sel, "conditionalRegisters"))]


def modes(fm):
    return set(s.strip() for s in str(fm).split(","))


def judge(reg):
    reach, readfx = [], []
    for nm in ("beforeReadCallbacks", "readCallbacks"):
        cbs = member(reg, nm)
        if cbs is not None and len(items(cbs)) > 0:
            readfx.append("register " + nm)
    regchange = member(reg, "changeCallbacks")
    regchange = regchange is not None and len(items(regchange)) > 0
    for f in items(member(reg, "registerFields")):
        ms = modes(member(f, "FieldMode"))
        name = member(f, "Name") or ("bits %d+%d" % (member(f, "Position"), member(f, "Width")))
        if "ReadToClear" in ms or "ReadToSet" in ms or member(f, "ReadCallback") is not None:
            readfx.append(name)
        writes = ms - set(["Read", "ReadToClear", "ReadToSet"])
        if member(f, "ValueProviderCallback") is not None and writes:
            if member(f, "ChangeCallback") is not None:
                reach.append(name + " (change)")
            elif regchange:
                reach.append(name + " (register change)")
            elif writes != set(["Write"]):
                reach.append(name + " (" + "|".join(sorted(writes)) + ")")
    return reach, readfx


for inst in INSTANCES:
    g = m[inst]
    records = member(g, "records")
    acks = member(records, "ackRegisters")
    colls = collections(g)
    for offset in sorted(keys(acks)):
        a = at(acks, offset)
        how = "UNREAD" if member(a, "Twin") is None else "TWIN"
        regs = []
        try:
            for c in colls:
                regs = registers_at(c, offset)
                if regs:
                    break
            if not regs:
                print("REACHPROBE %s 0x%X %s NOREG -" % (inst, offset, how))
                continue
            reach, readfx = [], []
            for r in regs:
                a1, b1 = judge(r)
                reach += a1
                readfx += b1
        except Exception as e:
            # the test fails on an ERROR line: a register the probe cannot read is not judged
            print("REACHPROBE %s 0x%X %s ERROR %s" % (inst, offset, how, str(e).replace("\n", " ")))
            continue
        kind = "READFX" if readfx else "REACH" if reach else "-"
        print("REACHPROBE %s 0x%X %s %s %s" % (inst, offset, how, kind, "; ".join(readfx + reach) or "-"))

# I2C ISR (0x18) holds no acknowledged row, so no baseline reads it; probed here so the test sees the probe find its reach (TXE,
# TXIS: writable, provided, under the register's change callback) and that it stays off the list.
for inst, offset in [("sysbus.i2c1", 0x18)]:
    regs = []
    for c in collections(m[inst]):
        regs = registers_at(c, offset)
        if regs:
            break
    reach, readfx = judge(regs[0]) if regs else ([], [])
    print("REACHPROBE %s 0x%X NOTLISTED %s %s" % (inst, offset, "READFX" if readfx else "REACH" if reach else "-", "; ".join(readfx + reach) or "-"))
print("REACHPROBE-END")
