#!/bin/bash
# TVI-WO-1317 (b), inside the pinned tools image: the guest's own TIM1 sequence before its first DShot frame (acc-570's
# log, virtual 5.898089-5.900179 s), replayed by monitor writes, with PSC = 0xC7 (the refused word dropped) or 0x29 (taken);
# refused words (DIER.UDE, DCR) are left out as the guard drops them. Then the CPU runs a loop for RunFor virtual seconds.
# Prints, per case: the wall of a short and a long run (Renode's start-up cancels in the difference) and the instructions.
# Usage: run.sh DIR (DIR holds bare.repl; output in DIR/out)
set -u
D=$1; O=$D/out; mkdir -p $O
seq_for() { # PSC value
  printf 'sysbus WriteDoubleWord 0x4001%04X 0x%X; ' 0x0 0 0xC 0 0x10 0 0x44 0 0x18 0x6868 0x1C 0x6868 0x28 0xC7 0x2C 0x9C3 \
    0x4 0 0x20 0x1111 0x14 1 0x10 0 0xC 0 0x44 0x8000 0x0 0x85 0x2C 0x9C3 0x0 0 0xC 0 0x10 0 0x44 0 0x18 0x6868 0x1C 0x6868 \
    0x28 $1 0x2C 7 0x4 0 0x20 0x1111 0x14 1 0x10 0 0xC 0 0x44 0x8000 0x0 0x85 0x34 0 0x38 0 0x3C 0 0x40 0
}
prog() { # loop: wfi (wfi; b .-2) or busy (b .)
  case $1 in wfi) echo 'sysbus WriteDoubleWord 0x100 0xE7FDBF30;';; busy) echo 'sysbus WriteDoubleWord 0x100 0xE7FEE7FE;';; esac
}
one() { # tag psc loop runfor
  local cmd="mach create; machine LoadPlatformDescription @$D/bare.repl; emulation SetGlobalQuantum \"0.000100000\";"
  cmd="$cmd sysbus WriteDoubleWord 0x0 0x8000; sysbus WriteDoubleWord 0x4 0x101; $(prog $3) cpu VectorTableOffset 0;"
  [ "$2" = off ] || cmd="$cmd $(seq_for $2)"
  cmd="$cmd cpu PC 0x100; emulation RunFor \"$4\"; cpu ExecutedInstructions; quit"
  local a=$(date +%s.%N)
  # Renode's stdin held open on a fifo, as the kit does; the holder is killed after Renode exits. (A `( ...; sleep ) | renode`
  # pipeline waits for the sleep after Renode quits: on 12-26 that held the suite lock 8.5 hours.)
  local f=$O/stdin.fifo; rm -f $f; mkfifo $f
  ( printf 'quit\n'; exec sleep 100000 ) > $f &
  local sp=$!
  timeout 900 env -i HOME=$O TMPDIR=$O DOTNET_EnableDiagnostics=0 /usr/local/bin/renode --disable-gui --console --plain -e "$cmd" < $f > $O/$1-$4.txt 2>&1
  kill $sp 2>/dev/null; rm -f $f
  local b=$(date +%s.%N)
  awk -v a=$a -v b=$b 'BEGIN{printf "%.2f", b-a}'
}
echo "case psc loop wall_short wall_long d_wall_per_0.01vs instructions_long"
for c in "c7-wfi 0xC7 wfi" "29-wfi 0x29 wfi" "off-wfi off wfi" "c7-busy 0xC7 busy" "29-busy 0x29 busy" "off-busy off busy"; do
  set -- $c
  s=$(one $1 $2 $3 0.001); l=$(one $1 $2 $3 0.011)
  ins=$(grep -o '^0x[0-9A-Fa-f]*\|^[0-9][0-9]*$' $O/$1-0.011.txt | tail -1)
  echo "$1 $2 $3 $s $l $(awk -v s=$s -v l=$l 'BEGIN{printf "%.2f", l-s}') ${ins:-?}"
done
