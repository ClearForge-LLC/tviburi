#!/usr/bin/env python3
# tests/1319/pages.py: TVI-WO-1319. Where each guard field row's RM0433 Rev 9 page citation points: the page that heads the field.
#
#   pages.py regen HELD MODEL > TABLE   (on Furnace, where the held text is) the table, from the held text
#   pages.py check TABLE MODEL          (anywhere) every guard row's page against the table; exit 1 on any difference
#
# A row is a guard's Fields entry R(register, offset, "§section[, §section]", field, msb, lsb, kind, class, text, page...). Its
# key is (guard file, register, field, bits). Its field's heading is a line `Bit N NAME` or `Bits A:B[, ...] NAME`, searched
# only within the row's own sections (each from its body heading, its last occurrence outside the contents, to the next section
# heading), so another register's field never matches. A page runs between the held text's `N/3329` footers. How a row is
# found, in order:
#   name   the row's bits and name (exact, indexed CDMEIF4 by CDMEIF[7:4], an x-form, or Reserved for a Res row), as
#          TVI-WO-1316 stage 2's rule matches them; on the cited page if it is headed there, else the nearest page;
#   form   a heading in the section whose bits overlap the row's, under another form (a wider Reserved span, a split
#          field, a [15:0][1:0] per-pin field); the same page choice;
#   width  no heading: the bits are beyond the register's drawn width. Only the keys WIDTH lists (ruled 2026-12-26T19:20Z,
#          TVI-WO-1319 Amendment 1, Q2); the row keeps its page.
# The table holds no held text: per row its key, the page, how, the heading's line number and the sha256 of that line.
import hashlib, os, re, sys, glob

WIDTH_WHY = "no heading: bits beyond the register's drawn width (16 bits)"
WIDTH = {('GuardedSTM32_Timer.cs', 'TIMx_' + r, 'Res31_16', '31:16') for r in
         ('CR1', 'DIER', 'EGR', 'PSC', 'ARR', 'RCR', 'CCR1', 'CCR2', 'CCR3', 'CCR4', 'DCR', 'CCR6')}
ROW = re.compile(r'^\s*R\("([^"]+)", 0x[0-9A-Fa-f]+, "([^"]*)", "([^"]+)", (\d+), (\d+), .*", (\d+)(?:, (?:null|"[^"]*"))*\),?\s*$')

def rows(model):
    for path in sorted(glob.glob(os.path.join(model, 'Guarded*.cs'))):
        for n, line in enumerate(open(path, encoding='utf-8'), 1):
            m = ROW.match(line)
            if m:
                reg, sec, f, msb, lsb, p = m.group(1), m.group(2), m.group(3), int(m.group(4)), int(m.group(5)), int(m.group(6))
                yield (os.path.basename(path), reg, f, str(msb) if msb == lsb else '%d:%d' % (msb, lsb)), sec, msb, lsb, p, n

