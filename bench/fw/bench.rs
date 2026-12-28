//! Bench-only probes for the Nucleo bench kit (TVI-WO-1313): the rows of model/bench-checks.tsv that no variant in
//! firmware/ runs as its procedure says. No dependencies; built with rustc alone, as firmware/*.rs (bench/build.sh), with
//! firmware/link.x, firmware/supply.rs and firmware/pins.rs included as they are. Variant chosen with `--cfg path="..."`.
//!
//! Every path ends by writing the done-marker MARK = 0xAF7E0002 (the word firmware/*.rs writes, at the same DTCM address),
//! then spins. A wait that runs out writes MARK = 0xAF7E00EE instead, with STAGE naming the wait, so bench/run.sh reads an
//! unfinished run as unfinished. Values the row reads at a moment (before a later write, or before a probe read would
//! change them) are captured by the firmware into C0..C7; the probe reads the rest after the end.
//!   STAGE 0x20000100, MARK 0x20000104, C0..C7 0x20000108..0x20000124; the fault handler's own words (f2, f3, f4), FAULTS
//!   0x20000128, then the first fault's CFSR, HFSR, BFAR and stacked PC 0x2000012C..0x20000138. bench/run.sh zeroes
//!   0x20000100..0x20000138 before each run.
//!
//! SPI1 is made ready first in every SPI path of group 1 (spi1_ready): PLL1ON, PLL1RDY waited, SPI1EN, the enable read back
//! (p372 b)). spi1.rs writes SPI1 at once after PLL1ON and SPI1EN, and on silicon (t9o777, kit 242c7b3) every such write
//! read back 0 (B1, B2, B3 unclear): x1 tells which of the two waits silicon needed.
//!   path="b1"  - B1: SPI1 ready; CFG2 = MASTER|SSM, then CR1 = SPE with SSI = 0 (spi1.rs "modf"): silicon's mode fault.
//!   path="b2"  - B2: SPI1 ready; CR1 = SSI, CFG2 = MASTER|SSM, CR1 |= SPE (spi1.rs "modeled"), then CFG2 written with
//!                SSIOP = 1. C0 = CFG2 before, C1 = CFG2 after.
//!   path="b3"  - B3: SPI1 ready; CFG2 = MASTER, CR1 = IOLOCK, then CFG2 = MASTER|SSM (spi1.rs "iolock").
//!   path="b4"  - B4: enabled as b2, then CFG1 written with MBR = 011 (bits 30:28) by read-modify-write. C0 = CFG1 before,
//!                C1 = CFG1 after, C2 = CR1 (SPE = 1: the start took).
//!   path="b5"  - B5: PLL1 on and ready, SPI1EN never set, CFG2 = MASTER|SSM; then SPI1EN (read back), then C0 = CFG2; then
//!                CFG2 written again, C1 = CFG2 (the write takes once enabled: the requirement).
//!   path="x1"  - not a bench-checks row: the diagnostic for B1-B3. SPI1EN (read back) with PLL1 off; CFG2 = MASTER|SSM, C0 =
//!                CFG2; then PLL1ON, PLL1RDY; CFG2 written again, C1 = CFG2. C0 = 0x04400000: a write needs only the bus
//!                clock, as the twin takes it; C0 = 0 and C1 = 0x04400000: SPI1 ignores writes with no kernel clock.
//!   path="r10" - R10: PLLSRC = 00 (HSI), PLL1ON, PLL1RDY; HSE on in bypass (the Nucleo's HSE is the ST-LINK's 8 MHz MCO,
//!                UM2407 Rev 6 §7.5.1 p26: HSEBYP, then HSEON, HSERDY); SW = 010, SWS = 010; HSION cleared.
//!                C0 = RCC_CR before the clear, C3 = PLLCKSELR and C4 = CFGR before it (the proof: PLL1 on HSI, sys_ck
//!                on HSE); RCC_CR after it at about 60 us (C1), 1.3 ms (C5) and 7 ms (C6); C2 = RCC_CFGR after.
//!   path="r13" - R13: PLLCKSELR and PLL1DIVR at reset (PLLSRC 00, DIVM1 32), PLL1ON, PLL1RDY; then PLLCKSELR written with
//!                PLLSRC = 01 (CSI) and the rest unchanged. C0 = PLLCKSELR before, C1 = PLLCKSELR after, C2 = RCC_CR after.
//!   path="d2"  - D2: DMA1EN; A = 0x24000000 filled with 0xFFFF counting bytes, C = 0x24020000 zeroed; DMA1 stream 0
//!                memory-to-memory, PAR = A, M0AR = C, NDT = 0xFFFF, bytes, PINC and MINC, FCR as dma.rs (0x21), EN; while EN
//!                reads 1, S0PAR = A + 0xC. C0 = S0PAR at once after the write, C1 = S0CR read just before it (EN = 1 if the
//!                write was made under EN; 0: EN had cleared, no write made), C2 = LISR at the end, C3 = S0NDTR at the end,
//!                C4 = the first byte offset where C differs from A (0xFFFFFFFF: none), C5 = how many bytes differ,
//!                C6 = 1 if from that offset C follows A 12 bytes on (the next 256 bytes checked): the row's jump by 12.
//!   path="f2"  - F2: the supply, VOS1, FLASH_ACR = 0x12 (LATENCY 2, WRHIGHFREQ 01), sys_ck 400 MHz on PLL1 with HPRE /2
//!                (AXI 200 MHz), bank 2 unlocked, sector 7 erased (SER2, SNB2 = 7, START2; QW2 waited), one 32-byte flash
//!                word programmed at 0x081E0000 (PG2; QW2 waited), read back, bank 2 locked. C0 = SR2 after the erase,
//!                C1 = SR2 after the program, C2 = how many of the 8 words read back wrong, C3 = the first word read back,
//!                C4 = FLASH_ACR, C5 = SR2 after the read-back (SNECCERR2 and DBECCERR2 are raised by a read). The fault
//!                handler is installed first, as f4's: a read that bus-faults is recorded (FAULTS, BFAR) and stepped past.
//!   path="f3"  - F3: f2 with FLASH_ACR = 0x32 (WRHIGHFREQ 11, as ArduPilot programs).
//!   path="f4"  - F4: a fault handler installed (VTOR), then FLASH_KEYR2 = 0x12345678, then KEY1 and KEY2. FAULTS and the
//!                first fault's CFSR, HFSR, BFAR and stacked PC in the handler's words; C5 = FLASH_CR2 after the right keys.
//!   path="a1"  - A1: ADC12EN; PLL2 started from its reset values (pll2_p_ck, ADCSEL's reset source), PLL2RDY; ADC1 with
//!                CKMODE = 00 (CCR PRESC /4, BOOST 10, as adc.rs "kernel"), out of deep power-down, regulator on, calibrated
//!                (ADCALLIN, ADCAL), ADEN, ADRDY; channel 10 preselected and sequenced alone; PLL2ON = 0, PLL2RDY = 0 waited;
//!                ADSTART; about 10 ms or more. C0 = ISR, C1 = CR, C2 = DR (read last: it clears EOC), C3 = RCC_CR.
//!   path="p2a" - P2's first step: pwr.rs "second"'s writes (PWR_CR3 = 0x02, ACTVOSRDY waited, then 0x06), after C1 = RCC_RSR
//!                at boot (then cleared, as p2r) and C0 = PWR_CR3 before any write, so that a power-on is shown, not assumed.
//!                C2 = PWR_CR3 after both writes, C3 = PWR_CSR1.
//!   path="p2r" - P2's second and third steps: no supply write before its own. C0 = PWR_CR3 before any write, C1 = RCC_RSR
//!                (then cleared: RMVF set and reset, p451), then PWR_CR3 = 0x06; C2 = PWR_CR3 after, C3 = PWR_CSR1,
//!                C4 = boots since bench/run.sh zeroed it (DTCM survives a system reset, not a power cycle).
//! Group 2 (a scope on SPI1's SCK, PA5: Zio D13, CN7 pin 10, UM2407 Rev 6 Table 18). SPI1 is a master at MBR = 111 (/256),
//! so SCK is slow enough for any scope: 781 kHz on pll1_q_ck at 200 MHz, 250 kHz on per_ck at 64 MHz, 31 kHz on HSE's 8 MHz.
//!   path="sscar"  - R1 and B6: SPI1EN with SPI123SEL at 000 and PLL1 never started; then two bytes (TSIZE = 2, TXDR, CSTART: see spi1_go).
//!   path="s001"   - R2 and B7 (re-pointed, TVI-WO-1314 item 1): SPI123SEL = 001 (pll2_p_ck) with PLL1 and PLL2 never started,
//!                 SPI1EN; then two bytes as sscar.
//!   path="g1"     - G1: PA5 AFSEL = 6 (blank, DS12117 Rev 10 Table 9 p89), MODER5 = 10; PLL1 started, SPI1EN; two bytes as sscar.
//!                 These three: C0 = SPI1 SR about 1 s after the bytes, C1 = CR1, C2 = CR2.
//!   path="spll", "ssel", "sen", "sosc", "sckper" - R4, R5, R6, R7, R8: SPI1 sending continuously (TSIZE = 0, CSTART, TXDR fed
//!                 whenever TXP = 1) for about 3 s (12 SysTick wraps of 2^24 core cycles at 64 MHz), then the loss (PLL1ON
//!                 cleared; SPI123SEL = 001; SPI1EN cleared; HSEON cleared; CKPERSEL = 01), then fed for about 2 s more.
//!                 C0 = bytes sent before the loss, C1 = bytes accepted after it (the FIFO's 16 at most if SCK stopped),
//!                 C2 = SR after, C3 = RCC_CR before the loss, C4 = RCC_CR after, C5 = RCC_D1CCIPR after. Then the marker,
//!                 and SPI1 is fed for ever, so that a clock the loss did not stop shows on the scope.
//! Group 2, the other pins (UM2407 Rev 6 Tables 18, 19 and 22; DS12117 Rev 10 Table 9):
//!   path="u3"     - U3: PB6 in AF7 (USART1_TX, p90; CN12 pin 17: PA9, pins.rs's, is USB VBUS on this board, UM2407 Table 9 SB23),
//!                 USART16SEL = 010 (pll3_q_ck, PLL3 never started), USART1EN, BRR 0x22C (115200 baud at 64 MHz, as rcc.rs),
//!                 CR1 = UE|TE, TDR = 0x55, about 0.26 s. C0 = ISR, C1 = CR1.
//!   path="i2"     - I2: PB8, PB9 in AF4 (I2C1_SCL, I2C1_SDA, p90; Zio D15 and D14, CN7 pins 2 and 4), open-drain with their
//!                 pull-ups on; I2C123SEL = 01 (pll3_r_ck, PLL3 never started), I2C1EN, CR1 = 0, TIMINGR 0x10C7123C (i2c.rs's
//!                 config), CR1 = PE; CR2 = a one-byte write to 0x50 with START; about 0.26 s. C0 = ISR, C1 = CR2.
//!   path="g3a", "g3b" - G3: PA8 in AF0 (MCO1, p89; CN12 pin 23, TP4), very high speed; RCC_CFGR.MCO1 = 000 (hsi_ck) with
//!                 MCO1PRE = 0000 (g3a), then (g3b) MCO1PRE = 0100 (/4). C0 = RCC_CFGR.
//!   path="r11a", "r11b" - R11: ArduPilot's PLL2 (PLLCKSELR 0x00408040, PLL2DIVR 0x0704022C, PLLCFGR 0x01BF0FFD, or (r11b) the
//!                 same with PLL2VCOSEL = 0), PLL2ON, PLL2RDY waited about 0.5 s without stopping; PC9 in AF0 (MCO2, p92; CN12
//!                 pin 1, CN8 pin 4), very high speed; MCO2 = 001 (pll2_p_ck), MCO2PRE = 1010 (/10). C0 = RCC_CR, C1 = CFGR.
//!   path="r14"    - R14: PC9 as r11; PLL2ON at reset values, PLL2RDY; MCO2 as r11; about 10.5 s; then PLLCKSELR written with
//!                 DIVM2 = 16. C0 = PLLCKSELR before, C1 = PLLCKSELR after, C2 = RCC_CR.
//! Group 3 (a soak, a timer count or the host's serial port):
//!   path="f1"     - F1: CRC-32 of the first 64 KiB of flash at 64 MHz (C0); FLASH_ACR = 0; PLL1 400 MHz (flash.rs's pll400),
//!                 HPRE /2, SW = PLL1; then the CRC 100 times. C1 = mismatches, C2 = CRCs done, C3 = ACR, C4 = CFGR. A fault
//!                 ends the run (FAULTS and the first fault's words). Out of envelope: 0 wait states at a 200 MHz AXI.
//!   path="p4"     - P4: boots counted (C6) and RCC_RSR at boot (C5, then cleared); the supply (LDO, VOS1), ACR 0x24 (LATENCY
//!                 4), PLL1 400 MHz, AHB and APBs /2; the CRC (C0); then PWR_D3CR.VOS = 01 (Scale 3) with the clocks left; for
//!                 about 10 s (239 SysTick wraps at 400 MHz) the CRC and a RAM pattern over 64 KiB of AXI SRAM. C1 = CRC
//!                 mismatches, C2 = RAM mismatches, C3 = passes, C4 = RCC_RSR at the end. Out of envelope.
//!   path="r12"    - R12: boots and RSR as p4; PWR_CR3 = LDO, VOS left at Scale 3; ACR 0x24; PLL1 200 MHz (DIVP1 /4), sys_ck
//!                 on PLL1, every prescaler /1 (APB1 200 MHz); USART3 (PD8, PD9: the VCP) at 115200 on rcc_pclk1 (BRR
//!                 0x6C8); for about 10 s (120 wraps at 200 MHz) every byte received echoed, between 16-byte CRC steps. C1 = CRC
//!                 mismatches, C2 = bytes echoed, C3 = passes, C4 = RSR at the end, C7 = ISR's error flags seen. Out of envelope.
//!   path="p1"     - P1: SysTick on sys_ck (64 MHz HSI); RCC_RSR at boot (C3, then cleared); PWR_CR3 = 0x2, cycles to
//!                 ACTVOSRDY (C0); PWR_D3CR.VOS = 11, VOSRDY at the first read (C2), cycles to VOSRDY (C1).
//!   path="p3"     - P3: the supply (LDO, VOS1); ten times USB33DEN cleared, about 1 ms, then set, cycles to USB33RDY. C0 = the
//!                 most, C1 = the least, C2 = polls that ran out, C3 = times USB33RDY was still 1 before the set, C4 = the
//!                 first count, C5 = PWR_CR3 at the end.
//!   path="d3"     - D3: USART3 TX (PD8) at 115200 with TE, DMAT; one byte '0' by the CPU (the port's control); DMA1EN; DMAMUX1_C0CR = 0 (DMAREQ_ID 0); stream 0 M2P from four
//!                 bytes 0x31-0x34 in AXI SRAM to USART3_TDR, bytes, MINC, direct, EN; about 0.26 s. C0 = S0NDTR, C1 = LISR,
//!                 C2 = S0CR.
//!   path="p5"  - P5: no supply write before its own. C0 = PWR_CR3 before any write; PWR_CR3 = 0x03, C1 = PWR_CR3,
//!                C2 = PWR_CSR1; PWR_CR3 = 0x02, C3 = PWR_CR3, C4 = PWR_CSR1; C5 = RCC_RSR at boot (then cleared, as p2r).
//!   path="p6"  - P6 (TVI-WO-1314): p5, then PWR_CR3 = 0x01000002 (USB33DEN), C6 = PWR_CR3: a lock ignores the upper bytes too.
//! Registers: RM0433 Rev 9 (RCC §8.7: CR p383-386, CFGR p391, PLLCKSELR p398-399, PLL1DIVR p403-404, RSR p450-451; SPI §50.11;
//! DMA §15.5; FLASH §4.9: SR2 bits as SR1's, p207-208; ADC §25.6-25.7; PWR §6.8). The Cortex-M7 fault registers (SCB CFSR
//! 0xE000ED28, HFSR 0xE000ED2C, BFAR 0xE000ED38, VTOR 0xE000ED08) are from the ARMv7-M architecture, from memory.
#![no_std]
#![no_main]
#![allow(dead_code)]

