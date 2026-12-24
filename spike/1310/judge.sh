#!/usr/bin/env bash
# spike/1310/judge.sh TREE OUT ROWS_DIR: build TREE's tools/tviburi-budget in the pinned image (no network, capped) and run it
# on every ROWS_DIR/*.tsv; one line per table: its name, the judge's exit, its REFUSE names (or PASS), its MEDIANS line.
set -u
tree=$1 out=$2 rows=$3
here=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
mkdir -p "$out"
~/bin/capped-run --mem 4G -- --rm --network none --cpus 6 -e CARGO_BUILD_JOBS=6 -v "$tree:/src:ro" -v "$out:/out" -v "$rows:/rows:ro" \
  "$IMAGE" sh -c 'export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    cargo build --quiet --offline --locked --manifest-path /src/tools/tviburi-budget/Cargo.toml --target-dir /out/target || exit 3
    for t in /rows/*.tsv; do
      r=$(/out/target/debug/tviburi-budget "$t" 2>&1); e=$?
      n=$(printf "%s\n" "$r" | sed -n "s/^REFUSE \([a-z-]*\):.*/\1/p" | sort -u | tr "\n" ,)
      printf "%s\t%s\t%s\t%s\n" "$(basename "$t" .tsv)" "$e" "${n:-PASS}" "$(printf "%s\n" "$r" | grep -E "^MEDIANS|NOTE|fall" | tr "\n" " ")"
    done' 2>&1 | grep -v '^capped-run:'
