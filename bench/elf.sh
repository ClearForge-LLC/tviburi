#!/usr/bin/env bash
# bench/elf.sh OUT ELF... — in the pinned tools image only (bench/build.sh and bench/twin.sh run it): each ELF built with
# rustc alone, as the tests build firmware (tests/spike.sh: thumbv7em-none-eabihf, firmware/link.x, --cfg path=...), then
# OUT/SHA256SUMS. ELF <source>-<path>.elf: <source> "bench" is bench/fw/bench.rs, any other firmware/<source>.rs, as it is.
set -euo pipefail
out=$1; shift
export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup
mkdir -p "$out"
for e in "$@"; do
  s=${e%%-*}; p=${e#*-}; p=${p%.elf}
  case $s in bench) f=/repo/bench/fw/bench.rs ;; *) f=/repo/firmware/$s.rs ;; esac
  [ -f "$f" ] || { echo "elf: $e: no source $f" >&2; exit 3; }
  rustc --edition 2021 --target thumbv7em-none-eabihf -C opt-level=s -C panic=abort -C debuginfo=0 -A warnings \
    --cfg "path=\"$p\"" -C link-arg=-T/repo/firmware/link.x -o "$out/$e" "$f" || { echo "elf: $e failed" >&2; exit 4; }
done
(cd "$out" && sha256sum "$@" > SHA256SUMS)