use core::ptr::{read_volatile, write_volatile};

const STAGE: usize = 0x2000_0100;
const MARK: usize = 0x2000_0104;
const C: usize = 0x2000_0108;
const DONE: u32 = 0xAF7E_0002;
const TIMEOUT: u32 = 0xAF7E_00EE;

const RCC: usize = 0x5802_4400;
const RCC_CR: usize = RCC;
const RCC_CFGR: usize = RCC + 0x010;
const RCC_PLLCKSELR: usize = RCC + 0x028;
const RCC_RSR: usize = RCC + 0x0D0;
const RCC_AHB1ENR: usize = RCC + 0x0D8;
const RCC_APB2ENR: usize = RCC + 0x0F0;
const PWR_CSR1: usize = 0x5802_4804;
const PWR_CR3: usize = 0x5802_480C;
const PWR_D3CR: usize = 0x5802_4818;
const SPI1: usize = 0x4001_3000;
const DMA1: usize = 0x4002_0000;
const FLASH: usize = 0x5200_2000;
const ADC1: usize = 0x4002_2000;

unsafe fn w(a: usize, v: u32) {
    write_volatile(a as *mut u32, v);
}

unsafe fn r(a: usize) -> u32 {
    read_volatile(a as *const u32)
}

unsafe fn cap(i: usize, v: u32) {
    w(C + 4 * i, v);
}

