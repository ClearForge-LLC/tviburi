#!/usr/bin/env bash
# spike/2101/dshot.sh TARBALL HASH KIT OUT -- TVI-WO-2101 step 2, "plus DShot": a DShot board's guarded run with the timers and
# DMA guarded, from a release tarball alone. The run is TVI-WO-1315 F2's and TVI-WO-1318 P3's: Aethelgard 4417's r5 capture of
# Sentinel-03's HSE ELF (ffec68c5...), replayed by tvi1300d's kit (replay-br.sh, the corrected kit: DMAMUX before the timer, DMA
# and ADC restatements; the consumer's `UpdateDmaRequest -> dmamux1@15` carried onto the guard) with RETYPE=drop, so Tviburi's
# timer and DMA guards take DShot, every guard enforcing. 1318's command (its p1e.sh), with TIM1's access log added, so the
# bursts can be counted as 1315 F2 counted them.
#   KIT  the kit directory holding replay-br.sh and cap/r5 (read only; copied)
#   OUT  a fresh directory: OUT/kit is the run's /cache
# From the tarball alone: the kit's release directory (relbr/out) is the tarball and its extracted members; the kit's tree
# (tvi-br) holds only model/ (the tarball's ten restatements, which the kit holds to the MANIFEST's `source` lines), tools/
# (the verifier and tviburi-check, built in the image from this checkout) and tests/1301/witnessed.sh, the harness. Its verify is
# `tviburi-release verify` against HASH and the image's /opt/renode. The image is tests/spike.sh's, Aethelgard's own.
set -euo pipefail
tar=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") hash=$2 kit=$(cd "$3" && pwd) out=$4
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
[ ! -e "$out" ] || { echo "dshot: $out exists" >&2; exit 2; }
K=$out/kit; mkdir -p "$K/relbr/out" "$K/tvi-br/model" "$K/tvi-br/tests/1301" "$K/cap" "$K/rep" "$K/scr" "$K/home" "$K/cargo-home"
cp "$kit/replay-br.sh" "$K/"; cp -r "$kit/cap/r5" "$K/cap/"
sha256sum "$K/replay-br.sh" "$K"/cap/r5/1/scr/*/tool/firmware.elf | tee "$out/inputs.sha256"
cp "$tar" "$K/relbr/out/tviburi-release.tar"; tar -xf "$tar" -C "$K/relbr/out"
cp "$K/relbr/out"/stm32h7-*-restate.repl "$K/tvi-br/model/"   # the tarball's restatements, also as the tree's model/ (the kit reads them there)
echo "$hash" >"$K/relbr/hash"
cp -r "$here/tools" "$K/tvi-br/"; cp "$here/tests/1301/witnessed.sh" "$K/tvi-br/tests/1301/"
img() { # img CMD: one command in the pinned image, the kit at /cache
  echo "$(date -u -Is) image=$IMAGE cmd: $1" >>"$K/caps.log"
  nice -n 10 "$HOME/bin/capped-run" --mem 8G --tasks 8192 -- --rm --userns=keep-id --user "$(id -u):$(id -g)" --network none \
    -v "$K:/cache" --tmpfs "/run/user/$(id -u):rw,mode=0700,U" -e CARGO_HOME=/cache/cargo-home -e HOME=/cache/home \
    -e RUSTUP_HOME=/opt/rustup -e CARGO_BUILD_JOBS=6 -e RUST_TEST_THREADS=6 -w /cache "$IMAGE" bash -c "export PATH=/opt/cargo/bin:\$PATH; $1"
}
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
img 'cargo build --quiet --offline --locked --manifest-path /cache/tvi-br/tools/tviburi-release/Cargo.toml --target-dir /cache/relbr/out.target &&
     cargo build --quiet --offline --locked --manifest-path /cache/tvi-br/tools/tviburi-check/Cargo.toml --target-dir /cache/tvi-check-target; echo build rc=$?' \
  >"$out/build.txt" 2>&1
tail -n 1 "$out/build.txt"
echo "load before $(cut -d' ' -f1-3 /proc/loadavg) $(date -u +%T)" | tee "$out/run.txt"
img 'RETYPE=drop HSE=16000000 ADC_LEVELS="adcM1S2:10:1.40" EXTRA="sysbus.usart6 CreateFileBackend @/cache/scr/r5/aethelgard-7432-1795971826153591103/tool/capture-input/usart6.bin true; sysbus LogPeripheralAccess sysbus.dma2 true; sysbus LogPeripheralAccess sysbus.timer1 true" bash /cache/replay-br.sh r5 1 guarded dshot-2101' \
  >>"$out/run.txt" 2>&1 && rc=0 || rc=$?
echo "rc=$rc load after $(cut -d' ' -f1-3 /proc/loadavg) $(date -u +%T)" | tee -a "$out/run.txt"
O=$K/rep/br-r5-1-dshot-2101
tail -n 4 "$out/run.txt"
grep -E '^CHECK' "$O/check.txt" || true
cat "$O/consumer-verify.txt" | tail -n 1
# The evidence that DShot ran: TIM1's DCR and DMAR accesses (1315 F2: every frame 19 bursts of DBL + 1 = 4), DMA2 stream 3's
# acknowledged records (FTH, DMDIS, S3CR.EN), and no refusal or would-refuse of any rule.
tr -d '\r' <"$O/console.txt" >"$out/console.lf"
dmar=$(grep -a -c -E '\] timer1: .*(Write|Read)[A-Za-z0-9]* (to|from) 0x4C\b' "$out/console.lf" || true)
dcr=$(grep -a -c -E '\] timer1: .*Write[A-Za-z0-9]* to 0x48\b' "$out/console.lf" || true)
{ echo "DMAR accesses (timer1, offset 0x4C): $dmar"
  echo "DCR writes (timer1, offset 0x48): $dcr"
  # One DCR write per frame; a whole frame is 19 bursts of DBL + 1 = 4 DMAR accesses (1315 F2)
  echo "whole frames: $( [ "$dcr" -gt 0 ] && [ $((dmar)) -eq $((dcr * 76)) ] && echo "yes, DMAR = 76 x DCR" || echo "NO (DMAR $dmar, 76 x DCR $((dcr * 76)))")"
  echo "DMA2 stream 3 acknowledged: $(grep -a -o -E '"tviburi":"acknowledged".*"register":"DMA_S3[A-Z]+","field":"[^"]*"' "$out/console.lf" | sed 's/.*"field":"\([^"]*\)"/\1/' | sort -u | tr '\n' ' ')"
  echo "refusal records: $(grep -a -c '"tviburi":"refusal"' "$out/console.lf")"
  echo "witnesses: $(grep -a -c '"tviburi":"witness"' "$out/console.lf"), ends: $(grep -a -c '"tviburi":"end"' "$out/console.lf"), acknowledged: $(grep -a -c '"tviburi":"acknowledged"' "$out/console.lf")"
  echo "enforcing witnesses: $(grep -a '"tviburi":"witness"' "$out/console.lf" | grep -c '"mode":"enforcing"')"
  echo "guards of timer1 timer8 dma1 dma2 dmamux1: $(grep -a -o -E '\] (timer1|timer8|dma1|dma2|dmamux1): \{"tviburi":"witness","seq":0,"guard":"[A-Za-z0-9_]+"' "$out/console.lf" | sed 's/.*\] \([a-z0-9]*\):.*"guard":"\([^"]*\)"/\1=\2/' | tr '\n' ' ')"
} | tee "$out/dshot.txt"
rm -f "$out/console.lf"
