#!/usr/bin/env bash
# tests/1301/ci-enforcing.sh TARBALL HASH — TVI-WO-1300d F8 (the 2026-11-30 audit; ruled 2026-12-01T05:16Z Q6): ArduPilot booted
# from a built release tarball alone, every guard enforcing, judged by tools/tviburi-check with --expect (F11). Twice: Sentinel-02's
# HSI fixture (tests/1301/fixtures/aet-1c32c8ea-ardupilot, ELF a799dfb6…) and Sentinel-03's HSE fixture
# (tests/1301/fixtures/aet-14357f4a-sentinel-03, ELF fc09d3d6…), each ELF built from its fixture's hwdef in Aethelgard's pinned
# ArduPilot image and held to its hash. This replaces the budget job's GPIO-only would-refuse grep as the claim behind "ArduPilot
# boots guarded with no record".
# From the tarball alone: `ci/release.sh consumer` (tviburi-release verify, the one verifier; TVI-WO-1312 F25) binds it to HASH
# and to the image's Renode assemblies and stock files first; the overlay and the ten
# restatements the boot loads are the tarball's members, never this checkout's model/. The harness is this checkout's
# tests/1301/replay-1301.sh, ACCEPT_MODE=enforcing.
# Its self-test (a planted refusal in three guards, not GPIO alone): the HSI boot again with three monitor writes each
# guard refuses, RCC_CFGR.MCO1 = 101 (reserved), a DMA1 stream's FCR.FEIE = 1 and PA5 on a blank AF, before the
# ELF loads; the check must REFUSE, naming all three. Exit 0 only if both boots PASS and the plant REFUSES as planted.
# TVI-WO-1309 S5 (ruled 2026-12-06T04:17Z item 4): each of the two boots is also held to its acknowledged fields' count per
# instance, tests/1301/acknowledged.tsv's, through --expect (each end record's `acknowledged=<n>`), and prints every acknowledged
# field. The plant boot is not: its refusal stops the run early.
# In CI (TVIBURI_CI=1) containers run bare; elsewhere under capped-run.
set -euo pipefail
tar=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") hash=$2
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
AP_IMAGE=$(sed -n 's/^AP_IMAGE=//p' "$here/tests/1301/ci-memory.sh")
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/enforcing.XXXXXX")
if [ "${TVIBURI_CI:-}" = 1 ]; then
  . "$here/tests/ci/container.sh"   # container(): the one CI definition (TVI-WO-1320)
