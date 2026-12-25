#!/usr/bin/env bash
# spike/1311/sweep.sh — TVI-WO-1311 (2): every gated instance, its bus clock off from reset: a write of its reset value (changes
# nothing: no record), a read (dropped, 0: no record; SPI1 refuses as on main), a write that changes the register (one
# TVI-<CLASS>-ENABLE predicted-fault). Addresses: RM0433 Rev 9 Table 8 p129-133. Runs control.sh plain with this body.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
b=$(mktemp "${TVIBURI_SCRATCH:-/scratch/forge/tvi-1311}/sweep-body.XXXXXX")
row() { echo "sysbus WriteDoubleWord $(($1 + $2)) $3"; echo "sysbus ReadDoubleWord $(($1 + $2))"; echo "sysbus WriteDoubleWord $(($1 + $2)) $4"; }
{ for n in 0 1 2 3 4 5 6 7 8 9 10; do row $((0x58020000 + 0x400 * n)) 0x04 0 1; done            # GPIOA-K OTYPER
  for a in 0x40010000 0x40010400; do row $a 0x2C 0xFFFF 0x1234; done                              # TIM1, TIM8 ARR
  for a in 0x40020000 0x40020400; do row $a 0x18 0 0x40013020; done                               # DMA1, DMA2 S0PAR
  row 0x40020800 0x00 0 0x25                                                                      # DMAMUX1 C0CR
  for a in 0x40011000 0x40004400 0x40004800 0x40004C00 0x40005000 0x40011400 0x40007800 0x40007C00; do
    row $a 0x0C 0 0x683; done                                                                     # USART1-3, UART4-5, USART6, UART7-8 BRR
  for a in 0x40005400 0x40005800 0x40005C00; do row $a 0x10 0 0x10707DBC; done                    # I2C1-3 TIMINGR
  for a in 0x40022000 0x58026000; do row $a 0x30 0 0x40; done                                     # ADC1 (ADC12), ADC3 SQR1
  row 0x40013000 0x08 0x00070007 0x00070003                                                       # SPI1 CFG1
} > "$b"
BODY=$b exec "$here/spike/1311/control.sh" plain
