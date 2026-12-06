# TVI-WO-1309 S5 (ruled 2026-12-06T09:52Z, item 1): the clock state the stock RCC's PropagateClock sets (STM32H7_RCC.cs L1386-1475:
# each registered peripheral's Frequency, and the SysTick's), read by reflection, so the readout itself reads no RCC register.
# Run by the Renode monitor (`include @clocks.py`). Lines: `CLOCK <alias> <frequency or ->`, by alias, then `CLOCK systick <f>`.
import clr
import System
from System.Reflection import BindingFlags
F = BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public
m = monitor.Machine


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


inner = member(m["sysbus.rcc"], "inner")
out = []
for kv in member(inner, "RegisteredPeripherals"):
    p = kv.Value.GetType().GetProperty("Frequency")
    out.append("CLOCK %s %s" % (kv.Key, p.GetValue(kv.Value, None) if p is not None else "-"))
for l in sorted(out):
    print(l)
st = member(inner, "systick")
print("CLOCK systick %s" % (st.Frequency if st is not None else "-"))