/// Waits until `(r(a) & mask) == want`, at most `n` reads; on running out, MARK = TIMEOUT with STAGE = `stage`, and spins.
unsafe fn wait(stage: u32, a: usize, mask: u32, want: u32, n: u32) {
    w(STAGE, stage);
    let mut i = 0u32;
    while r(a) & mask != want {
        i += 1;
        if i >= n {
            w(MARK, TIMEOUT);
            loop {}
        }
    }
}

/// About `n` loop turns of a volatile read: lets time pass.
unsafe fn pause(n: u32) {
    let mut i = 0u32;
    while i < n {
        let _ = r(STAGE);
        i += 1;
    }
}

include!("../../firmware/supply.rs");
include!("../../firmware/pins.rs");

/// PLL1ON and PLL1RDY (pll1_q_ck, SPI1's kernel clock at reset), then SPI1EN, read back.
#[cfg(any(path = "b1", path = "b2", path = "b3", path = "b4"))]
unsafe fn spi1_ready() {
    pll1_ready();
    w(RCC_APB2ENR, r(RCC_APB2ENR) | (1 << 12));
    let _ = r(RCC_APB2ENR);
}

#[cfg(any(path = "b1", path = "b2", path = "b3", path = "b4", path = "b5", path = "x1"))]
unsafe fn pll1_ready() {
    w(RCC_CR, r(RCC_CR) | (1 << 24));
    wait(9, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
}

/// SPI1 ready, then started as spi1.rs "modeled": CR1 = SSI, CFG2 = MASTER|SSM, CR1 |= SPE.
#[cfg(any(path = "b2", path = "b4"))]
unsafe fn spi1_modeled() {
    spi1_ready();
    w(SPI1, 1 << 12);
    w(SPI1 + 0x0C, (1 << 22) | (1 << 26));
    w(SPI1, r(SPI1) | 1);
}

#[cfg(any(path = "sscar", path = "s001", path = "g1", path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper",
    path = "u3", path = "i2", path = "g3a", path = "g3b", path = "r11a", path = "r11b", path = "r14"))]
mod scope {
    use super::*;
    pub const SR: usize = SPI1 + 0x14;
    pub const TXDR8: *mut u8 = (SPI1 + 0x20) as *mut u8;
    pub const D1CCIPR: usize = RCC + 0x04C;
    pub const D2CCIP1R: usize = RCC + 0x050;

    /// PLL1 as firmware/rcc.rs pll1_on: DIVN1 = 399, DIVP1 /2, DIVQ1 /4 (pll1_q_ck 200 MHz from HSI / 32), PLL1ON, PLL1RDY.
    pub unsafe fn pll1_on() {
        w(RCC + 0x030, (1 << 24) | (3 << 16) | (1 << 9) | 399);
        w(RCC_CR, r(RCC_CR) | (1 << 24));
        wait(10, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
    }
    pub unsafe fn spi123sel(v: u32) {
        w(D2CCIP1R, (r(D2CCIP1R) & !(7 << 12)) | (v << 12));
    }
    pub unsafe fn ckpersel(v: u32) {
        w(D1CCIPR, (r(D1CCIPR) & !(3 << 28)) | (v << 28));
    }
    pub unsafe fn spi1en() {
        w(RCC_APB2ENR, r(RCC_APB2ENR) | (1 << 12));
        let _ = r(RCC_APB2ENR); // p372 b)
    }
    /// The SPI guard's modeled start with SCK at kernel/256: CR1 = SSI, CFG1 = MBR 111 (reset otherwise), CR2.TSIZE = tsize,
    /// CFG2 = MASTER|SSM, SPE; two bytes in TXDR, CSTART. Two, not the rows' one: TSIZE = 1 is a value the twin does not
    /// implement (TVI-SPI-FIELD would come first), and TSIZE = 0 never sets EOT, which the rows read.
    pub unsafe fn spi1_go(tsize: u32) {
        w(SPI1, 1 << 12);
        w(SPI1 + 0x08, (7 << 28) | 0x0007_0007);
        w(SPI1 + 0x04, tsize);
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26));
        w(SPI1, r(SPI1) | 1);
        core::ptr::write_volatile(TXDR8, 0x55);
        core::ptr::write_volatile(TXDR8, 0x55);
        w(SPI1, r(SPI1) | (1 << 9));
    }
    /// Feeds TXDR whenever TXP = 1 until `wraps` SysTick wraps have passed (for ever if 0); the bytes written.
    #[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper"))]
    pub unsafe fn feed(wraps: u32) -> u32 {
        let (mut n, mut k) = (0u32, 0u32);
        loop {
            if wrapped() {
                k += 1;
                if wraps != 0 && k >= wraps {
                    return n;
                }
            }
            if r(SR) & 2 != 0 {
                core::ptr::write_volatile(TXDR8, 0x55);
                n = n.wrapping_add(1);
            }
        }
    }
    /// About `wraps` quarter-seconds of nothing, by the CPU alone (no peripheral read, so that the twin runs it fast).
    pub unsafe fn idle(wraps: u32) {
        pause(wraps.saturating_mul(3_000_000));
    }
}

#[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper", path = "f1", path = "p4", path = "r12",
    path = "p1", path = "p3"))]
const SYST: usize = 0xE000_E010;

/// SysTick on the core clock, wrapping every 2^24 cycles; its counter counts down.
#[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper", path = "f1", path = "p4", path = "r12",
    path = "p1", path = "p3"))]
