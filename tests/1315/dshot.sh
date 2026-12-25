#!/usr/bin/env bash
# tests/1315/dshot.sh [SRC] — TVI-WO-1315's acceptance cases: a timer raises its update DMA request, and DMA moves data only on it
# (DShot's DMAR burst), run on the host as tests/1311/enable.sh is: each case one container in the pinned tools image (tests/spike.sh's
# IMAGE), no network, the source read-only. SRC defaults to a `git archive HEAD` export. tests/spike.sh runs each case as dshot-<case>
# in its acceptance group.
#   TVIBURI_TESTS="burst ..."  run only these cases.
#   TVIBURI_CI=1               plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run.
# Exit 0 only if every selected case passed. The board as it is, with the consumer's request lines (`UpdateDmaRequest ->
# dmamux1@15` and `@51`, as the consumer's platform declares them) on the guards. Pages: RM0433 Rev 9 §15.3.4 p641 (a request is
# held until the DMA's access acknowledges it), §15.3.8 p644, §38.3.28 p1585-1586 (DMA burst mode), §38.4.21-22 p1615-1616.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
CASES="burst"
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/dshot.XXXXXX")

if [ "${TVIBURI_CI:-}" = 1 ]; then
  container() { podman run --rm --network none "$@"; }
else
  [ -x "$HOME/bin/capped-run" ] || { echo "no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }
fi

if [ $# -ge 1 ]; then
  src=$(cd "$1" && pwd)
else
  src=$work/src
  mkdir "$src"
  git -C "$here" archive HEAD | tar -x -C "$src"
fi

fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# The board, with the timers' update requests on DMAMUX1's inputs 15 and 51 (Table 124 p697), as the consumer wires them.
wires='$a\
tviburiTimer1:\
    UpdateDmaRequest -> tviburiDmamux1@15\
tviburiTimer8:\
    UpdateDmaRequest -> tviburiDmamux1@51'

run_case() { # run_case <name> <monitor lines...>
  local name=$1; shift
  mkdir -p "$work/$name"
  sed -e 's#^using "\./#using "/repo/model/#' -e "$wires" "$src/model/tviburi-nucleo-h753zi.repl" > "$work/$name/platform.repl"
  { sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
    echo "include @/repo/tests/1309/supply.resc"; printf '%s\n' "$@"; echo 'echo "TVIBURI-END"'; echo "quit"; } > "$work/$name/run.resc"
  rc=0
  container -v "$src:/repo:ro,Z" -v "$work/$name:/out:Z" "$IMAGE" bash -c '
    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
    /repo/scripts/renode-held 120 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
    echo "renode-exit=$?"
    /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards)
  ' </dev/null >"$work/$name.stdout" 2>&1 || rc=$?
  echo "--- $name: exit $rc"; grep -E '^(CHECK|PROBLEM)' "$work/$name.stdout" || true
}

readout() { "$src/scripts/monitor-output" "$work/$1/renode.out" | grep -A1 -x "R-$2" | tail -n1; }
is() { local v; v=$(readout "$1" "$2"); [ -n "$v" ] && [ $((v)) = $(($3)) ]; }   # is <name> <label> <value>
passed() { [ "$rc" = 0 ] && grep -qx 'CHECK PASS' "$work/$1.stdout" && "$src/scripts/monitor-output" "$work/$1/renode.out" | grep -qx TVIBURI-END; }
w() { echo "sysbus WriteDoubleWord $1 $2"; }
r() { echo "echo \"R-$1\""; echo "sysbus ReadDoubleWord $2"; }

# DMA2 stream 3 (DMAMUX1 channel 11) and TIM1, at RM0433 Rev 9's addresses (Table 8 p134-135; DMA §15.5.11 Table 117 p668; TIM1
# §38.4.32 Table 338 p1628).
S3CR=0x40020458 S3NDTR=0x4002045C S3PAR=0x40020460 S3M0AR=0x40020464 S3FCR=0x4002046C DMA2LISR=0x40020400 C11CR=0x4002082C
TIM1=0x40010000
clocks=("$(w 0x580244F0 0x3)" "$(w 0x580244D8 0x3)")   # TIM1EN, TIM8EN (p470); DMA1EN, DMA2EN (p450)
buffer=("$(w 0x24000000 0x11)" "$(w 0x24000004 0x12)" "$(w 0x24000008 0x13)" "$(w 0x2400000C 0x14)"
        "$(w 0x24000010 0x21)" "$(w 0x24000014 0x22)" "$(w 0x24000018 0x23)" "$(w 0x2400001C 0x24)")
# TIM1 at PSC 0, ARR 99, DBA = CCR1 (13), DBL = 3 (four transfers), UDE, counting: its request is held from its first update.
timer=("$(w $((TIM1 + 0x28)) 0)" "$(w $((TIM1 + 0x2C)) 99)" "$(w $((TIM1 + 0x48)) 0x30D)" "$(w $((TIM1 + 0x0C)) 0x100)" "$(w $TIM1 0x1)")
# The stream as ArduPilot's send_pulses_DMAR sets it: request 15, PAR = TIM1_DMAR, FIFO with FTH full, word to word, MINC, M2P.
stream=("$(w $C11CR 15)" "$(w $S3PAR 0x4001004C)" "$(w $S3M0AR 0x24000000)" "$(w $S3NDTR 8)" "$(w $S3FCR 0x7)")
ccrs() { r "$1-CCR1" $((TIM1 + 0x34)); r "$1-CCR2" $((TIM1 + 0x38)); r "$1-CCR3" $((TIM1 + 0x3C)); r "$1-CCR4" $((TIM1 + 0x40)); r "$1-NDTR" $S3NDTR; }

for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
    burst)
      # The request is held from the timer's first update event (p641), so the stream's EN serves one burst at once; the next update
      # event serves the second, which takes NDT to 0: TCIF3 (LISR bit 27, p659) and EN cleared (p654).
      run_case burst "${clocks[@]}" "${buffer[@]}" "${timer[@]}" 'emulation RunFor "0.00001"' "${stream[@]}" "$(w $S3CR 0x5441)" \
        "$(ccrs EN)" 'emulation RunFor "0.00001"' "$(ccrs NEXT)" "$(r CR $S3CR)" "$(r LISR $DMA2LISR)"
      check "burst: a held TIM1_UP is served at EN, one DBL + 1 burst into CCR1-CCR4 from DBA (p641, p1585-1586, p1616)" \
        'passed burst && is burst EN-CCR1 0x11 && is burst EN-CCR2 0x12 && is burst EN-CCR3 0x13 && is burst EN-CCR4 0x14 && is burst EN-NDTR 4'
      check "burst: the next update event serves the next burst, NDT reaches 0, TCIF3 is set and EN cleared (p654, p659)" \
        'passed burst && is burst NEXT-CCR1 0x21 && is burst NEXT-CCR4 0x24 && is burst NEXT-NDTR 0 && [ $(( $(readout burst CR) & 1 )) = 0 ] && [ $(( $(readout burst LISR) >> 27 & 1 )) = 1 ]' ;;
    *) echo "unknown case $t" >&2; exit 2 ;;
  esac
done
[ "$fails" -eq 0 ]
