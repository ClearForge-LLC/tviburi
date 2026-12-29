#!/usr/bin/env bash
# spike/2101/armed.sh TARBALL HASH CAP INJ OUT -- TVI-WO-2101 step 2: the armed run from a release tarball alone, every guard
# enforcing (TVI-WO-2100 (2)'s armed run, as tests/1301/ci-enforcing.sh does the fixtures since TVI-WO-1300d).
#   TARBALL, HASH  the release under test and its pin (sha256:<hex>)
#   CAP            the capture directory holding s03/{argv.bin,varlib}: TVI-WO-1305's capture of Aethelgard 4400h's s03-arm-s
#                  (Sentinel-03, ELF dbf598d8..., in its varlib), read-only
#   INJ            the directory holding inject.resc: 1305's unpadded injection of 4400h's plan (14 s), read-only
#   OUT            a fresh output directory
# The release is bound first: `ci/release.sh consumer TARBALL HASH image` (the one verifier, TVI-WO-1312 F25) against the image's
# Renode. Then the replay loads only the tarball's members: Tviburi.cs from the tarball, and the ten restatements laid out as
# model/ in a tree that holds nothing else of this checkout but tools/ (tviburi-check, built in the image). The harness is this
# checkout's tests/1301/replay-1301.sh, patched at run time in the container (never edited) by spike/2101/armed-inner.sh, as
# spike/1100a/harness/inner.sh patches it: the argv's `emulation RunFor "16.0000000005"` cut to 0.000000001, the injection included before it (its own 14 s).
# The board's facts are 1300c's and 1307's, as spike/1205/harness/replay-armed.sh gives them: usart1's receive request 41, the
# PB6/PB7 pull-ups, the battery at 1.40 V on adcM1S2 channel 10. Judged by tviburi-check --expect (each instance's live items and
# guard class, from the MANIFEST, as ci-enforcing.sh holds them; acknowledged fields counted, not held), and the arm read from the
# console's usart1 TDR lines (spike/1100a/reader/mav.py: COMMAND_ACK 400 result 0, and the first armed HEARTBEAT).
set -euo pipefail
tar=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") hash=$2 cap=$(cd "$3" && pwd) inj=$(cd "$4" && pwd) out=$5
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
[ ! -e "$out" ] || { echo "armed: $out exists" >&2; exit 2; }
mkdir -p "$out"; out=$(cd "$out" && pwd)
container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none --cpus 6 -e CARGO_BUILD_JOBS=6 -e RUST_TEST_THREADS=6 "$@"; }
sha256sum "$cap"/s03/varlib/*/tool/firmware.elf | tee "$out/elf.sha256"

"$here/ci/release.sh" consumer "$tar" "$hash" image >"$out/verify.txt" 2>&1 || { cat "$out/verify.txt"; echo "FAIL the tarball does not bind"; exit 1; }
tail -n 1 "$out/verify.txt"
mkdir -p "$out/tree/model" "$out/release"
tar -xf "$tar" -C "$out/release"
mv "$out/release"/stm32h7-*-restate.repl "$out/tree/model/"
cp -r "$here/tools" "$out/tree/"

container -e ACCEPT_MODE=enforcing -e ACCEPT_USART_DMA="usart1:41" -e ACCEPT_EXTERNAL="PB6:up PB7:up" -e ACCEPT_ADC_LEVELS="adcM1S2:10:1.40" \
  -v "$cap:/cap:ro" -v "$inj:/inj:ro" -v "$out/tree:/repo:ro" -v "$here/tests/1301:/h:ro" -v "$out/release:/tmp/release:ro" -v "$here/spike/2101:/s:ro" -v "$out:/out" \
  "$IMAGE" bash /s/armed-inner.sh >"$out/replay.txt" 2>&1 || true
# The patch took: the injection included, and the capture's 16 s RunFor gone (the replay's marks sit between the two).
{ grep -q 'include @/inj/inject.resc' "$out/s03-accept.argv.txt" && grep -q 'RunFor .0\.000000001' "$out/s03-accept.argv.txt" \
  && ! grep -q '16\.0000000005' "$out/s03-accept.argv.txt" && echo yes || echo NO; } >"$out/patched.txt"

# The expectation, as ci-enforcing.sh's boot() builds it, without acknowledged counts (none are recorded for this capture).
. "$here/tests/1301/live-items.sh"
inst=""; while read -r kind cls i; do
  if [ "$kind" = retype ] && ! grep -q "^$i: Tviburi\." "$out/s03-accept.platform-booted.repl"; then continue; fi
  inst="$inst $i"; done < <(awk '$1 == "restate" || $1 == "retype" {print $1, $2, $3}' "$out/release/MANIFEST")
live_items $inst >"$out/live.txt"
awk -v inst="$inst" 'BEGIN {n = split(inst, a, " "); for (k = 1; k <= n; k++) want[a[k]] = 1}
  NR == FNR {if ($1 == "class") {c = $3; sub(/^Tviburi\./, "", c); g[$2] = c}; next}
  ($1 == "restate" || $1 == "retype") && ($3 in want) {print $3, "guard=" g[$2]}' "$out/release/MANIFEST" "$out/release/MANIFEST" >"$out/guards.txt"
awk 'NR == FNR {gd[$1] = $2; next} {print ($1 in gd ? $0 " " gd[$1] : $0); seen[$1] = 1}
  END {for (i in gd) if (!(i in seen)) print i, gd[i]}' "$out/guards.txt" "$out/live.txt" >"$out/expect.txt"
container -v "$out/tree:/repo:ro" -v "$out:/out" "$IMAGE" sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
  cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target &&
  /out/target/debug/tviburi-check --expect /out/expect.txt "$1" /out/s03-accept.console.txt $2' _ "$hash" "$inst" >"$out/check.txt" 2>&1 || true
tr -d '\r' <"$out/s03-accept.console.txt" >"$out/console.lf"
python3 -I "$here/spike/1100a/reader/mav.py" "$out/console.lf" >"$out/mav.txt" || true
echo "armed: $(grep -E '^CHECK' "$out/check.txt") ($(echo $inst | wc -w) instances; $(grep -c '^PROBLEM' "$out/check.txt") problems;" \
  "$(grep -c '^ACKNOWLEDGED ' "$out/check.txt") acknowledged fields; patched $(cat "$out/patched.txt"))"
echo "armed: $(grep -m1 'COMMAND_ACK command 400 result 0' "$out/mav.txt" || echo 'no arm ACK'); $(grep -m1 -i 'armed' "$out/mav.txt" || echo 'no armed heartbeat line')"
# The board's facts reached the guards: port B's witness names the PB6/PB7 pull-ups (armed-inner.sh's external gate).
echo "armed: gpioPortB witness $(grep -a -m1 'gpioPortB: {"tviburi":"witness"' "$out/console.lf" | grep -o '"external":"[^"]*"' || echo 'no external')"
rm -f "$out/console.lf"
