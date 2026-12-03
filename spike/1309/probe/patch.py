"""TVI-WO-1309 stage (1): the measurement probes, patched into a scratch copy of the tree (never the repository's model/).

Usage: python3 -I spike/1309/probe/patch.py SRC   (SRC: a `git archive` export; edited in place)

Each probe logs one line, `TVIBURI-PROBE <probe> <key> | <text>`, once per (instance, probe, key), at Warning under the guard's
own name. It is not a record: tools/tviburi-check reads only `{"tviburi":...}` lines, so no verdict changes (the control run on the
whole suite checks that). The probes:
  STOCKWRONG / ACK / INHERITED / STOCKUNDEF   a write that passes a row of that class, once per field (and the "V" form once per
                                              field and value): the third record kind's count (WO (1), F5-F7)
  NARROW                                      a value written to a row outside the values its text says TVI-WO-1206 read
  EVERY                                       a write to a row "read for every value"
  PINS                                        an SPI, USART or I2C start with a required signal on no pin of a guarded port (F2);
                                              the key names the moment (SPI: SPE or CSTART)
  PINS-NOPORT                                 the same start with no guarded GPIO port to ask
  PLLRUN                                      a PLL output counted as running whose frequency the RCC guard's rule refuses (F3)
  PLLON                                       PLLxON set with the PLL outside that rule (F3, the rule at PLLxON)
"""
import pathlib, re, sys

src = pathlib.Path(sys.argv[1])
model = src / 'model'

PROBE = r'''
    // TVI-WO-1309 stage (1) probes (spike/1309/probe/patch.py): never in the repository's model/.
    public static class Probe
    {
        private static readonly HashSet<string> seen = new HashSet<string>();

        private static void Hit(IPeripheral p, string probe, string key, string text)
        {
            lock(seen)
            {
                if(!seen.Add(System.Runtime.CompilerServices.RuntimeHelpers.GetHashCode(p) + "|" + probe + "|" + key))
                {
                    return;
                }
            }
            p.Log(LogLevel.Warning, "TVIBURI-PROBE " + probe + " " + key + (text == "" ? "" : " | " + text));
        }

        public static void Row(IPeripheral p, string cls, string field, string fv, uint v, string behaves)
        {
            var kind = cls.StartsWith("stock, wrong", StringComparison.Ordinal) ? "STOCKWRONG"
                : cls.StartsWith("stock, undefined", StringComparison.Ordinal) ? "STOCKUNDEF"
                : cls.StartsWith("inherited", StringComparison.Ordinal) ? "INHERITED"
                : cls.Contains("acknowledged") ? "ACK" : null;
            if(kind == null)
            {
                return;
            }
            Hit(p, kind, field, "");
            Hit(p, kind + "V", field + "=" + fv, "");
            var text = cls + " " + behaves;
            var m = System.Text.RegularExpressions.Regex.Match(text, @"read for ((?:0x[0-9A-Fa-f]+,?)+)");
            if(m.Success)
            {
                var set = m.Groups[1].Value.Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries).Select(x => Convert.ToUInt32(x, 16));
                if(!set.Contains(v))
                {
                    Hit(p, "NARROW", field + "=" + fv, "read for " + m.Groups[1].Value);
                }
            }
            else if(text.Contains("read for every value"))
            {
                Hit(p, "EVERY", field, "");
            }
        }

        public static void Pins(IPeripheral p, IMachine host, string moment, params string[] suffixes)
        {
            if(!host.TryGetLocalName(p, out var name))
            {
                return;
            }
            var ports = host.GetPeripheralsOfType<GuardedSTM32_GPIOPort>().ToArray();
            if(ports.Length == 0)
            {
                Hit(p, "PINS-NOPORT", name, "");
                return;
            }
            var missing = suffixes.Where(s => s != null).Select(s => name.ToUpperInvariant() + "_" + s)
                .Where(sig => !ports.Any(g => Enumerable.Range(0, 16).Any(i => (g.WhichSignal(i) ?? "").Split('/').Contains(sig)))).ToArray();
            if(missing.Length > 0)
            {
                Hit(p, "PINS", name + "@" + moment + ":" + string.Join(",", missing), "a start with each named signal on no pin of " + ports.Length + " guarded ports");
            }
            else
            {
                Hit(p, "PINSOK", name + "@" + moment, "every named signal on a pin");
            }
        }

        public static void Pll(IPeripheral p, string probe, string key, string why)
        {
            Hit(p, probe, key, why);
        }
    }
'''

ref = model / 'Refusal.cs'
t = ref.read_text()
i = t.rindex('}')   # the namespace's closing brace
ref.write_text(t[:i] + PROBE + t[i:])

