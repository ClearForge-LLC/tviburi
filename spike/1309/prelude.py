"""TVI-WO-1309 stage (1), F4: a scratch tree's planted firmware given the supply configuration and VOS1 before anything else.

Usage: python3 -I spike/1309/prelude.py SRC [--flash-cr3]   (a scratch copy; never the repo)

--flash-cr3: flash.rs too, with the supply configuration only (CR3 = 0x02, then ACTVOSRDY): each of its paths writes VOS
itself, so only the missing supply step (p262, p308) is added. What refuses next is flash.rs's own p210 breach, if any
(docs/roadmap.md:170).

Each firmware/*.rs but pwr.rs and flash.rs (both write PWR themselves, and a second CR3 write is TVI-PWR-SUPPLY) has its
`reset` renamed `reset_body`, and a new `reset` writes tests/1308's passing order (firmware/pwr.rs path="order"): PWR_CR3 = 0x02
(LDOEN), wait for PWR_CSR1.ACTVOSRDY (p262, p305-306), PWR_D3CR.VOS = 11 (Scale 1), wait for VOSRDY (p310); then reset_body().
On the board as committed the stock pwr serves both flags at once (Renode 1.17.0 stm32h7.repl L728), so the prelude ends there too.
This moves every firmware's code: armed-replay stamps and microsecond margins are not measured by this variant."""
import pathlib, re, sys

PRELUDE = '''
#[no_mangle]
pub unsafe extern "C" fn reset() -> ! {
    // TVI-WO-1309 stage (1) measurement only: supply, then VOS1, before the planted firmware runs.
    core::ptr::write_volatile(0x5802_480C as *mut u32, 0x0000_0002);
    while core::ptr::read_volatile(0x5802_4804 as *const u32) & (1 << 13) == 0 {}
    core::ptr::write_volatile(0x5802_4818 as *mut u32, 3 << 14);
    while core::ptr::read_volatile(0x5802_4818 as *const u32) & (1 << 13) == 0 {}
    reset_body()
}
'''
SUPPLY = PRELUDE.replace("supply, then VOS1", "the supply only (flash.rs sets VOS per path)").replace(
    "    core::ptr::write_volatile(0x5802_4818 as *mut u32, 3 << 14);\n    while core::ptr::read_volatile(0x5802_4818 as *const u32) & (1 << 13) == 0 {}\n", "")
assert SUPPLY != PRELUDE and '0x5802_4818' not in SUPPLY
src = pathlib.Path(sys.argv[1])
flash = '--flash-cr3' in sys.argv
done = []
for f in sorted((src / 'firmware').glob('*.rs')):
    if f.name == 'pwr.rs' or (f.name == 'flash.rs' and not flash):
        continue
    t = f.read_text()
    t2, n = re.subn(r'#\[no_mangle\]\n(pub (?:unsafe )?extern "C" fn) reset\(\) -> !', r'\1 reset_body() -> !', t)
    if n != 1:
        sys.exit(f'{f.name}: {n} resets')
    f.write_text(t2 + (SUPPLY if f.name == 'flash.rs' else PRELUDE))
    done.append(f.name)
print('prelude in', ' '.join(done))