unsafe fn systick() {
    w(SYST + 4, 0x00FF_FFFF);
    w(SYST + 8, 0);
    w(SYST, 0b101);
}

/// SysTick's count (down), and the cycles since `t0`.
#[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper", path = "f1", path = "p4", path = "r12",
    path = "p1", path = "p3"))]
unsafe fn now() -> u32 {
    r(SYST + 8)
}
#[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper", path = "f1", path = "p4", path = "r12",
    path = "p1", path = "p3"))]
unsafe fn since(t0: u32) -> u32 {
    t0.wrapping_sub(now()) & 0x00FF_FFFF
}

/// A wrap since the last read (COUNTFLAG, which the read clears).
#[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper", path = "f1", path = "p4", path = "r12",
    path = "p1", path = "p3"))]
unsafe fn wrapped() -> bool {
    r(SYST) & (1 << 16) != 0
}

#[cfg(any(path = "f1", path = "p4", path = "r12", path = "p1", path = "p3", path = "d3"))]
mod soak {
    use super::*;
    /// CRC-32 (0xEDB88320, by nibbles) of `len` bytes from `a`.
    pub unsafe fn crc32(a: usize, len: usize) -> u32 {
        !crc_step(!0, a, len)
    }
    /// One step of the CRC: `len` more bytes from `a` into `c` (not yet inverted).
    pub unsafe fn crc_step(mut c: u32, a: usize, len: usize) -> u32 {
        const T: [u32; 16] = [
            0x0000_0000, 0x1DB7_1064, 0x3B6E_20C8, 0x26D9_30AC, 0x76DC_4190, 0x6B6B_51F4, 0x4DB2_6158, 0x5005_713C,
            0xEDB8_8320, 0xF00F_9344, 0xD6D6_A3E8, 0xCB61_B38C, 0x9B64_C2B0, 0x86D3_D2D4, 0xA00A_E278, 0xBDBD_F21C,
        ];
        let mut i = 0;
        while i < len {
            let b = core::ptr::read_volatile((a + i) as *const u8) as u32;
            c = (c >> 4) ^ T[((c ^ b) & 0xF) as usize];
            c = (c >> 4) ^ T[((c ^ (b >> 4)) & 0xF) as usize];
            i += 1;
        }
        c
    }
    /// Boots counted in C6, RCC_RSR at boot in C5, then its flags cleared (RMVF set, then reset).
    pub unsafe fn boot() {
        w(C + 24, r(C + 24) + 1);
        w(C + 20, r(RCC_RSR));
        w(RCC_RSR, 1 << 16);
        w(RCC_RSR, 0);
    }
    /// PLL1 from HSI / 4 (16 MHz, PLL1RGE 11), DIVN1 50 (VCO 800 MHz), DIVP1 `divp` + 1; D1CFGR, D2CFGR, D3CFGR; SW = PLL1.
    pub unsafe fn sys_pll1(divp: u32, d1: u32, d2: u32, d3: u32) {
        w(RCC + 0x28, (r(RCC + 0x28) & !0x3F3) | (4 << 4));
        w(RCC + 0x2C, 0x01FF_000C);
        w(RCC + 0x30, 0x0101_0000 | (divp << 9) | 49);
        w(RCC_CR, r(RCC_CR) | 1 << 24);
        wait(1, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
        w(RCC + 0x1C, d2);
        w(RCC + 0x20, d3);
        w(RCC + 0x18, d1);
        w(RCC_CFGR, (r(RCC_CFGR) & !7) | 3);
        wait(2, RCC_CFGR, 7 << 3, 3 << 3, 10_000_000);
    }
}

/// VTOR to the bench's table, every exception to `bench_fault`.
#[cfg(any(path = "f2", path = "f3", path = "f4", path = "f1", path = "p4", path = "r12"))]
unsafe fn faults_recorded() {
    w(0xE000_ED08, &fault::VECTORS as *const fault::Table as u32);
    core::arch::asm!("dsb sy", "isb sy");
}

#[cfg(any(path = "f2", path = "f3"))]
unsafe fn flash_word(acr: u32) {
    const KEYR2: usize = FLASH + 0x104;
    const CR2: usize = FLASH + 0x10C;
    const SR2: usize = FLASH + 0x110;
    const CCR2: usize = FLASH + 0x114;
    const WORD: usize = 0x081E_0000; // bank 2 sector 7's first flash word (RM0433 Rev 9 Table 7 p131: bank 2 at 0x08100000)
    w(PWR_D3CR, 3 << 14); // VOS1 (supply_vos1 wrote it; kept as flash.rs's vos1 writes it before the raise)
    w(FLASH, acr);
    // flash.rs's pll400(0x8): PLL1 from HSI / 4, PLL1RGE 11, DIVN1 50, DIVP1 /2: 400 MHz; APBs /2, D1CFGR HPRE /2.
    w(RCC + 0x28, (r(RCC + 0x28) & !0x3F3) | (4 << 4));
    w(RCC + 0x2C, 0x01FF_000C);
    w(RCC + 0x30, 0x0101_0000 | (1 << 9) | 49);
    w(RCC_CR, r(RCC_CR) | 1 << 24);
    wait(1, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
    w(RCC + 0x1C, 0x440);
    w(RCC + 0x20, 0x40);
    w(RCC + 0x18, 0x8 | 0x40);
    w(RCC_CFGR, (r(RCC_CFGR) & !7) | 3);
    wait(2, RCC_CFGR, 7 << 3, 3 << 3, 10_000_000);
    w(KEYR2, 0x4567_0123);
    w(KEYR2, 0xCDEF_89AB);
    w(CCR2, 0x0FEF_0000); // clear every flag before the operation
    w(CR2, 0x724); // SNB2 = 7, PSIZE2 = 10, SER2
    w(CR2, 0x7A4); // START2
    pause(100);
    wait(3, SR2, 0x5, 0, 2_000_000_000); // QW2 and BSY2 clear: the erase has ended (a sector erase takes up to seconds)
    cap(0, r(SR2));
    w(CCR2, 0x0FEF_0000);
    w(CR2, 0x22); // PG2, PSIZE2 = 10
    let data = [0x625B_6851u32, 0x1313_0001, 0x1313_0002, 0x1313_0003, 0x1313_0004, 0x1313_0005, 0x1313_0006, 0x1313_0007];
    for (i, d) in data.iter().enumerate() {
        w(WORD + 4 * i, *d);
    }
    core::arch::asm!("dsb sy");
    pause(100);
    wait(4, SR2, 0x5, 0, 100_000_000);
    cap(1, r(SR2));
    w(CR2, 0x20);
    let mut wrong = 0u32;
    for (i, d) in data.iter().enumerate() {
        if r(WORD + 4 * i) != *d {
            wrong += 1;
        }
    }
    cap(2, wrong);
    cap(3, r(WORD));
    cap(4, r(FLASH));
    cap(5, r(SR2));
    w(CR2, r(CR2) | 1); // LOCK2
}

#[cfg(any(path = "f2", path = "f3", path = "f4", path = "f1", path = "p4", path = "r12"))]
mod fault {
    // The fault handler: the exception frame's address (MSP: the bench never leaves it) to `fault_frame`. Returning ends the
    // exception, so an imprecise BusFault resumes after the store; a precise one has its stacked PC moved past the store.
    core::arch::global_asm!(
        ".section .text.bench_fault,\"ax\",%progbits",
        ".global bench_fault",
        ".thumb_func",
        "bench_fault:",
        "mrs r0, msp",
        "b fault_frame",
    );
    extern "C" {
        pub fn bench_fault();
    }
    #[repr(C, align(1024))]
    pub struct Table(pub [unsafe extern "C" fn(); 16]);
    // Exceptions 0-15, every one to the handler (slot 0, the initial SP, is not read through VTOR).
    #[link_section = ".rodata.bench_vectors"]
    pub static VECTORS: Table = Table([bench_fault; 16]);
}

#[cfg(any(path = "f2", path = "f3", path = "f4", path = "f1", path = "p4", path = "r12"))]
const FAULTS: usize = 0x2000_0128;

#[cfg(any(path = "f2", path = "f3", path = "f4", path = "f1", path = "p4", path = "r12"))]
#[no_mangle]
unsafe extern "C" fn fault_frame(frame: *mut u32) {
    const CFSR: usize = 0xE000_ED28;
    const HFSR: usize = 0xE000_ED2C;
    const BFAR: usize = 0xE000_ED38;
    let n = r(FAULTS) + 1;
    w(FAULTS, n);
    let (cfsr, hfsr) = (r(CFSR), r(HFSR));
    if n == 1 {
        w(FAULTS + 4, cfsr);
        w(FAULTS + 8, hfsr);
        w(FAULTS + 12, r(BFAR));
        w(FAULTS + 16, read_volatile(frame.add(6)));
    }
    // A soak (f1, p4, r12): a fault is the row's answer; the run ends at the first, with the marker.
    #[cfg(any(path = "f1", path = "p4", path = "r12"))]
    {
        w(STAGE, 0xFA);
        w(MARK, DONE);
        loop {}
    }
    if n > 8 {
        w(STAGE, 0xF4);
        w(MARK, TIMEOUT);
        loop {}
    }
    // A precise fault (IBUSERR, PRECISERR, or any MemManage or UsageFault bit) re-runs its instruction on return: step past it.
    if cfsr & 0xFFFF_03FF & !(1 << 10) != 0 {
        let pc = read_volatile(frame.add(6));
        let hw = read_volatile(pc as *const u16);
        let len = if hw & 0xF800 >= 0xE800 { 4 } else { 2 };
        write_volatile(frame.add(6), pc + len);
    }
    w(CFSR, cfsr);
    w(HFSR, hfsr);
}

#[no_mangle]
pub unsafe extern "C" fn reset() -> ! {
    #[cfg(any(path = "b1", path = "b2", path = "b3", path = "b4", path = "sscar", path = "s001", path = "spll", path = "ssel",
        path = "sen", path = "sosc", path = "sckper"))]
    pins_spi1(); // as spi1.rs: SPI1's pins first (firmware/pins.rs)
    #[cfg(path = "u3")]
    route(PB, &[(6, 7)]); // USART1_TX
    #[cfg(path = "i2")]
    {
        route(PB, &[(8, 4), (9, 4)]); // I2C1_SCL, I2C1_SDA
        w(0x5802_0404, r(0x5802_0404) | (3 << 8)); // OTYPER: PB8, PB9 open-drain
        w(0x5802_040C, (r(0x5802_040C) & !(0xF << 16)) | (0b0101 << 16)); // PUPDR: PB8, PB9 pull-up
    }
    #[cfg(any(path = "g3a", path = "g3b"))]
    {
        route(PA, &[(8, 0)]); // MCO1
        w(0x5802_0008, r(0x5802_0008) | (3 << 16)); // OSPEEDR8 = 11
    }
    #[cfg(any(path = "r11a", path = "r11b", path = "r14"))]
    {
        route(PC, &[(9, 0)]); // MCO2
        w(0x5802_0808, r(0x5802_0808) | (3 << 18)); // OSPEEDR9 = 11
    }
    #[cfg(not(any(path = "p2a", path = "p2r", path = "p5", path = "p6", path = "p1", path = "r12")))]
    supply_vos1(); // as every planted firmware but pwr.rs (firmware/supply.rs)
    #[cfg(path = "b2")]
    {
        spi1_modeled();
        cap(0, r(SPI1 + 0x0C));
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26) | (1 << 28)); // CFG2 = MASTER|SSM|SSIOP with SPE = 1
        cap(1, r(SPI1 + 0x0C));
    }
    #[cfg(path = "b4")]
    {
        spi1_modeled();
        cap(0, r(SPI1 + 0x08));
        w(SPI1 + 0x08, (r(SPI1 + 0x08) & !(7 << 28)) | (3 << 28)); // CFG1.MBR = 011 with SPE = 1
        cap(1, r(SPI1 + 0x08));
        cap(2, r(SPI1));
    }
    #[cfg(path = "b1")]
    {
        spi1_ready();
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26)); // CFG2 = MASTER|SSM
        w(SPI1, 1); // CR1 = SPE, SSI = 0
    }
    #[cfg(path = "b3")]
    {
        spi1_ready();
        w(SPI1 + 0x0C, (1 << 22) | (1 << 31)); // CFG2 = MASTER|AFCNTR: AFCNTR (no SS effect) is the proof this write took
        w(SPI1, 1 << 16); // CR1 = IOLOCK
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26) | (1 << 31)); // CFG2 = MASTER|SSM|AFCNTR: silicon keeps hardware SS
    }
    #[cfg(path = "b5")]
    {
        pll1_ready(); // the kernel clock runs: only the bus enable is missing
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26)); // CFG2 = MASTER|SSM with SPI1EN = 0
        w(RCC_APB2ENR, r(RCC_APB2ENR) | (1 << 12)); // SPI1EN
        let _ = r(RCC_APB2ENR); // read back the enable before the peripheral (p372 b))
        cap(0, r(SPI1 + 0x0C));
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26));
        cap(1, r(SPI1 + 0x0C));
    }
    #[cfg(path = "x1")]
    {
        w(RCC_APB2ENR, r(RCC_APB2ENR) | (1 << 12)); // SPI1EN, PLL1 off
        let _ = r(RCC_APB2ENR);
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26));
        cap(0, r(SPI1 + 0x0C));
        pll1_ready();
        w(SPI1 + 0x0C, (1 << 22) | (1 << 26));
        cap(1, r(SPI1 + 0x0C));
    }
    #[cfg(path = "r10")]
    {
        w(RCC_PLLCKSELR, r(RCC_PLLCKSELR) & !0b11); // PLLSRC = 00, HSI
        w(RCC_CR, r(RCC_CR) | (1 << 24)); // PLL1ON
        wait(1, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
        w(RCC_CR, r(RCC_CR) | (1 << 18)); // HSEBYP: the ST-LINK's MCO, not a crystal
        w(RCC_CR, r(RCC_CR) | (1 << 16)); // HSEON
        wait(2, RCC_CR, 1 << 17, 1 << 17, 10_000_000);
        w(RCC_CFGR, (r(RCC_CFGR) & !7) | 0b010); // SW = HSE
        wait(3, RCC_CFGR, 7 << 3, 0b010 << 3, 10_000_000);
        // The proof the row needs before its write: PLL1 on and ready, its reference HSI (PLLSRC = 00), sys_ck on HSE.
        cap(0, r(RCC_CR));
        cap(3, r(RCC_PLLCKSELR));
        cap(4, r(RCC_CFGR));
        w(RCC_CR, r(RCC_CR) & !1); // HSION = 0, with HSI feeding PLL1 and PLL1 on
        pause(100); // sys_ck is HSE's 8 MHz: about 60 us
        cap(1, r(RCC_CR));
        pause(2_000); // about 1.3 ms more
        cap(5, r(RCC_CR));
        pause(10_000); // about 6 ms more
        cap(6, r(RCC_CR));
        cap(2, r(RCC_CFGR));
    }
    #[cfg(path = "r13")]
    {
        w(RCC_CR, r(RCC_CR) | (1 << 24)); // PLL1ON, PLLCKSELR and PLL1DIVR at reset
        wait(1, RCC_CR, 1 << 25, 1 << 25, 10_000_000);
        cap(0, r(RCC_PLLCKSELR));
        w(RCC_PLLCKSELR, (r(RCC_PLLCKSELR) & !0b11) | 0b01); // PLLSRC = CSI, the rest unchanged
        cap(1, r(RCC_PLLCKSELR));
        pause(10_000);
        cap(2, r(RCC_CR));
    }
    #[cfg(path = "d2")]
    {
        const A: usize = 0x2400_0000;
        const CC: usize = 0x2402_0000;
        const N: usize = 0xFFFF;
        const S0CR: usize = DMA1 + 0x10;
        w(RCC_AHB1ENR, r(RCC_AHB1ENR) | 1); // DMA1EN
        let _ = r(RCC_AHB1ENR);
        for i in 0..N {
            write_volatile((A + i) as *mut u8, i as u8);
            write_volatile((CC + i) as *mut u8, 0);
        }
        w(DMA1 + 0x24, 0x21); // S0FCR at its reset value, as dma.rs writes it for memory-to-memory: silicon sets DMDIS itself
        // when EN is set with DIR = 10 (RM0433 Rev 9 §15.5.10, DMDIS; from memory: direct mode is not allowed memory-to-memory)
        w(DMA1 + 0x18, A as u32); // S0PAR
        w(DMA1 + 0x1C, CC as u32); // S0M0AR
        w(DMA1 + 0x14, N as u32); // S0NDTR
        w(S0CR, 0x680); // DIR = 10 (memory-to-memory), PINC, MINC, bytes
        w(S0CR, r(S0CR) | 1); // EN
        let cr = r(S0CR);
        cap(1, cr);
        if cr & 1 == 1 {
            w(DMA1 + 0x18, (A + 0xC) as u32); // S0PAR = A + 0xC while EN = 1
        }
        cap(0, r(DMA1 + 0x18));
        wait(1, S0CR, 1, 0, 100_000_000);
        cap(2, r(DMA1));
        cap(3, r(DMA1 + 0x14));
        let (mut first, mut bad) = (0xFFFF_FFFFu32, 0u32);
        for i in 0..N {
            if read_volatile((CC + i) as *const u8) != read_volatile((A + i) as *const u8) {
                if first == 0xFFFF_FFFF {
                    first = i as u32;
                }
                bad += 1;
            }
        }
        cap(4, first);
        cap(5, bad);
        // The row's refute: C's pattern jumps by 12 bytes, so from the first difference C follows A 12 bytes on.
        let f = first as usize;
        let mut jump = (first != 0xFFFF_FFFF && f + 12 < N) as u32;
        let mut i = f;
        while jump == 1 && i + 12 < N && i < f + 256 {
            if read_volatile((CC + i) as *const u8) != read_volatile((A + i + 12) as *const u8) {
                jump = 0;
            }
            i += 1;
        }
        cap(6, jump);
    }
    #[cfg(any(path = "f2", path = "f3"))]
    faults_recorded();
    #[cfg(path = "f2")]
    flash_word(0x12);
    #[cfg(path = "f3")]
    flash_word(0x32);
    #[cfg(path = "f4")]
    {
        const KEYR2: usize = FLASH + 0x104;
        faults_recorded();
        w(KEYR2, 0x1234_5678); // a first key other than KEY1
        core::arch::asm!("dsb sy", "isb sy");
        w(KEYR2, 0x4567_0123);
        core::arch::asm!("dsb sy", "isb sy");
        w(KEYR2, 0xCDEF_89AB);
        core::arch::asm!("dsb sy", "isb sy");
        cap(5, r(FLASH + 0x10C));
    }
    #[cfg(path = "a1")]
    {
        const ISR: usize = 0x00;
        const CR: usize = 0x08;
        const CFGR: usize = 0x0C;
        const SMPR2: usize = 0x18;
        const PCSEL: usize = 0x1C;
        const SQR1: usize = 0x30;
        const DR: usize = 0x40;
        const CCR: usize = 0x308;
        const ADVREGEN: u32 = 1 << 28;
        const BOOST10: u32 = 2 << 8;
        w(RCC_AHB1ENR, 0x23); // DMA1EN, DMA2EN, ADC12EN, as adc.rs writes it (p455)
        w(RCC_CR, r(RCC_CR) | 1 << 26); // PLL2ON, its reset values
        wait(1, RCC_CR, 1 << 27, 1 << 27, 10_000_000);
        w(ADC1 + CCR, 2 << 18); // CKMODE = 00, PRESC /4
        w(ADC1 + CR, 0); // DEEPPWD = 0
        w(ADC1 + CR, ADVREGEN | BOOST10);
        pause(30_000); // t_ADCVREG_STUP
        w(ADC1 + CR, ADVREGEN | BOOST10 | (1 << 16)); // ADCALLIN
        w(ADC1 + CR, ADVREGEN | BOOST10 | (1 << 16) | (1 << 31)); // ADCAL
        wait(2, ADC1 + CR, 1 << 31, 0, 10_000_000);
        pause(1_000); // a few ADC clock cycles between ADCAL's end and ADEN (from memory: RM0433 asks some, after ADCAL = 0)
        w(ADC1 + ISR, 1); // ADRDY cleared
        w(ADC1 + CR, r(ADC1 + CR) | 1); // ADEN
        wait(3, ADC1 + ISR, 1, 1, 10_000_000);
        w(ADC1 + PCSEL, 1 << 10);
        w(ADC1 + SMPR2, 6); // SMP10 = 110
        w(ADC1 + SQR1, 10 << 6); // L = 0, SQ1 = 10
        w(ADC1 + CFGR, 0);
        w(RCC_CR, r(RCC_CR) & !(1 << 26)); // PLL2ON = 0
        wait(4, RCC_CR, 1 << 27, 0, 10_000_000);
        w(ADC1 + CR, r(ADC1 + CR) | (1 << 2)); // ADSTART
        pause(2_000_000); // 10 ms or more at the 64 MHz HSI
        cap(0, r(ADC1 + ISR));
        cap(1, r(ADC1 + CR));
        cap(3, r(RCC_CR));
        cap(2, r(ADC1 + DR));
    }
    #[cfg(any(path = "sscar", path = "s001", path = "g1", path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper"))]
    {
        use scope::*;
        #[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper"))]
        systick(); // feed's clock
        #[cfg(path = "s001")]
        spi123sel(0b001); // pll2_p_ck, PLL2 never started: the new source off (TVI-WO-1314 item 1)
        #[cfg(path = "g1")]
        {
            route(PA, &[]); // GPIOAEN, read back
            let a = 0x5802_0000;
            w(a + 0x20, (r(a + 0x20) & !(0xF << 20)) | (6 << 20)); // AFRL: PA5 AFSEL = 6
            w(a, (r(a) & !(3 << 10)) | (2 << 10)); // MODER5 = 10
        }
        #[cfg(any(path = "g1", path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper"))]
        pll1_on();
        #[cfg(path = "sosc")]
        {
            w(RCC_CR, r(RCC_CR) | (1 << 18)); // HSEBYP: the ST-LINK's 8 MHz MCO (UM2407 Rev 6 §7.5.1 p26)
            w(RCC_CR, r(RCC_CR) | (1 << 16)); // HSEON
            wait(11, RCC_CR, 1 << 17, 1 << 17, 10_000_000);
            ckpersel(0b10); // per_ck = hse_ck
        }
        #[cfg(any(path = "sosc", path = "sckper"))]
        spi123sel(0b100); // per_ck
        spi1en();
        #[cfg(any(path = "sscar", path = "s001", path = "g1"))]
        {
            spi1_go(2);
            idle(4);
            cap(0, r(SR));
            cap(1, r(SPI1));
            cap(2, r(SPI1 + 0x04));
        }
        #[cfg(any(path = "spll", path = "ssel", path = "sen", path = "sosc", path = "sckper"))]
        {
            spi1_go(0);
            cap(0, feed(12));
            cap(3, r(RCC_CR));
            #[cfg(path = "spll")]
            w(RCC_CR, r(RCC_CR) & !(1 << 24)); // PLL1ON = 0
            #[cfg(path = "ssel")]
            spi123sel(0b001); // pll2_p_ck, PLL2 off
            #[cfg(path = "sen")]
            w(RCC_APB2ENR, r(RCC_APB2ENR) & !(1 << 12)); // SPI1EN = 0
            #[cfg(path = "sosc")]
            w(RCC_CR, r(RCC_CR) & !(1 << 16)); // HSEON = 0
            #[cfg(path = "sckper")]
            ckpersel(0b01); // csi_ker_ck, CSI off
            cap(1, feed(8));
            cap(2, r(SR));
            cap(4, r(RCC_CR));
            cap(5, r(D1CCIPR));
            w(STAGE, 0);
            w(MARK, DONE);
            feed(0);
        }
    }
    #[cfg(any(path = "u3", path = "i2", path = "g3a", path = "g3b", path = "r11a", path = "r11b", path = "r14"))]
    {
        use scope::*;
        #[cfg(path = "u3")]
        {
            let usart1 = 0x4001_1000;
            w(RCC + 0x054, (r(RCC + 0x054) & !(7 << 3)) | (2 << 3)); // USART16SEL = 010
            w(RCC_APB2ENR, r(RCC_APB2ENR) | (1 << 4)); // USART1EN
            let _ = r(RCC_APB2ENR);
            w(usart1 + 0x0C, 0x22C); // BRR
            w(usart1, 0b1001); // CR1 = TE | UE
            w(usart1 + 0x28, 0x55); // TDR
            idle(1);
            cap(0, r(usart1 + 0x1C));
            cap(1, r(usart1));
        }
        #[cfg(path = "i2")]
        {
            let i2c1 = 0x4000_5400;
            w(RCC + 0x054, (r(RCC + 0x054) & !(3 << 12)) | (1 << 12)); // I2C123SEL = 01
            w(RCC + 0x0E8, r(RCC + 0x0E8) | (1 << 21)); // I2C1EN (RCC_APB1LENR)
            let _ = r(RCC + 0x0E8);
            w(i2c1, 0);
            w(i2c1 + 0x10, 0x10C7_123C); // TIMINGR
            w(i2c1, 1); // PE
            w(i2c1 + 0x04, (1 << 16) | (1 << 13) | (0x50 << 1)); // NBYTES = 1, START, SADD = 0x50 (write)
            idle(1);
            cap(0, r(i2c1 + 0x18));
            cap(1, r(i2c1 + 0x04));
        }
        #[cfg(any(path = "g3a", path = "g3b"))]
        {
            w(RCC_CFGR, r(RCC_CFGR) & !((7 << 22) | (0xF << 18))); // MCO1 = 000 (hsi_ck), MCO1PRE = 0000
            #[cfg(path = "g3b")]
            w(RCC_CFGR, r(RCC_CFGR) | (4 << 18)); // MCO1PRE = 0100: /4
            cap(0, r(RCC_CFGR));
        }
        #[cfg(any(path = "r11a", path = "r11b"))]
        {
            w(RCC_PLLCKSELR, 0x0040_8040);
            w(RCC + 0x038, 0x0704_022C); // PLL2DIVR
            #[cfg(path = "r11a")]
            w(RCC + 0x02C, 0x01BF_0FFD); // PLLCFGR: PLL2RGE 11, PLL2VCOSEL 1
            #[cfg(path = "r11b")]
            w(RCC + 0x02C, 0x01BF_0FDD); // PLLCFGR: PLL2RGE 11, PLL2VCOSEL 0
            w(RCC_CR, r(RCC_CR) | (1 << 26)); // PLL2ON
            let mut k = 0;
            while r(RCC_CR) & (1 << 27) == 0 && k < 2 {
                idle(1);
                k += 1;
            }
            cap(0, r(RCC_CR));
        }
        #[cfg(path = "r14")]
        {
            w(RCC_CR, r(RCC_CR) | (1 << 26)); // PLL2ON, PLLCKSELR and PLL2DIVR at reset (DIVM2 = 32; x129, /2)
            wait(12, RCC_CR, 1 << 27, 1 << 27, 10_000_000);
        }
        #[cfg(any(path = "r11a", path = "r11b", path = "r14"))]
        {
            w(RCC_CFGR, (r(RCC_CFGR) & !(0x7F << 25)) | (1 << 29) | (0b1010 << 25)); // MCO2 = 001, MCO2PRE = 1010
            cap(1, r(RCC_CFGR));
        }
        #[cfg(path = "r14")]
        {
            cap(0, r(RCC_PLLCKSELR));
            idle(40);
            w(RCC_PLLCKSELR, (r(RCC_PLLCKSELR) & !(0x3F << 12)) | (16 << 12)); // DIVM2 = 16 with PLL2ON = 1
            cap(1, r(RCC_PLLCKSELR));
            cap(2, r(RCC_CR));
        }
    }
    #[cfg(any(path = "f1", path = "p4", path = "r12", path = "p1", path = "p3", path = "d3"))]
    {
        use soak::*;
        #[cfg(any(path = "f1", path = "p4", path = "r12"))]
        faults_recorded();
        #[cfg(any(path = "p4", path = "r12"))]
        boot();
        #[cfg(path = "f1")]
        {
            let crc = crc32(0x0800_0000, 0x1_0000);
            cap(0, crc);
            w(FLASH, 0); // ACR: LATENCY 0, WRHIGHFREQ 0
            cap(3, r(FLASH));
            sys_pll1(1, 0x8 | 0x40, 0x440, 0x40); // 400 MHz, HPRE /2 (AXI 200 MHz), APBs /2
            cap(4, r(RCC_CFGR));
            let (mut bad, mut n) = (0u32, 0u32);
            while n < 100 {
                if crc32(0x0800_0000, 0x1_0000) != crc {
                    bad += 1;
                }
                n += 1;
                cap(1, bad);
                cap(2, n);
            }
        }
        #[cfg(any(path = "p4", path = "r12"))]
        {
            w(FLASH, 0x24); // ACR: LATENCY 4, WRHIGHFREQ 10
            #[cfg(path = "p4")]
            sys_pll1(1, 0x8 | 0x40, 0x440, 0x40); // 400 MHz, AHB 200, APBs 100
            #[cfg(path = "r12")]
            {
                w(PWR_CR3, 0x2); // LDO; VOS stays at its reset Scale 3
                wait(6, PWR_CSR1, 1 << 13, 1 << 13, 10_000_000);
                sys_pll1(3, 0, 0, 0);
            } // 200 MHz, every prescaler /1: APB1 200 MHz
            let crc = crc32(0x0800_0000, 0x1_0000);
            cap(0, crc);
            systick();
            #[cfg(path = "p4")]
            {
                w(PWR_D3CR, 1 << 14); // VOS = 01: Scale 3, the clocks left
                let (mut crcbad, mut rambad, mut passes, mut k) = (0u32, 0u32, 0u32, 0u32);
                while k < 239 {
                    if crc32(0x0800_0000, 0x1_0000) != crc {
                        crcbad += 1;
                    }
                    let mut i = 0usize;
                    while i < 0x4000 {
                        w(0x2400_0000 + 4 * i, (i as u32).wrapping_mul(0x9E37_79B9) ^ passes);
                        i += 1;
                    }
                    i = 0;
                    while i < 0x4000 {
                        if r(0x2400_0000 + 4 * i) != (i as u32).wrapping_mul(0x9E37_79B9) ^ passes {
                            rambad += 1;
                        }
                        i += 1;
                    }
                    passes += 1;
                    cap(1, crcbad);
                    cap(2, rambad);
                    cap(3, passes);
                    if wrapped() {
                        k += 1; // a pass takes well under a wrap (42 ms at 400 MHz)
                    }
                }
            }
            #[cfg(path = "r12")]
            {
                let u = 0x4000_4800; // USART3
                route(3, &[(8, 7), (9, 7)]); // PD8 USART3_TX, PD9 USART3_RX (DS12117 Rev 10 Table 9 p93)
                w(RCC + 0x0E8, r(RCC + 0x0E8) | (1 << 18)); // USART3EN
                let _ = r(RCC + 0x0E8);
                w(u + 0x0C, 0x6C8); // BRR: 200 MHz / 115200
                w(u, 0b1101); // CR1: UE, RE, TE
                let (mut crcbad, mut echoed, mut passes, mut errs, mut k) = (0u32, 0u32, 0u32, 0u32, 0u32);
                while k < 120 {
                    let mut c = !0u32;
                    let mut off = 0usize;
                    while off < 0x1_0000 {
                        let isr = r(u + 0x1C);
                        errs |= isr & 0xF;
                        if isr & 0xF != 0 {
                            w(u + 0x20, 0xF); // ICR: PE, FE, NE, ORE cleared
                        }
                        if isr & (1 << 5) != 0 {
                            let b = r(u + 0x24);
                            wait(5, u + 0x1C, 1 << 7, 1 << 7, 10_000_000); // TXE
                            w(u + 0x28, b);
                            echoed += 1;
                        }
                        c = crc_step(c, 0x0800_0000 + off, 16); // 16 bytes between polls: well under a byte time (87 us)
                        off += 16;
                        if wrapped() {
                            k += 1;
                        }
                    }
                    if !c != crc {
                        crcbad += 1;
                    }
                    passes += 1;
                    cap(1, crcbad);
                    cap(2, echoed);
                    cap(3, passes);
                    cap(7, errs);
                }
            }
            cap(4, r(RCC_RSR));
        }
        #[cfg(path = "p1")]
        {
            systick();
            cap(3, r(RCC_RSR));
            w(RCC_RSR, 1 << 16);
            w(RCC_RSR, 0);
            let t = now();
            w(PWR_CR3, 0x2); // LDO
            wait(6, PWR_CSR1, 1 << 13, 1 << 13, 10_000_000);
            cap(0, since(t));
            let t = now();
            w(PWR_D3CR, 3 << 14); // VOS = 11: Scale 1
            let first = r(PWR_D3CR);
            wait(7, PWR_D3CR, 1 << 13, 1 << 13, 10_000_000);
            cap(1, since(t));
            cap(2, first);
        }
        #[cfg(path = "p3")]
        {
            systick();
            let (mut most, mut least, mut out, mut still) = (0u32, u32::MAX, 0u32, 0u32);
            let mut i = 0;
            while i < 10 {
                w(PWR_CR3, r(PWR_CR3) & !(1 << 24)); // USB33DEN = 0
                pause(20_000);
                if r(PWR_CR3) & (1 << 26) != 0 {
                    still += 1;
                }
                let t = now();
                w(PWR_CR3, r(PWR_CR3) | (1 << 24)); // USB33DEN
                let mut n = 0u32;
                while r(PWR_CR3) & (1 << 26) == 0 && n < 1_000_000 {
                    n += 1;
                }
                let d = since(t);
                if n >= 1_000_000 {
                    out += 1;
                }
                if i == 0 {
                    cap(4, d);
                }
                most = most.max(d);
                least = least.min(d);
                i += 1;
            }
            cap(0, most);
            cap(1, least);
            cap(2, out);
            cap(3, still);
            cap(5, r(PWR_CR3));
        }
        #[cfg(path = "d3")]
        {
            let u = 0x4000_4800; // USART3
            let s0 = DMA1 + 0x10; // stream 0
            route(3, &[(8, 7)]); // PD8 USART3_TX
            w(RCC + 0x0E8, r(RCC + 0x0E8) | (1 << 18)); // USART3EN
            let _ = r(RCC + 0x0E8);
            w(u + 0x0C, 0x22C); // BRR: 64 MHz / 115200
            w(u + 0x08, 1 << 7); // CR3: DMAT
            w(u, 0b1001); // CR1: UE, TE
            // The control: one byte by the CPU ('0'), so that the host's silence after it is the DMA's, not a dead port.
            wait(13, u + 0x1C, 1 << 7, 1 << 7, 10_000_000); // TXE
            w(u + 0x28, 0x30);
            wait(14, u + 0x1C, 1 << 6, 1 << 6, 10_000_000); // TC
            w(0x2400_0000, 0x3433_3231); // the four bytes, 0x31-0x34, in AXI SRAM
            w(RCC_AHB1ENR, r(RCC_AHB1ENR) | 1); // DMA1EN
            let _ = r(RCC_AHB1ENR);
            w(0x4002_0800, 0); // DMAMUX1_C0CR: DMAREQ_ID = 0
            w(s0 + 0x08, (u + 0x28) as u32); // PAR = USART3_TDR
            w(s0 + 0x0C, 0x2400_0000); // M0AR
            w(s0 + 0x04, 4); // NDTR
            w(s0, (1 << 10) | (1 << 6)); // CR: MINC, DIR = 01 (memory to peripheral), bytes
            w(s0, r(s0) | 1); // EN
            pause(3_000_000);
            cap(0, r(s0 + 0x04));
            cap(1, r(DMA1));
            cap(2, r(s0));
        }
    }
    #[cfg(path = "p2a")]
    {
        cap(0, r(PWR_CR3));
        cap(1, r(RCC_RSR));
        w(RCC_RSR, 1 << 16);
        w(RCC_RSR, 0);
        w(PWR_CR3, 0x02);
        wait(1, PWR_CSR1, 1 << 13, 1 << 13, 10_000_000);
        w(PWR_CR3, 0x06);
        pause(100_000);
        cap(2, r(PWR_CR3));
        cap(3, r(PWR_CSR1));
    }
    #[cfg(path = "p2r")]
    {
        cap(0, r(PWR_CR3));
        cap(1, r(RCC_RSR));
        w(RCC_RSR, 1 << 16); // RMVF set, then reset by software (p451): the next boot's flags are its own
        w(RCC_RSR, 0);
        cap(4, r(C + 16) + 1);
        w(PWR_CR3, 0x06);
        pause(100_000);
        cap(2, r(PWR_CR3));
        cap(3, r(PWR_CSR1));
    }
    #[cfg(any(path = "p5", path = "p6"))]
    {
        cap(5, r(RCC_RSR)); // this boot's reset flags, then cleared (RMVF set and reset, p451): PORRSTF proves a power-on
        w(RCC_RSR, 1 << 16);
        w(RCC_RSR, 0);
        cap(0, r(PWR_CR3));
        w(PWR_CR3, 0x03);
        pause(100_000);
        cap(1, r(PWR_CR3));
        cap(2, r(PWR_CSR1));
        w(PWR_CR3, 0x02);
        pause(100_000);
        cap(3, r(PWR_CR3));
        cap(4, r(PWR_CSR1));
        #[cfg(path = "p6")]
        {
            w(PWR_CR3, 0x0100_0002); // USB33DEN: an upper-byte bit, ignored with the rest by a lock (p308)
            pause(100_000);
            cap(6, r(PWR_CR3));
        }
    }
    w(STAGE, 0);
    w(MARK, DONE);
    loop {
        core::hint::spin_loop();
    }
}

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! {
    loop {}
}
