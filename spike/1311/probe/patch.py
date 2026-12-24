"""TVI-WO-1311 stage (1): the clock-off and oscillator-clear probes, patched into a scratch copy of the tree (never model/).

Usage: python3 -I spike/1311/probe/patch.py SRC   (SRC: a `git archive` export; edited in place)

Each probe logs one line, `TVIBURI-PROBE <probe> <key> | <text>`, at Warning under the guard's own name, once per (instance,
probe, key). It is not a record (tools/tviburi-check reads only `{"tviburi":...}` lines), and the access goes on exactly as on
main, so no verdict may move (the control: the whole suite under the probes).

  CLOCKOFF  an access to a guarded peripheral whose bus clock is off. Key: R|W, the offset, the width, and for a write the value
            and whether it equals the held content ("same", "differs", or "nohold" where a stock read has a side effect).
            Text: the PC of the access, or "monitor" when no CPU is running it.
            * Alias-registered guards (GPIO, TIM1/8, DMA1/2, the USARTs, I2C1-3, the ADCs): on main the stock RCC locks them on the
              bus, so the access never reaches the guard and only `sysbus` logs a Warning. Here the RCC guard's sync records which
              are locked and unlocks them; each guard's Read/Write funnel then logs and drops the access itself: a read returns 0
              and a write is not passed, as the lock does (SystemBusGenerated.cs: "Tried to read/write a locked peripheral").
            * DMAMUX1: its guard's own `Clocked()` (DMA1EN | DMA2EN); its own drop follows.
            * SPI1: its guard's TVI-SPI-ENABLE condition; its own refusal follows.
  OSCCLEAR  an RCC_CR write that clears HSION, CSION or HSEON. Key: the oscillator, and where it is in the clock tree: "sys"
            (SWS selects it), "pll1sys" (PLL1ON, PLLSRC selects it, SWS = PLL1), "pll1" (PLL1ON, PLLSRC selects it, sys_ck is
            not PLL1), or "free". Text: CR before and after, as the stock RCC reads it back.
"""
import pathlib, sys

src = pathlib.Path(sys.argv[1])
model = src / 'model'
out = []


def edit(name, old, new, count=1):
    p = model / name
    t = p.read_text()
    n = t.count(old)
    assert n == count, f'{name}: {n} matches, expected {count}: {old[:60]!r}'
    p.write_text(t.replace(old, new))
    out.append(f'{name}: {n} edit(s)')


PROBE = r'''
    // TVI-WO-1311 stage (1) probes (spike/1311/probe/patch.py): never in the repository's model/.
    public static class Probe1311
    {
        private static readonly HashSet<string> seen = new HashSet<string>();
        private static readonly HashSet<IPeripheral> off = new HashSet<IPeripheral>();

        public static void Hit(IPeripheral p, IMachine m, string probe, string key, string text)
        {
            lock(seen)
            {
                if(!seen.Add(System.Runtime.CompilerServices.RuntimeHelpers.GetHashCode(p) + "|" + probe + "|" + key))
                {
                    return;
                }
            }
            var pc = "monitor";
            if(m != null && m.SystemBus.TryGetCurrentCPU(out var cpu))
            {
                pc = "pc=0x" + ((ulong)cpu.PC).ToString("X8");
            }
            p.Log(LogLevel.Warning, "TVIBURI-PROBE " + probe + " " + key + " | " + pc + (text == "" ? "" : " " + text));
        }

        // The RCC guard's sync (UnlockGuarded's first line): every Tviburi guard the stock RCC has locked is noted as off and
        // unlocked, so its own funnel sees the access; every other is noted as on. The RCC guard itself is never locked.
        public static void Sync(IMachine m)
        {
            foreach(var p in m.GetPeripheralsOfType<IBusPeripheral>().ToArray())
            {
                if(p.GetType().Namespace != "Antmicro.Renode.Peripherals.Tviburi" || p is GuardedSTM32H7_RCC)
                {
                    continue;
                }
                var en = m.SystemBus.IsPeripheralEnabled(p);
                lock(off)
                {
                    if(en)
                    {
                        off.Remove(p);
                    }
                    else
                    {
                        off.Add(p);
                    }
                }
                if(!en && !(p is GuardedSTM32H7_SPI))
                {
                    m.SystemBus.SetPeripheralEnabled(p, true);
                }
            }
        }

        // Before an *ENR write reaches the stock RCC: every guard this probe unlocked is locked again, so the stock write callbacks
        // re-derive only their own register's peripherals and Sync reads every other one's state as it was.
        public static void Relock(IMachine m)
        {
            lock(off)
            {
                foreach(var p in off)
                {
                    if(!(p is GuardedSTM32H7_SPI))
                    {
                        m.SystemBus.SetPeripheralEnabled(p, false);
                    }
                }
            }
        }

        public static bool IsOff(IPeripheral p)
        {
            lock(off)
            {
                return off.Contains(p);
            }
        }

        // True if the access is to a peripheral whose clock is off (logged); the caller then drops it as the bus lock did.
        public static bool Access(IPeripheral p, IMachine m, bool isOff, long offset, int width, bool write, uint value, Func<uint> held)
        {
            if(!isOff)
            {
                return false;
            }
            var key = (write ? "W" : "R") + " 0x" + offset.ToString("X3") + " w" + width;
            if(write)
            {
                string same;
                if(held == null)
                {
                    same = "nohold";
                }
                else
                {
                    var lane = (int)(offset & 3) * 8;
                    var mask = width == 32 ? 0xFFFFFFFFu : ((1u << width) - 1) << lane;
                    var h = held();
                    same = ((h ^ (value << lane)) & mask) == 0 ? "same" : "differs";
                }
                key += " " + same + " v=0x" + value.ToString("X");
            }
            Hit(p, m, "CLOCKOFF", key, "");
            return true;
        }
    }
'''

