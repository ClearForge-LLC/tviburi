# tests/1309/pins.sh — sourced. TVI-WO-1309 S4a (F2; ruled 2026-12-03T20:53Z): a monitor plant that starts a bus routes its
# signals first, as the planted firmware does (firmware/pins.rs: the same pins, the same order). Each step is a read-modify-write
# from the monitor's Python, so a plant that routes two buses on one port keeps both: RCC_AHB4ENR.GPIOxEN (p461) and its read-back,
# then per pin its AFSEL (AFRL/AFRH, p545-546) and MODER = 10 (p541). Monitor lines take no virtual time.
#   mapfile -t pins < <(pin_lines spi1)    then    run_case ... "${pins[@]}" <the start>
pin_lines() { # pin_lines <bus>...: the monitor lines that route each bus's signals (firmware/pins.rs's table)
  local b
  for b in "$@"; do
    case $b in
      spi1) _pin_route 0 5:5 6:5 7:5 ;;             # SPI1_SCK, MISO, MOSI: PA5-PA7 AF5 (DS12117 Rev 10 Table 9 p89)
      usart1) _pin_route 0 9:7 10:7 ;;              # USART1_TX, RX: PA9, PA10 AF7 (p89)
      usart1tx) _pin_route 0 9:7 ;;                 # USART1_TX alone (TVI-WO-1309 S4b: usart pinsre)
      usart2) _pin_route 0 2:7 3:7 ;;               # USART2_TX, RX: PA2, PA3 AF7 (p89)
      usart6) _pin_route 2 6:7 7:7 ;;               # USART6_TX, RX: PC6, PC7 AF7 (p92)
      i2c1) _pin_route 1 6:4 7:4 ;;                 # I2C1_SCL, SDA: PB6, PB7 AF4 (p90)
      *) echo "pin_lines: no pins for $b" >&2; return 2 ;;
    esac
  done
}

_pin_route() { # _pin_route <port index, 0 = A> <pin:af>...
  local k=$1 p n af r s; shift
  local base=$((0x58020000 + 0x400 * k))
  _pin_rmw 0x580244E0 $((~(1 << k) & 0xFFFFFFFF)) $((1 << k))
  echo 'python "r = self.Machine.SystemBus.ReadDoubleWord(0x580244E0)"'   # the enable read back (p372 b)), printing nothing
  for p in "$@"; do
    n=${p%%:*} af=${p##*:}
    r=$((base + 0x20 + 4 * (n / 8))) s=$((4 * (n % 8)))
    _pin_rmw "$(printf '0x%08X' $r)" $((~(0xF << s) & 0xFFFFFFFF)) $((af << s))
    _pin_rmw "$(printf '0x%08X' $base)" $((~(3 << 2 * n) & 0xFFFFFFFF)) $((2 << 2 * n))
  done
}

_pin_rmw() { # _pin_rmw <address> <keep mask> <bits>: one read-modify-write of a 32-bit register from the monitor
  printf 'python "b = self.Machine.SystemBus; b.WriteDoubleWord(%s, b.ReadDoubleWord(%s) & 0x%08X | 0x%08X)"\n' "$1" "$1" "$2" "$3"
}
