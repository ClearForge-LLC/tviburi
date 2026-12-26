#!/usr/bin/env bash
# spike/1317/storm-step0.sh SRC OUT [VARIANT...] — TVI-WO-1317 (a) step 0 (R3, P6, P7): spike/1317/storm.rs on the board, enforcing,
# as tests/1315/dshot.sh runs a planted ELF (the pinned image, capped-run, no network, SRC read-only). One container per variant.
# A variant sets storm.rs's PSC: good (0x29) or c7 (0xC7, the mutant's state). Renode runs QUANTA `emulation RunFor "0.0001"`
# lines, because each refusal pauses the machine and ends its RunFor. It is timed alone, inside the container, under
# scripts/renode-held (a held stdin, killed on exit, and a timeout).
# Prints per variant: refusals, Renode's wall, refusals per wall second, the last virtual stamp, and the storm's own count (MARK).
set -euo pipefail
src=$(cd "$1" && pwd); out=$2; shift 2
IMAGE=$(sed -n 's/^IMAGE=//p' "$src/tests/spike.sh")
QUANTA=${QUANTA:-3000}
mkdir -p "$out"
for v in "${@:-good c7}"; do
  for v1 in $v; do
    case $v1 in good) psc=0x29;; c7) psc=0xC7;; *) echo "unknown variant $v1" >&2; exit 2;; esac
    d=$out/$v1; rm -rf "$d"; mkdir -p "$d"
    sed "s/^const PSC: u32 = 0x29;$/const PSC: u32 = $psc;/" "$src/spike/1317/storm.rs" > "$d/storm.rs"
    grep -q "^const PSC: u32 = $psc;$" "$d/storm.rs"
    cp "$src/firmware/supply.rs" "$d/"   # storm.rs includes it from beside itself
    sed -e 's#^using "\./#using "/repo/model/#' "$src/model/tviburi-nucleo-h753zi.repl" > "$d/platform.repl"
    { sed "s#^machine LoadPlatformDescription .*#machine LoadPlatformDescription @/out/platform.repl#" "$src/scripts/prelude.resc"
      echo "sysbus LoadELF @/out/fw.elf"; echo "cpu VectorTableOffset 0x08000000"
      for _ in $(seq "$QUANTA"); do echo 'emulation RunFor "0.0001"'; done
      echo 'echo "R-MARK"'; echo 'sysbus ReadDoubleWord 0x20000100'; echo 'echo "TVIBURI-END"'; echo quit; } > "$d/run.resc"
    nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none -v "$src:/repo:ro,Z" -v "$d:/out:Z" "$IMAGE" bash -c '
      export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
      /repo/scripts/build-release > /dev/null || exit 92
      rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 \
        -C link-arg=-T/repo/firmware/link.x -o /out/fw.elf /out/storm.rs || exit 91
      a=$(date +%s.%N)
      /repo/scripts/renode-held 900 renode --disable-gui --console --plain /out/run.resc > /out/renode.out 2>&1; echo "renode-exit=$?"
      b=$(date +%s.%N); echo "wall=$(awk -v a=$a -v b=$b "BEGIN{printf \"%.2f\", b-a}")"
    ' > "$d/container.txt" 2>&1 || true
    wall=$(sed -n 's/^wall=//p' "$d/container.txt")
    n=$(grep -c '"tviburi":"refusal"' "$d/renode-log.txt" 2>/dev/null || true)
    vt=$(grep -o '^\[[0-9:.]*\]' "$d/renode-log.txt" 2>/dev/null | tail -1)
    mark=$("$src/scripts/monitor-output" "$d/renode.out" 2>/dev/null | grep -A1 -x R-MARK | tail -n1)
    rules=$(grep -o '"rule":"[A-Z-]*"' "$d/renode-log.txt" 2>/dev/null | sort | uniq -c | tr '\n' ' ')
    echo "variant=$v1 psc=$psc quanta=$QUANTA $(grep renode-exit "$d/container.txt") wall_s=${wall:-?} refusals=${n:-0} per_wall_s=$(awk -v n=${n:-0} -v w=${wall:-0} 'BEGIN{if (w > 0) printf "%.1f", n / w; else print "?"}') last_virtual=$vt mark=${mark:-?} rules: $rules"
  done
done