for f in sorted(model.glob('Guarded*.cs')):
    t = f.read_text()
    # 1. Keep each row's class (the release reads it from the text; nine guards drop it at run time).
    m = re.search(r'(        private static Row R\((.*?)\)\n        \{\n            )return new Row\((.*?)\);\n', t)
    assert m, f
    t = t[:m.start()] + '        private static System.Collections.Generic.Dictionary<Row, string> rowClass__;\n\n' + m.group(1) + \
        'var r__ = new Row(' + m.group(3) + '); (rowClass__ ?? (rowClass__ = new System.Collections.Generic.Dictionary<Row, string>()))[r__] = cls; return r__;\n' + t[m.end():]
    # 2. Wrap RefusedField: the original runs, then each row of the written register that passed is probed.
    m = re.search(r'        private bool RefusedField\((.*?)\)\n', t)
    assert m, f
    params = m.group(1)
    names = [p.split()[-1] for p in params.split(',')]
    body = t[m.end():m.end() + 1500]
    key = re.search(r'\.Offset (?:==|!=) (\w+)', body).group(1)
    value = [p.split()[-1] for p in params.split(',') if p.split()[0] == 'uint'][0]
    local = ''   # a key computed in the body (DMAMUX: `var r = RowOffset(b);`) is computed again in the wrapper
    if key not in names:
        local = '            var ' + key + ' = ' + re.search(r'var ' + key + r' = (.*?);', body).group(1) + ';\n'
    wrapper = f'''        private bool RefusedField({params})
        {{
{local}            var refused__ = RefusedFieldInner__({", ".join(names)});
            if(!refused__)
            {{
                foreach(var f__ in Fields)
                {{
                    string c__ = null;
                    if(f__.Offset == {key} && rowClass__ != null && rowClass__.TryGetValue(f__, out c__))
                    {{
                        Probe.Row(this, c__, f__.Register + "." + f__.Name, f__.Format(f__.Of({value})), f__.Of({value}), f__.BehavesAs);
                    }}
                }}
            }}
            PllOnProbe__({key}, {value}, refused__);
            return refused__;
        }}

'''
    t = t[:m.start()] + wrapper + '        private bool RefusedFieldInner__(' + params + ')\n' + t[m.end():]
    if f.name == 'GuardedSTM32H7_RCC.cs':
        t = t.replace('        private bool RefusedFieldInner__(', '''        private void PllOnProbe__(long b, uint value, bool refused)
        {
            if(refused || b != 0)
            {
                return;
            }
            for(var n = 1; n <= 3; n++)
            {
                var on = 1u << (22 + 2 * n);
                if((value & on) != 0 && (Cr() & on) == 0)
                {
                    string why = "";
                    if(PllHz(n, 'q', ref why) == null)
                    {
                        Probe.Pll(this, "PLLON", "pll" + n, why);
                    }
                }
            }
        }

        private bool RefusedFieldInner__(''', 1)
        old = '                return PllOn(n) && en && PllReference(n, cr);\n'
        assert old in t
        t = t.replace(old, '''                var run__ = PllOn(n) && en && PllReference(n, cr);
                if(run__)
                {
                    string why__ = "";
                    if(PllHz(n, output, ref why__) == null)
                    {
                        Probe.Pll(this, "PLLRUN", source, why__);
                    }
                }
                return run__;
''')
    else:
        t = t.replace('        private bool RefusedFieldInner__(', '        private void PllOnProbe__(long b, uint value, bool refused)\n        {\n        }\n\n        private bool RefusedFieldInner__(', 1)
    # 3. The pin query at each bus start, where the kernel clock is asked (TVI-SPI-KERNEL, -USART-, -I2C-).
    if f.name == 'GuardedSTM32H7_SPI.cs':
        a = '        private bool RefusedKernel(uint newCr1)\n        {\n'
        assert a in t
        t = t.replace(a, a + '            Probe.Pins(this, host, (newCr1 & 0x200) != 0 ? "CSTART" : "SPE", "SCK", "MISO", "MOSI");\n')
    if f.name == 'GuardedSTM32F7_USART.cs':
        a = '        private bool RefusedKernel(uint word)\n        {\n'
        assert a in t
        t = t.replace(a, a + '            Probe.Pins(this, host, "UE", (word & 8) != 0 ? "TX" : null, (word & 4) != 0 ? "RX" : null);\n')
    if f.name == 'GuardedSTM32F7_I2C.cs':
        a = '        private bool RefusedKernel(uint word)\n        {\n'
        assert a in t
        t = t.replace(a, a + '            Probe.Pins(this, host, "PE", "SCL", "SDA");\n')
    f.write_text(t)
    print('patched', f.name, 'key', key, 'value', value)