def regen(held, model):
    L = open(held, encoding='utf-8', errors='replace').read().split('\n')
    end = {}
    for i, l in enumerate(L):
        m = re.search(r'(?:^|\s)(\d+)/3329(?:\s|$)', l)
        if m: end[int(m.group(1))] = i
    ends = sorted(end.items(), key=lambda kv: kv[1])
    def page_of(i):
        # a heading between two footers more than one page apart (the held text has none for p105 and p354-356) has no page
        j = next(j for j, (k, v) in enumerate(ends) if v >= i)
        if j and ends[j][0] - ends[j - 1][0] != 1: sys.exit('pages: held line %d lies where footers p%d to p%d skip a page' % (i + 1, ends[j - 1][0], ends[j][0]))
        return ends[j][0]
    starts, heads = {}, []
    for i, l in enumerate(L):
        m = re.match(r'^\s*(\d+(?:\.\d+){2,})\s+\S', l)
        if m and '. . .' not in l: starts.setdefault(m.group(1), []).append(i); heads.append(i)
    def section(sec):
        if sec not in starts: return None
        a = starts[sec][-1]; nxt = [i for i in heads if i > a]
        return (a, nxt[0] - 1 if nxt else len(L) - 1)
    NAME = re.compile(r'^\s*Bits?\s+(\d+(?::\d+)?(?:,\s*\d+(?::\d+)?)*)\s+(\S+?)(?:\[[\d:]+\])?(?::|\s|$)')
    FORM = re.compile(r'^\s*Bits?\s+(\d+(?::\s?\d+)?(?:,\s*\d+(?::\s?\d+)?)*)\s+\S')
    def bitset(s):
        out = set()
        for x in s.split(','):
            a = [int(v) for v in x.split(':')]
            out |= set(range(a[-1], a[0] + 1))
        return out
    def by_name(a, b, f, want):
        f = re.sub(r'\[[\d:]+\]$', '', f); base = re.sub(r'\d+$', '', f)
        for i in range(a, b + 1):
            m = NAME.match(L[i])
            if not m or want not in [x.strip() for x in m.group(1).split(',')]: continue
            name = re.sub(r'[,.;]+$', '', m.group(2))
            if (name == f or (re.match(r'^(Reserved|Res\d)', f, re.I) and name.startswith('Reserved'))
                    or (re.search('x', name, re.I) and re.match('^' + re.sub('x', r'\\d+', name, flags=re.I) + '$', f))
                    or (base != f and name == base)):
                yield i
    def by_form(a, b, bits):
        for i in range(a, b + 1):
            m = FORM.match(L[i])
            if m and bitset(m.group(1).replace(' ', '')) & bits: yield i
    out = []
    for key, sec, msb, lsb, p, n in rows(model):
        spans = [section(x.strip().lstrip('§')) for x in sec.split(',')]
        if not all(spans): sys.exit('pages: %s:%d cites a section the held text does not head: %s' % (key[0], n, sec))
        got = None
        for how, find in (('name', lambda a, b: by_name(a, b, key[2], key[3])), ('form', lambda a, b: by_form(a, b, set(range(lsb, msb + 1))))):
            hits = [i for a, b in spans for i in find(a, b)]
            if hits:
                on = [i for i in hits if page_of(i) == p]
                i = on[0] if on else min(hits, key=lambda i: (abs(page_of(i) - p), i))
                got = (page_of(i), how, i + 1, hashlib.sha256(L[i].encode()).hexdigest()); break
        if got is None:
            if key not in WIDTH: sys.exit('pages: %s:%d %s %s %s: its field is headed on no page of its section' % ((key[0], n) + key[1:]))
            got = (p, 'width', '', '')
        out.append(key + got)
    if {k[:4] for k in out if k[5] == 'width'} != WIDTH: sys.exit('pages: WIDTH lists a key no row has')
    print('# TVI-WO-1319: each guard field row\'s page, from RM0433 Rev 9 as held (sha256 %s), by tests/1319/pages.py regen.'
          % hashlib.sha256(open(held, 'rb').read()).hexdigest())
    print('# file\tregister\tfield\tbits\tpage\thow\theld-line\theld-line-sha256 (no held text)')
    for r in out: print('\t'.join(map(str, r)))

def check(table, model):
    want = {}
    for l in open(table, encoding='utf-8'):
        if l.startswith('#') or not l.strip(): continue
        f = l.rstrip('\n').split('\t')
        if tuple(f[:4]) in want: sys.exit('pages: %s twice in the table' % '/'.join(f[:4]))
        want[tuple(f[:4])] = (int(f[4]), f[5])
    bad, seen = [], set()
    for key, sec, msb, lsb, p, n in rows(model):
        if key in seen: bad.append('%s:%d %s: a row twice' % (key[0], n, '/'.join(key[1:]))); continue
        seen.add(key)
        if key not in want: bad.append('%s:%d %s: no table row' % (key[0], n, '/'.join(key[1:]))); continue
        page, how = want[key]
        if how == 'width' and key not in WIDTH: bad.append('%s:%d %s: width, but not a ruled key' % (key[0], n, '/'.join(key[1:])))
        if p != page: bad.append('%s:%d %s: cites p%d, its field is headed on p%d' % (key[0], n, '/'.join(key[1:]), p, page))
    bad += ['%s: a table row no guard has' % '/'.join(k) for k in want if k not in seen]
    for b in bad: print(b)
    print('pages: %d rows, %d differences' % (len(seen), len(bad)))
    return 1 if bad else 0

if __name__ == '__main__':
    if sys.argv[1:2] == ['regen'] and len(sys.argv) == 4: regen(sys.argv[2], sys.argv[3])
    elif sys.argv[1:2] == ['check'] and len(sys.argv) == 4: sys.exit(check(sys.argv[2], sys.argv[3]))
    else: sys.exit('usage: pages.py regen HELD MODEL > TABLE | pages.py check TABLE MODEL')
