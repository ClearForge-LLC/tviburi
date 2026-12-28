//! The refusal storm TVI-WO-1317 (a) tried in its step 0, kept as the record (ruled 2026-12-26T20:40Z), not a bench ELF: many
//! refusals, each one paused and resumed, on a timer left as a refused write leaves Sentinel-03's TIM1. It did not reproduce
//! the cost (FEEDBACK, "(a), step 0"). No dependencies; built with rustc alone, as firmware/dshot.rs, by spike/1317/storm-step0.sh,
//! which copies firmware/supply.rs beside it.
//! - It enables TIM1's clock (RCC_APB2ENR TIM1EN, p470).
//! - It sets TIM1 as Sentinel-03's DShot setup does just before its first frame, read off TVI-WO-1317 step 0's access log
//!   (FEEDBACK block c): CCMR1/2 = 0x6868 (PWM mode 1, preload), ARR = 7, CCER = 0x1111, a UG, BDTR.MOE, CR1 = 0x85.
//! - Its PSC is the one value that matters (step 0, blocks c and d). The stock timer at 0x29 with ARR 7 runs cheaply. At 0xC7
//!   (the word a refused 0x29 left behind) the stock model costs Renode's CPU thread about 45x per virtual second. Both are
//!   values the row allows (`GuardedSTM32_Timer.cs`: 0, 0x29, 0x3f, 0xc7); PSC is set once, before any refusal.
//! - Then, once per DELAY spin iterations (about 1 ms of virtual time, Sentinel-03's frame period), it writes PSC = 0x10, a
//!   value outside the row. That is TVI-TIM-FIELD, unmodeled, dropped (RUL-08), and the timer keeps the PSC set above. The
//!   count goes to MARK after each write.
//! RM0433 Rev 9: RCC_APB2ENR p470; TIM1 §38.4 (CCMRx p1601-1606, CCER p1607, PSC p1609, ARR p1610, BDTR p1614, CR1 p1592).
#![no_std]
#![no_main]

use core::ptr::{read_volatile, write_volatile};

include!("supply.rs");

const RCC_APB2ENR: usize = 0x5802_44F0;
const TIM1: usize = 0x4001_0000;
const PSC: u32 = 0x29;
const DELAY: u32 = 40_000;
const MARK: usize = 0x2000_0100;

unsafe fn w(a: usize, v: u32) {
    write_volatile(a as *mut u32, v);
}

#[no_mangle]
pub unsafe extern "C" fn reset() -> ! {
    supply_vos1(); // the supply, then Scale 1, before anything (firmware/supply.rs)
    w(RCC_APB2ENR, 0x1);
    w(TIM1 + 0x18, 0x6868); // CCMR1
    w(TIM1 + 0x1C, 0x6868); // CCMR2
    w(TIM1 + 0x28, PSC); // PSC
    w(TIM1 + 0x2C, 7); // ARR
    w(TIM1 + 0x20, 0x1111); // CCER: CC1E-CC4E
    w(TIM1 + 0x14, 1); // EGR.UG
    w(TIM1 + 0x44, 0x8000); // BDTR.MOE
    w(TIM1, 0x85); // CR1: CEN, URS, ARPE
    let mut n = 0u32;
    loop {
        w(TIM1 + 0x28, 0x10); // refused: TVI-TIM-FIELD, dropped
        n += 1;
        w(MARK, n);
        let mut k = 0u32;
        while k < DELAY {
            k = read_volatile(&k) + 1; // a spin the compiler keeps, with no bus access
        }
    }
}

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    loop {}
}
