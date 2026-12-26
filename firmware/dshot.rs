//! The DShot probe for the timer and DMA guards (TVI-WO-1315): ArduPilot's `send_pulses_DMAR` pattern (RCOutput.cpp), as
//! Sentinel-03 runs it. No dependencies; built with rustc alone, as dma.rs. It enables DMA1's and DMA2's clocks (RCC_AHB1ENR,
//! p455) and TIM1's (RCC_APB2ENR TIM1EN, p470), then arms TIM1 first: PSC = 0xC7, ARR = 999, DCR = DBA 13 (CCR1) | DBL 3 (four
//! transfers, p1615), a UG that loads PSC (p1609) before UDE is set, DIER.UDE, CEN, and waits for CNT to wrap (an update event), so its update DMA request is already held (p641) when DMA2
//! stream 3 is enabled on DMAMUX1 channel 11, request 15 (TIM1_UP, Table 124 p697): PAR = TIM1_DMAR (p1616), M0AR = three frames
//! of four words in AXI SRAM, NDT = 12, FCR = DMDIS | FTH full (four words), CR = M2P, word to word, MINC, PL 3, TEIE, TCIE
//! (§15.5.5 p663). It then polls NDT until EN clears, counting each change of NDT: a step of four is one burst.
//! MARK_READ = steps of 4 | other steps << 8 | NDT seen at EN's write << 16; MARK_READ2 = EN | NDT << 8 at the end.
#![no_std]
#![no_main]

use core::ptr::{read_volatile, write_volatile};

include!("supply.rs");

const RCC_AHB1ENR: usize = 0x5802_44D8;
const RCC_APB2ENR: usize = 0x5802_44F0;
const TIM1: usize = 0x4001_0000;
const S3: usize = 0x4002_0400 + 3 * 0x18; // DMA2 stream 3 (§15.5.11 Table 117 p668)
const DMAMUX1_C11CR: usize = 0x4002_0800 + 4 * 11;
const FRAMES: usize = 0x2400_0000;
const MARK_AFTER: usize = 0x2000_0104;
const MARK_READ: usize = 0x2000_0108;
const MARK_READ2: usize = 0x2000_010C;

unsafe fn w(a: usize, v: u32) {
    write_volatile(a as *mut u32, v);
}

unsafe fn r(a: usize) -> u32 {
    read_volatile(a as *const u32)
}

#[no_mangle]
pub unsafe extern "C" fn reset() -> ! {
    supply_vos1(); // the supply, then Scale 1, before anything (firmware/supply.rs)
    w(RCC_AHB1ENR, 0x3);
    w(RCC_APB2ENR, 0x1);
    for f in 0..3u32 {
        for k in 0..4u32 {
            w(FRAMES + 16 * f as usize + 4 * k as usize, 0x10 * (f + 1) + k + 1); // 0x11-0x14, 0x21-0x24, 0x31-0x34
        }
    }
    w(TIM1 + 0x28, 0xC7); // PSC
    w(TIM1 + 0x2C, 999); // ARR
    w(TIM1 + 0x48, 13 | 3 << 8); // DCR
    w(TIM1 + 0x14, 1); // EGR.UG: PSC loaded (p1609), with UDE still 0, so no request
    w(TIM1 + 0x0C, 1 << 8); // DIER.UDE
    w(TIM1, 1); // CR1.CEN
    let mut prev = r(TIM1 + 0x24);
    loop {
        // CNT wraps at the first overflow, an update event, so the request is held (SR is not read: its CCxIF reads refuse
        // TVI-TIM-CCIF once the counter has run)
        let c = r(TIM1 + 0x24);
        if c < prev {
            break;
        }
        prev = c;
    }
    w(DMAMUX1_C11CR, 15);
    w(S3 + 0x18, (TIM1 + 0x4C) as u32); // PAR = TIM1_DMAR
    w(S3 + 0x1C, FRAMES as u32); // M0AR
    w(S3 + 0x14, 12); // NDTR
    w(S3 + 0x24, 0x7); // FCR: DMDIS, FTH full
    w(S3 + 0x10, 0x3_5454); // CR: PL 3, MSIZE word, PSIZE word, MINC, M2P, TCIE, TEIE
    w(S3 + 0x10, r(S3 + 0x10) | 1); // EN, by a read-modify-write
    let mut last = r(S3 + 0x14) & 0xFFFF;
    let (mut good, mut bad) = (0u32, 0u32);
    w(MARK_READ, last << 16);
    if last != 12 {
        if 12 - last == 4 { good = 1 } else { bad = 1 } // the held request, served at EN's write
    }
    let mut n = 0u32;
    loop {
        let on = r(S3 + 0x10) & 1 != 0; // EN first: its clear comes with NDT's last step, which the read below then sees
        let now = r(S3 + 0x14) & 0xFFFF;
        if now != last {
            if last - now == 4 { good += 1 } else { bad += 1 }
            last = now;
        }
        n += 1;
        if !on || n >= 2_000_000 {
            break;
        }
    }
    w(MARK_READ, good | bad << 8 | r(MARK_READ));
    w(MARK_READ2, r(S3 + 0x10) & 1 | (r(S3 + 0x14) & 0xFFFF) << 8);
    w(MARK_AFTER, 0xAF7E_0002);
    loop {}
}

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    loop {}
}
