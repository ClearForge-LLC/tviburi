// TVI-WO-1309 S4a (F2; ruled 2026-12-03T20:53Z, spike/1309/RESULTS.md §10.2): each bus a planted firmware starts has its
// signals routed to pins first, as a board's firmware does, so that a pin rule (S4b) judges the case's own subject.
// Included by the firmware that starts a bus (`include!("pins.rs")`), each built alone with rustc, and called first in `reset`,
// before the supply, as ChibiOS's __early_init runs stm32_gpio_init before stm32_clock_init: never inlined, with nothing live at
// the call, so that the code after it is the code before S4a, moved by the call alone.
//   route()  RCC_AHB4ENR.GPIOxEN (p461) by read-modify-write and read back (p372 b)); then, for each pin, its AFSEL (AFRL or
//            AFRH, p545-546) and then MODER = 10 (alternate function, p541), each by read-modify-write, so that the pin never
//            sits in AF mode on another AF (AF0 is a blank cell for most of these pins: TVI-GPIO-AF).
// The pins (DS12117 Rev 10 Table 9; model/ds12117-rev10-table9.tsv), all bonded on LQFP144 (Table 8): Sentinel-02's hwdef
// where it has the bus (tests/1301/fixtures/aet-1c32c8ea-ardupilot/boards/sentinel-02.hwdef.dat:19-30); otherwise the
// first cell in the table's order on a pin that is no debug pin (PA13-PA15, PB3, PB4), no board LED (PB0, PB14, PE1;
// model/tviburi-nucleo-h753zi.repl) and no other route's, but UART8_TX, whose only other pin (PJ8, p99) LQFP144 lacks.

#[allow(dead_code)]
#[inline(never)]
unsafe fn route(port: usize, pins: &[(usize, u32)]) {
    let enr = 0x5802_44E0 as *mut u32; // RCC_AHB4ENR
    core::ptr::write_volatile(enr, core::ptr::read_volatile(enr) | 1 << port);
    let _ = core::ptr::read_volatile(enr);
    let base = 0x5802_0000 + 0x400 * port; // GPIOA-GPIOK (RM0433 Rev 9 Table 8 p132)
    for &(pin, af) in pins {
        let afr = (base + 0x20 + 4 * (pin / 8)) as *mut u32;
        let s = 4 * (pin % 8);
        core::ptr::write_volatile(afr, core::ptr::read_volatile(afr) & !(0xF << s) | af << s);
        let moder = base as *mut u32;
        core::ptr::write_volatile(moder, core::ptr::read_volatile(moder) & !(3 << 2 * pin) | 2 << 2 * pin);
    }
}

#[allow(dead_code)]
const PA: usize = 0;
#[allow(dead_code)]
const PB: usize = 1;
#[allow(dead_code)]
const PC: usize = 2;
#[allow(dead_code)]
const PE: usize = 4;

#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_spi1() {
    route(PA, &[(5, 5), (6, 5), (7, 5)]); // SPI1_SCK, SPI1_MISO, SPI1_MOSI: PA5-PA7 AF5 (p89)
}

#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_usart1() {
    route(PA, &[(9, 7), (10, 7)]); // USART1_TX, USART1_RX: PA9, PA10 AF7 (p89)
}

#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_usart1_tx() {
    route(PA, &[(9, 7)]); // USART1_TX: PA9 AF7 (p89)
}

#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_usart3_tx() {
    route(PB, &[(10, 7)]); // USART3_TX: PB10 AF7 (p91)
}

#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_i2c1() {
    route(PB, &[(6, 4), (7, 4)]); // I2C1_SCL, I2C1_SDA: PB6, PB7 AF4 (p90)
}

/// USART6, UART4, UART5, UART7 and UART8's TX and RX (usart.rs `kernelports`).
#[allow(dead_code)]
#[inline(never)]
unsafe fn pins_kernelports() {
    route(PC, &[(6, 7), (7, 7)]); // USART6_TX, USART6_RX: PC6, PC7 AF7 (p92)
    route(PA, &[(0, 8), (1, 8)]); // UART4_TX, UART4_RX: PA0, PA1 AF8 (p89)
    route(PB, &[(13, 14), (5, 14)]); // UART5_TX: PB13 AF14 (p91; PB6 is I2C1_SCL's); UART5_RX: PB5 AF14 (p90)
    route(PE, &[(8, 7)]); // UART7_TX: PE8 AF7 (p94; PA15 and PB4 are debug pins)
    route(PA, &[(8, 11)]); // UART7_RX: PA8 AF11 (p89)
    route(PE, &[(1, 8), (0, 8)]); // UART8_TX: PE1 AF8 (p94; the yellow LED's pin, PJ8 not on LQFP144); UART8_RX: PE0 AF8
}
