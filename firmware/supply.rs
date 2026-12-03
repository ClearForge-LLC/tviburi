// TVI-WO-1309 S3a (F4; ruled 2026-12-02T11:57Z Q6): the power sequence every planted firmware but pwr.rs (its subject)
// runs first, so that the PWR guard, once on the board (S3b), judges the case's own subject and not a missing supply step.
// Included by the firmware's `reset` (`include!("supply.rs")`), each built alone with rustc. Measured as
// spike/1309/prelude.py (stage (1), probe-pwr-vos1).
//   supply()      PWR_CR3 = 0x02 (LDOEN, the supply configuration; p308), then wait for PWR_CSR1.ACTVOSRDY (bit 13; p262,
//                 p305-306). Written once: a second CR3 write is TVI-PWR-SUPPLY (p307-308).
//   supply_vos1() supply(), then PWR_D3CR.VOS = 11 (Scale 1; p310), then wait for VOSRDY (bit 13; p310): the scale whose limits
//                 (DS12117 Rev 10 Table 111 p210) every planted firmware's clocks fit.
// RM0433 Rev 9 §6.8 (PWR_CSR1 p305-306, PWR_CR3 p307-308, PWR_D3CR p310). On the board's stock pwr (Renode 1.17.0
// stm32h7.repl L728) both flags read set at once, so both waits end on their first read.

#[allow(dead_code)]
unsafe fn supply() {
    core::ptr::write_volatile(0x5802_480C as *mut u32, 0x0000_0002);
    while core::ptr::read_volatile(0x5802_4804 as *const u32) & (1 << 13) == 0 {}
}

#[allow(dead_code)]
unsafe fn supply_vos1() {
    supply();
    core::ptr::write_volatile(0x5802_4818 as *mut u32, 3 << 14);
    while core::ptr::read_volatile(0x5802_4818 as *const u32) & (1 << 13) == 0 {}
}
