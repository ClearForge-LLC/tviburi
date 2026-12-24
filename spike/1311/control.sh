#!/usr/bin/env bash
# spike/1311/control.sh [probe|plain] — TVI-WO-1311 stage (1): the probe's positive control. One monitor-only run from reset, every
# guarded bus clock left off (except where a line sets one), one planted read and write per mechanism, then the oscillator clear.
#   probe   spike/1311/probe/patch.py patched in: each planted access must log one CLOCKOFF line (or OSCCLEAR), and the GPIOB access
#           made after GPIOBEN = 1 must log none.
#   plain   main as committed: what the bus lock logs for the same accesses (the `sysbus` Warning), and the records.
# BODY=<file>: the monitor lines in place of the planted ones (spike/1311/sweep.sh). WORKTREE=1: the working tree's tracked files
# in place of HEAD.
# Output: $TVIBURI_SCRATCH/control-<variant>.XXXXXX (default /scratch/forge/tvi-1311).
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
v=${1:-probe}
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
scratch=${TVIBURI_SCRATCH:-/scratch/forge/tvi-1311}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/control-$v.XXXXXX")
src=$work/src; mkdir "$src"
if [ -n "${WORKTREE:-}" ]; then (cd "$here" && git ls-files -z | tar --null -T - -c) | tar -x -C "$src"; else git -C "$here" archive HEAD | tar -x -C "$src"; fi
[ "$v" = plain ] || python3 -I "$here/spike/1311/probe/patch.py" "$src" >"$work/patch.txt"
mkdir "$work/out"
{
  echo "include @/repo/scripts/prelude.resc"
  if [ -n "${BODY:-}" ]; then cat "$BODY"; else cat <<'R'
sysbus WriteDoubleWord 0x58020000 0xABCDEF01
sysbus ReadDoubleWord 0x58020000
sysbus WriteDoubleWord 0x580244E0 0x00000002
sysbus WriteDoubleWord 0x58020400 0xFFFFFEBF
sysbus ReadDoubleWord 0x58020400
sysbus WriteDoubleWord 0x40010000 0x00000000
sysbus ReadDoubleWord 0x40010000
sysbus ReadDoubleWord 0x40020000
sysbus WriteDoubleWord 0x40020008 0xFFFFFFFF
sysbus WriteDoubleWord 0x40020010 0x00000000
sysbus ReadDoubleWord 0x40020800
sysbus WriteDoubleWord 0x40020800 0x00000001
sysbus ReadDoubleWord 0x40004400
sysbus WriteDoubleWord 0x40004400 0x00000000
sysbus WriteDoubleWord 0x40005C00 0x00000001
sysbus ReadDoubleWord 0x40022000
sysbus WriteDoubleWord 0x58024400 0x00000024
sysbus ReadDoubleWord 0x40013000
R
  fi
  echo 'echo "TVIBURI-END"'
  echo quit
} > "$work/out/run.resc"
echo "memavail $(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo) GiB load $(cut -d' ' -f1-3 /proc/loadavg) start $(date -u +%H:%M:%SZ)" > "$work/meta.txt"
rc=0
nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none -v "$src:/repo:ro,Z" -v "$work/out:/out:Z" "$IMAGE" bash -c '
  export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home CARGO_BUILD_JOBS=6
  v=$(/repo/scripts/build-release) || exit 92
  cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/target || exit 90
  /repo/scripts/renode-held 180 renode --disable-gui --console --plain /out/run.resc >/out/renode.out 2>&1
  echo "renode-exit=$?"
  /out/target/debug/tviburi-check "$v" /out/renode-log.txt $(/repo/scripts/guards)
' </dev/null >"$work/stdout" 2>&1 || rc=$?
echo "exit $rc end $(date -u +%H:%M:%SZ)" >> "$work/meta.txt"
echo "work $work"; cat "$work/meta.txt"
grep -E '^(CHECK|PROBLEM|renode-exit|REFUSAL)' "$work/stdout" | cut -c1-260 || true
grep -hoE '(TVIBURI-PROBE .*|Tried to (read|write) a locked peripheral.*)' "$work/out/renode-log.txt" "$work/out/renode.out" 2>/dev/null | cut -c1-200 | sort | uniq || true