else
  [ -x "$HOME/bin/capped-run" ] || { echo "no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none --cpus 6 -e CARGO_BUILD_JOBS=6 -e RUST_TEST_THREADS=6 "$@"; }   # Furnace's six
fi
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# The release, from the tarball alone: bound to HASH and to the image's Renode, then laid out as the replay reads a tree.
"$here/ci/release.sh" consumer "$tar" "$hash" image >"$work/verify.txt" 2>&1 \
  || { cat "$work/verify.txt"; echo "FAIL the tarball does not bind to $hash"; exit 1; }
tail -n 1 "$work/verify.txt"
mkdir -p "$work/tree/model" "$work/release"
tar -xf "$tar" -C "$work/release"
mv "$work/release"/stm32h7-*-restate.repl "$work/tree/model/"
cp -r "$here/tools" "$work/tree/"   # tviburi-check, built in the image from this checkout

# The live set a full restatement leaves on each guard (F11; the replay restates pwr too).
. "$here/tests/1301/live-items.sh"

boot() { # boot NAME FIXTURE BOARD ELF_SHA [env...]: build the ELF, replay the capture enforcing, judge it
  local name=$1 fix=$here/tests/1301/fixtures/$2 board=$3 want=$4; shift 4
  local o=$work/$name; mkdir -p "$o/elf" "$o/cap/2"
  # One build script for both ELFs: the HSI fixture's (the HSE fixture's SOURCE.md says why).
  container -v "$here/tests/1301/fixtures/aet-1c32c8ea-ardupilot/container:/container:ro" -v "$fix/boards:/boards:ro" -v "$o/elf:/out" "$AP_IMAGE" \
    bash /container/ardupilot-build.sh boards "$board" >"$o/elf.log" 2>&1 || { tail -5 "$o/elf.log"; echo "FAIL $name: the ArduPilot build"; return 1; }
  local got; got=$(sha256sum "$o/elf/$board/arducopter.elf" | cut -c1-64)
  [ "$got" = "$want" ] || { echo "FAIL $name: the ELF built is $got, not $want"; return 1; }
  cp -r "$fix/argv.bin" "$fix/varlib" "$o/cap/2/"
  local tool; tool=$(echo "$o"/cap/2/varlib/*/tool); mkdir -p "$tool/.config"; cp "$o/elf/$board/arducopter.elf" "$tool/firmware.elf"
  container -e ACCEPT_MODE=enforcing "$@" -v "$o/cap:/cap:ro" -v "$work/tree:/repo:ro" -v "$here/tests/1301:/h:ro" \
    -v "$work/release:/tmp/release:ro" -v "$o:/out" "$IMAGE" bash /h/replay-1301.sh 2 accept >"$o/replay.txt" 2>&1 || true
  # The instances this boot restated: the MANIFEST's restate and retype lines, a retype only where the platform declares it.
  local inst=""; while read -r kind cls i; do
    if [ "$kind" = retype ] && ! grep -q "^$i: Tviburi\." "$o/2-accept.platform-booted.repl"; then continue; fi
    inst="$inst $i"; done < <(awk '$1 == "restate" || $1 == "retype" {print $1, $2, $3}' "$work/release/MANIFEST")
  live_items $inst >"$o/live.txt"
  if [ -n "${ack:-}" ]; then   # this boot's acknowledged count for every instance, appended to its live items (S5)
    local i n counts=""
    for i in $inst; do
      n=$(awk -F'\t' -v b="$ack" -v i="$i" '$1 == b && $2 == i {print $3}' "$here/tests/1301/acknowledged.tsv")
      [ -n "$n" ] || { echo "FAIL $name: tests/1301/acknowledged.tsv holds no count for $i"; return 1; }
      counts="$counts$i $n"$'\n'
    done
    printf '%s' "$counts" | awk 'NR == FNR {l[$1] = $0; next} {print ($1 in l ? l[$1] : $1) " acknowledged=" $2}' "$o/live.txt" - >"$o/expect.txt"
  else
    cp "$o/live.txt" "$o/expect.txt"
  fi
  # TVI-WO-1312 F25: each instance is also held to its guard class, the MANIFEST's `class` line for its stock type
  # (`guard=<Class>`, the witness's `guard`), so a run whose peripheral loaded another guard fails by name.
  echo "$inst" >"$o/inst.txt"
  awk -v inst="$inst" 'BEGIN {n = split(inst, a, " "); for (k = 1; k <= n; k++) want[a[k]] = 1}
    NR == FNR {if ($1 == "class") {c = $3; sub(/^Tviburi\./, "", c); g[$2] = c}; next}
    ($1 == "restate" || $1 == "retype") && ($3 in want) {print $3, "guard=" g[$2]}' "$work/release/MANIFEST" "$work/release/MANIFEST" >"$o/guards.txt"
  awk 'NR == FNR {gd[$1] = $2; next} {print ($1 in gd ? $0 " " gd[$1] : $0); seen[$1] = 1}
    END {for (i in gd) if (!(i in seen)) print i, gd[i]}' "$o/guards.txt" "$o/expect.txt" >"$o/expect.g" && mv "$o/expect.g" "$o/expect.txt"
  container -v "$work/tree:/repo:ro" -v "$o:/out" "$IMAGE" sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target &&
    /out/target/debug/tviburi-check --expect /out/expect.txt "$1" /out/2-accept.console.txt $2' _ "$hash" "$inst" >"$o/check.txt" 2>&1 || true
  echo "$name: $(grep -E '^CHECK' "$o/check.txt") ($(echo $inst | wc -w) instances; $(grep -c '^PROBLEM' "$o/check.txt") problems)"
  if [ -n "${ack:-}" ]; then
    echo "$name: $(grep -c '^ACKNOWLEDGED ' "$o/check.txt") acknowledged fields:"
    sed -n 's/^ACKNOWLEDGED .*"peripheral":"\([^"]*\)".*"field":"\([^"]*\)","value":"\([^"]*\)".*/  \1 \2 = \3/p' "$o/check.txt"
  fi
}

# TVI-WO-1309 (ruled 2026-12-07T01:07Z): the budget's pin, DOTNET_gcConcurrent=0, never reaches an enforcing boot. Planted in
# this job's own environment, it must not be forwarded: each boot's Renode reports the consumer's GC (concurrent) and no variable.
export DOTNET_gcConcurrent=0
hsi=(-e ACCEPT_EXTERNAL="PB6:up PB7:up")
hse=(-e ACCEPT_ADC_LEVELS="adcM1S2:10:1.40" -e ACCEPT_RETYPE=drop)
ack=hsi boot hsi aet-1c32c8ea-ardupilot sentinel-02 a799dfb6633537e74a8c3b7d8b6a464f185c255e377a612b7f9fcf8378dab1ef "${hsi[@]}"
check "hsi: Sentinel-02's HSI ELF, from the tarball, every guard enforcing, passes tviburi-check --expect" "grep -qx 'CHECK PASS' '$work/hsi/check.txt'"
# TVI-WO-1312 F25: the guard classes the expect file names, each from the MANIFEST; then the same run judged against one wrong
# class (rcc's, as GPIO's) fails, naming it. No boot: tviburi-check again on the HSI console.
sed 's/^rcc \(.*\)guard=GuardedSTM32H7_RCC/rcc \1guard=GuardedSTM32_GPIOPort/' "$work/hsi/expect.txt" >"$work/hsi/expect-wrong.txt"
container -v "$work/hsi:/out" "$IMAGE" sh -c '/out/target/debug/tviburi-check --expect /out/expect-wrong.txt "$1" /out/2-accept.console.txt $2' \
  _ "$hash" "$(cat "$work/hsi/inst.txt")" >"$work/hsi/check-wrong.txt" 2>&1 || true
check "guards: every instance the hsi boot restated is held to its guard class, rcc's GuardedSTM32H7_RCC, gpioPortA's GuardedSTM32_GPIOPort" \
  "[ \$(grep -c ' guard=Guarded' '$work/hsi/expect.txt') -eq \$(wc -w <'$work/hsi/inst.txt') ] && grep -q '^rcc .*guard=GuardedSTM32H7_RCC\$' '$work/hsi/expect.txt' \
   && grep -q '^gpioPortA .*guard=GuardedSTM32_GPIOPort\$' '$work/hsi/expect.txt'"
check "wrong-guard: the HSI run judged against rcc as GuardedSTM32_GPIOPort FAILS, naming it" \
  "grep -qx 'CHECK FAIL' '$work/hsi/check-wrong.txt' && grep -q 'rcc: expected guard=GuardedSTM32_GPIOPort, but its witness.s guard is GuardedSTM32H7_RCC' '$work/hsi/check-wrong.txt'"
ack=hse boot hse aet-14357f4a-sentinel-03 sentinel-03 fc09d3d61187f830ebe546b6de221d5a073a7336109780c4d36c6696af8c8699 "${hse[@]}"
check "hse: Sentinel-03's HSE ELF (MCO1 = hse_ck, USART6), from the tarball, every guard enforcing, passes tviburi-check --expect" "grep -qx 'CHECK PASS' '$work/hse/check.txt'"
# The console is captured before the grep (TVI-WO-1322): piped into `grep -q` under pipefail, its tail could take SIGPIPE at the
# match and fail the check with the line there (1320 F11). tests/spike.sh's t_pipes runs this loop on a planted console.
for b in hsi hse; do
  check "$b: the budget's pin, planted in this job's environment, does not reach Renode: concurrent GC, DOTNET_gcConcurrent unset" \
    "c=\$(tr -d '\\r' <'$work/$b/2-accept.console.txt') && grep -a -qx 'TVIBURI-GC concurrent=True DOTNET_gcConcurrent=unset' <<<\"\$c\""
done
# Each plant's bus clock first (with it off, the plant's write refuses TVI-<class>-ENABLE before its own rule, TVI-WO-1311), each
# on an AHB enable: an APB enable at reset is itself refused on this platform (TVI-RCC-VOS: its PWR guard holds VOS3, measured),
# and its peripheral then stays unclocked. DMA1EN (p455), GPIOAEN (p461); then MCO1 = 101 (p391: reserved), DMA1 stream 0 FCR = 0xA1,
# FEIE = 1 with the rest at FCR's reset 0x21 (p667; TVI-WO-1315 Q5 (a): DMDIS is judged at EN now), and PA5 on AF6 in AF mode (blank in DS12117 Table 9 p89), as the suite's adv-monitor case plants it.
plant='sysbus WriteDoubleWord 0x580244D8 0x1; sysbus WriteDoubleWord 0x580244E0 0x1; sysbus WriteDoubleWord 0x58024410 0x01400000; sysbus WriteDoubleWord 0x40020024 0xA1; sysbus WriteDoubleWord 0x58020020 0x00600000; sysbus WriteDoubleWord 0x58020000 0xABFFFBFF'
boot plant aet-1c32c8ea-ardupilot sentinel-02 a799dfb6633537e74a8c3b7d8b6a464f185c255e377a612b7f9fcf8378dab1ef "${hsi[@]}" -e ACCEPT_PLANT="$plant"
check "plant: a refusal in three guards (RCC MCO1, DMA1 FEIE, GPIOA PA5 AF6) before the ELF: the check REFUSES, naming each" \
  "grep -qx 'CHECK REFUSED' '$work/plant/check.txt' && grep -q '\"rule\":\"TVI-RCC-FIELD\"' '$work/plant/check.txt' \
   && grep -q '\"rule\":\"TVI-GPIO-AF\"' '$work/plant/check.txt' && grep -q '\"rule\":\"TVI-DMA-FIELD\"' '$work/plant/check.txt'"
echo "outputs: $work"
[ $fails = 0 ] && echo "ENFORCING PASS" || { echo "ENFORCING FAIL ($fails)"; exit 1; }
