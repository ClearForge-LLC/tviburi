# tests/1301/live-items.sh — sourced. TVI-WO-1300d F11: the live items (tools/tviburi-check --expect's lines) a full restatement
# leaves on each guard. live_items PWR INSTANCE...: PWR is the PWR guard's presence on the platform ("guard", or "none" on our
# board, which has none: TVI-WO-1309); the timers look for nothing and get no line.
live_items() {
  local pwr=$1 g; shift
  for g in "$@"; do
    case $g in
      spi1|spi2) echo "$g rcc=held" ;; rcc) echo "$g pwr=$pwr" ;; gpioPort?) echo "$g package=LQFP144" ;; timer1|timer8) ;;
      dma1|dma2) echo "$g dmamux=guard other=guard" ;; flashController) echo "$g pwr=$pwr rcc=guard" ;; pwr) echo "$g rcc=guard revision=V" ;;
      usart?|uart?|i2c1|i2c2) echo "$g rcc=held kernel=query" ;; i2c3) echo "$g rcc=held kernel=none" ;;
      adcM1S2|adc3) echo "$g rcc=held dma=guard revision=V" ;; dmamux1) echo "$g rcc=guard dma1=guard dma2=guard" ;;
      *) echo "live_items: no expected items for $g" >&2; return 1 ;;
    esac
  done
}
