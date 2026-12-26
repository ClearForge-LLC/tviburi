#!/usr/bin/env bash
# spike/1315/probe.sh [SRC]: TVI-WO-1315 step 0's monitor probes, one container each, run as tests/1311/enable.sh runs its cases
# (its run_case, copied): the board from reset with the supply first (tests/1309/supply.resc), enforcing.
#   tfreq   P7 (TIMPRE): timer1 (sysbus.timer1)'s Frequency at reset; after RCC_D2CFGR.D2PPRE2 = /4; after RCC_CFGR.TIMPRE = 1.
#           Silicon (Table 57, §8.7.7 p392; HSI 64 MHz sys_ck, HPRE /1): 64 MHz, then 32 MHz (APB2 /4, TIMPRE 0: x2), then 64 MHz.
#   m2m     P4: DMA1 stream 0 memory-to-memory, four words SRAM to SRAM (CR 0x5681: words, PINC, MINC, DIR = 10, EN); then CR,
#           NDTR, LISR and the destination read back.
#   m2mfix  P4 (F10): the same with MINC = 0 (CR 0x5281): which source word each destination word holds.
#   m2mfill F10: PINC = 0, MINC = 1 (CR 0x5481): a fixed source into four destination words.
#   m2mone  F10: PINC = 0, MINC = 0 (CR 0x5081): a fixed source into one destination word.
# Exit 0 when every case ran (rc 0 or 3); the readings are printed, never judged.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tvi-1315/probe}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/probe.XXXXXX")
container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }
if [ $# -ge 1 ]; then src=$(cd "$1" && pwd); else src=$work/src; mkdir "$src"; git -C "$here" archive HEAD | tar -x -C "$src"; fi

run_case() { # run_case <name> <monitor lines...>
  local name=$1; shift
  mkdir -p "$work/$name"
  { cat "$src/scripts/prelude.resc"; echo "include @/repo/tests/1309/supply.resc"; printf '%s\n' "$@"; echo 'echo "TVIBURI-END"'; echo "quit"; } > "$work/$name/run.resc"
  rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards)
  ' </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "=== $name: exit $rc"
  grep -E '^(CHECK|PROBLEM|REFUSAL)' "$work/$name.stdout" | cut -c1-400 || true
  "$src/scripts/monitor-output" "$work/$name/renode.out" | grep -A1 -E '^R-' | grep -v '^--$' | paste - - || true
}
w() { echo "sysbus WriteDoubleWord $1 $2"; }
r() { echo "echo \"R-$1\""; echo "sysbus ReadDoubleWord $2"; }
f() { echo "echo \"R-$1\""; echo "sysbus.timer1 Frequency"; }

src_words() { w 0x24000000 0x11111111; w 0x24000004 0x22222222; w 0x24000008 0x33333333; w 0x2400000C 0x44444444; }
dst() { r D0 0x24000100; r D1 0x24000104; r D2 0x24000108; r D3 0x2400010C; }
m2m() { # m2m <name> <cr>
  run_case "$1" "$(w 0x580244D8 0x3)" "$(src_words)" "$(w 0x40020018 0x24000000)" "$(w 0x4002001C 0x24000100)" "$(w 0x40020014 4)" \
    "$(w 0x40020010 "$2")" "$(r CR 0x40020010)" "$(r NDTR 0x40020014)" "$(r LISR 0x40020000)" "$(dst)"
}

for t in ${PROBES:-tfreq m2m m2mfix}; do
  case $t in
    tfreq) run_case tfreq "$(f F-reset)" "$(r D2CFGR 0x5802441C)" "$(w 0x5802441C 0x00000500)" "$(f F-ppre2-4)" \
             "$(w 0x58024410 0x00008000)" "$(r CFGR 0x58024410)" "$(f F-timpre)" ;;
    m2m) m2m m2m 0x5681 ;;
    m2mfix) m2m m2mfix 0x5281 ;;
    m2mfill) m2m m2mfill 0x5481 ;;
    m2mone) m2m m2mone 0x5081 ;;
  esac
done
echo "outputs: $work"
