"""TVI-WO-1309 stage (1), F4: a scratch tree's planted firmware given the supply configuration and VOS1 before anything else.

Usage: python3 -I spike/1309/prelude.py SRC   (a scratch copy; never the repo)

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
src = pathlib.Path(sys.argv[1])
done = []
for f in sorted((src / 'firmware').glob('*.rs')):
    if f.name in ('pwr.rs', 'flash.rs'):
        continue
    t = f.read_text()
    t2, n = re.subn(r'#\[no_mangle\]\n(pub (?:unsafe )?extern "C" fn) reset\(\) -> !', r'\1 reset_body() -> !', t)
    if n != 1:
        sys.exit(f'{f.name}: {n} resets')
    f.write_text(t2 + PRELUDE)
    done.append(f.name)
print('prelude in', ' '.join(done))
