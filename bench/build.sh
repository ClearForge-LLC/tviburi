#!/usr/bin/env bash
# bench/build.sh [SRC] OUT — builds every ELF bench/rows.tsv names into OUT, in the pinned tools image (tests/spike.sh's IMAGE),
# no network, the source read-only, with the rustc-only build the tests use (tests/spike.sh: thumbv7em-none-eabihf,
# firmware/link.x, --cfg path=...). An ELF is named <source>-<path>.elf: <source> "bench" is bench/fw/bench.rs, any other is
# firmware/<source>.rs, used as it is. Writes OUT/SHA256SUMS. SRC defaults to a `git archive HEAD` export (what is committed).
#   TVIBURI_CI=1  plain `podman run`, for a disposable CI runner only; elsewhere ~/bin/capped-run, one container.
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
[ -n "$IMAGE" ] || { echo "build: no IMAGE in tests/spike.sh" >&2; exit 2; }
if [ $# -eq 2 ]; then src=$(cd "$1" && pwd); out=$2; elif [ $# -eq 1 ]; then src=; out=$1; else echo "usage: bench/build.sh [SRC] OUT" >&2; exit 2; fi
mkdir -p "$out"
out=$(cd "$out" && pwd)
if [ -z "$src" ]; then
  src=$(mktemp -d "$out/src.XXXXXX")
  git -C "$here" archive HEAD | tar -x -C "$src"
fi
if [ "${TVIBURI_CI:-}" = 1 ]; then
  container() { podman run --rm --network none "$@"; }
else
  [ -x "$HOME/bin/capped-run" ] || { echo "build: no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }
fi

elfs=$(awk -F'\t' '!/^#/ && NF > 1 && $4 != "-" { print $4 }' "$src/bench/rows.tsv" | sort -u)
[ -n "$elfs" ] || { echo "build: bench/rows.tsv names no ELF" >&2; exit 2; }
mkdir -p "$out/elf"
container -v "$src:/repo:ro,Z" -v "$out/elf:/out:Z" "$IMAGE" bash /repo/bench/elf.sh /out $elfs </dev/null
cat "$out/elf/SHA256SUMS"