ref = model / 'Refusal.cs'
t = ref.read_text()
i = t.rindex('}')   # the namespace's closing brace
ref.write_text(t[:i] + PROBE + t[i:])
out.append('Refusal.cs: Probe1311 added')

# The RCC guard: the sync, at the top of UnlockGuarded (after SyncEnables' *ENR writes and after each *ENR write the guard passes).
edit('GuardedSTM32H7_RCC.cs', '        private void UnlockGuarded()\n        {\n',
     '        private void UnlockGuarded()\n        {\n            Probe1311.Sync(host);\n')

# The RCC guard: the oscillator clears, around the one inner CR write of the guard's write path.
edit('GuardedSTM32H7_RCC.cs', '            inner.WriteDoubleWord(b, value);\n            if(pll != 0)\n',
     '''            var oscBefore__ = b == CrOffset ? inner.ReadDoubleWord(CrOffset) : 0u;
            if(EnableOffsets.Contains(b))
            {
                Probe1311.Relock(host);
            }
            inner.WriteDoubleWord(b, value);
            if(b == CrOffset)
            {
                var sws__ = (inner.ReadDoubleWord(CfgrOffset) >> 3) & 7;
                var src__ = inner.ReadDoubleWord(PllckselrOffset) & 3;
                var pll1__ = (oscBefore__ & (1u << 24)) != 0;
                foreach(var o__ in new[] { new { Bit = 0, Name = "HSION", Sw = 0u, Src = 0u }, new { Bit = 7, Name = "CSION", Sw = 1u, Src = 1u }, new { Bit = 16, Name = "HSEON", Sw = 2u, Src = 2u } })
                {
                    if((oscBefore__ & (1u << o__.Bit)) == 0 || (value & (1u << o__.Bit)) != 0)
                    {
                        continue;
                    }
                    var where__ = sws__ == o__.Sw ? "sys" : pll1__ && src__ == o__.Src ? (sws__ == 3 ? "pll1sys" : "pll1") : "free";
                    Probe1311.Hit(this, host, "OSCCLEAR", o__.Name + " " + where__,
                        "CR 0x" + oscBefore__.ToString("X8") + " -> 0x" + inner.ReadDoubleWord(CrOffset).ToString("X8") + " written 0x" + value.ToString("X8"));
                }
            }
            if(pll != 0)
''')

# The alias-registered guards: their Read/Write funnels. `held` is the stock register the access reaches; none where a stock read
# pops or clears (USART RDR, I2C RXDR, the ADCs' DR).
GUARDS = {
    'GuardedSTM32_GPIOPort.cs': ('machine', 'base', None),
    'GuardedSTM32_Timer.cs': ('machine', 'base', None),
    'GuardedSTM32DMA.cs': ('machine', 'inner', None),
    'GuardedSTM32F7_USART.cs': ('host', 'inner', '0x24'),
    'GuardedSTM32F7_I2C.cs': ('host', 'inner', '0x24'),
    'GuardedSTM32H7_ADC.cs': ('host', 'base', '0x40'),
}
for f, (m, stock, pop) in GUARDS.items():
    held = f'() => {stock}.ReadDoubleWord(offset & ~3L)'
    if pop:
        held = f'((offset & 0xFF) == {pop} ? (Func<uint>)null : {held})'
    edit(f, '        private uint Read(long offset, int width)\n        {\n',
         f'        private uint Read(long offset, int width)\n        {{\n'
         f'            if(Probe1311.Access(this, {m}, Probe1311.IsOff(this), offset, width, false, 0, null))\n            {{\n                return 0;\n            }}\n')
    edit(f, '        private void Write(long offset, uint value, int width)\n        {\n',
         f'        private void Write(long offset, uint value, int width)\n        {{\n'
         f'            if(Probe1311.Access(this, {m}, Probe1311.IsOff(this), offset, width, true, value, {held}))\n            {{\n                return;\n            }}\n')

# DMAMUX1: logged at its own clock check; its own drop follows. The RCC guard lends its machine for the PC.
edit('GuardedSTM32H7_RCC.cs', '        private void UnlockGuarded()\n', '        public IMachine Machine__ => host;\n\n        private void UnlockGuarded()\n')
edit('GuardedSTM32H7_DMAMUX.cs', '                if(Unloaded(offset, 0, width) || !Clocked())\n',
     '                Probe1311.Access(this, Rcc().Machine__, !Clocked(), offset, width, false, 0, null);\n'
     '                if(Unloaded(offset, 0, width) || !Clocked())\n')
edit('GuardedSTM32H7_DMAMUX.cs', '                if(Unloaded(offset, value, width) || !Clocked())\n',
     '                Probe1311.Access(this, Rcc().Machine__, !Clocked(), offset, width, true, value, () => base.ReadDoubleWord(offset & ~3L));\n'
     '                if(Unloaded(offset, value, width) || !Clocked())\n')

# SPI1: logged where TVI-SPI-ENABLE is judged; its own refusal follows.
edit('GuardedSTM32H7_SPI.cs', '                kind = PredictedFault;\n                bit = enableName + " = 0";\n',
     '                Probe1311.Access(this, host, true, offset, width, access == "write", (uint)value, offset == RxdrOffset ? (Func<uint>)null : () => base.ReadDoubleWord(offset & ~3L));\n'
     '                kind = PredictedFault;\n                bit = enableName + " = 0";\n')

print('\n'.join(out))
